import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../models.dart';

/// All Firebase calls used by the mobile app live in this one class,
/// so the screens stay simple.
class AppService {
  AppService._();
  static final AppService instance = AppService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  User? get currentUser => _auth.currentUser;
  Stream<User?> authChanges() => _auth.authStateChanges();

  // ---------------------------------------------------------------- Auth

  Future<void> login(String email, String password) async {
    final cred = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await log('login', targetId: cred.user!.uid);
  }

  /// Registers a FAMILY account. Inmate and admin accounts are created by
  /// the administrator from the web portal.
  Future<void> registerFamily({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String cnic,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await cred.user!.updateDisplayName(name.trim());
    await _db.collection('users').doc(cred.user!.uid).set({
      'name': name.trim(),
      'email': email.trim().toLowerCase(),
      'phone': phone.trim(),
      'cnic': cnic.trim(),
      'role': 'family',
      'fcmTokens': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
    });
    await log('register', targetId: cred.user!.uid);
  }

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  Future<void> logout() async {
    await log('logout', targetId: currentUser?.uid ?? '');
    await _auth.signOut();
  }

  Stream<AppUser?> watchProfile(String uid) =>
      _db.collection('users').doc(uid).snapshots().map(
            (doc) => doc.exists ? AppUser.fromDoc(doc) : null,
          );

  Future<void> updateProfile(String uid, {required String name, required String phone}) async {
    await _db.collection('users').doc(uid).update({
      'name': name.trim(),
      'phone': phone.trim(),
    });
    await log('update_profile', targetId: uid);
  }

  // ------------------------------------------------------------- Inmates

  /// Inmates whose authorised family list contains this family member's email.
  Stream<List<Inmate>> watchMyInmates(String email) => _db
      .collection('inmates')
      .where('authorisedFamilyEmails', arrayContains: email.toLowerCase())
      .snapshots()
      .map((s) => s.docs.map(Inmate.fromDoc).toList());

  Future<Inmate?> getInmate(String inmateId) async {
    final doc = await _db.collection('inmates').doc(inmateId).get();
    return doc.exists ? Inmate.fromDoc(doc) : null;
  }

  // ------------------------------------------------------------ Messages

  /// Family: all messages I have sent, newest first.
  Stream<List<Message>> watchSentMessages(String uid) => _db
      .collection('messages')
      .where('senderId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(Message.fromDoc).toList());

  /// Inmate: ONLY approved messages for me. (Firestore rules also enforce this.)
  Stream<List<Message>> watchInbox(String inmateId) => _db
      .collection('messages')
      .where('inmateId', isEqualTo: inmateId)
      .where('status', isEqualTo: 'approved')
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(Message.fromDoc).toList());

  /// Family sends a message. It is saved as "pending"; the Cloud Function
  /// then asks the AI Agent for a risk level and moves it to "needs_review".
  Future<void> sendMessage({
    required AppUser sender,
    required Inmate inmate,
    required String text,
    Uint8List? imageBytes,
    String? imageMime,
  }) async {
    final ref = _db.collection('messages').doc();
    String? imageUrl;
    String? imagePath;
    if (imageBytes != null) {
      final ext = (imageMime ?? 'image/jpeg').split('/').last;
      imagePath = 'message_images/${sender.uid}/${ref.id}.$ext';
      final task = await FirebaseStorage.instance.ref(imagePath).putData(
            imageBytes,
            SettableMetadata(contentType: imageMime ?? 'image/jpeg'),
          );
      imageUrl = await task.ref.getDownloadURL();
    }
    await ref.set({
      'senderId': sender.uid,
      'senderName': sender.name,
      'senderEmail': sender.email,
      'inmateId': inmate.id,
      'inmateName': inmate.name,
      'text': text.trim(),
      'imageUrl': imageUrl,
      'imagePath': imagePath,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await log('send_message', targetId: ref.id, details: 'to ${inmate.id}');
  }

  // ---------------------------------------------------------------- Logs

  /// Add-only activity log (rules forbid editing or deleting).
  Future<void> log(String action, {String targetId = '', String details = ''}) async {
    final u = _auth.currentUser;
    if (u == null) return;
    try {
      await _db.collection('activity_logs').add({
        'actorId': u.uid,
        'actorEmail': u.email,
        'action': action,
        'targetId': targetId,
        'details': details,
        'source': 'mobile_app',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Could not write activity log: $e');
    }
  }

  // ------------------------------------------------------- Notifications

  /// Asks for notification permission and saves this device's FCM token so
  /// the Cloud Function can send push notifications.
  /// Skipped on web (web push needs extra VAPID setup).
  Future<void> registerPushToken(String uid) async {
    if (kIsWeb) return;
    try {
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      // getToken() still works with the Admin SDK's send({token}); the newer
      // register()/onRegistered API needs a different send method.
      // ignore: deprecated_member_use
      final token = await fm.getToken();
      if (token != null) {
        await _db.collection('users').doc(uid).update({
          'fcmTokens': FieldValue.arrayUnion([token]),
        });
      }
      // ignore: deprecated_member_use
      fm.onTokenRefresh.listen((t) {
        _db.collection('users').doc(uid).update({
          'fcmTokens': FieldValue.arrayUnion([t]),
        });
      });
    } catch (e) {
      debugPrint('Push notifications not available: $e');
    }
  }
}
