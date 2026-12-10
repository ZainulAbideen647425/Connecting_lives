import 'package:cloud_firestore/cloud_firestore.dart';

/// A user profile stored in the `users` collection.
class AppUser {
  final String uid;
  final String name;
  final String email;
  final String role; // family | inmate | admin
  final String? inmateId; // only for role == inmate
  final String phone;
  final String cnic;

  AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    this.inmateId,
    this.phone = '',
    this.cnic = '',
  });

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return AppUser(
      uid: doc.id,
      name: (d['name'] ?? '') as String,
      email: (d['email'] ?? '') as String,
      role: (d['role'] ?? 'family') as String,
      inmateId: d['inmateId'] as String?,
      phone: (d['phone'] ?? '') as String,
      cnic: (d['cnic'] ?? '') as String,
    );
  }
}

/// An inmate record stored in the `inmates` collection.
class Inmate {
  final String id;
  final String inmateNumber;
  final String name;
  final String jail;
  final String block;

  Inmate({
    required this.id,
    required this.inmateNumber,
    required this.name,
    required this.jail,
    required this.block,
  });

  factory Inmate.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Inmate(
      id: doc.id,
      inmateNumber: (d['inmateNumber'] ?? doc.id) as String,
      name: (d['name'] ?? '') as String,
      jail: (d['jail'] ?? '') as String,
      block: (d['block'] ?? '') as String,
    );
  }
}

/// A message stored in the `messages` collection.
///
/// Status flow: pending -> needs_review -> approved / rejected
class Message {
  final String id;
  final String senderId;
  final String senderName;
  final String inmateId;
  final String inmateName;
  final String text;
  final String? imageUrl;
  final String status;
  final String? adminRemark;
  final DateTime? createdAt;
  final DateTime? decidedAt;

  Message({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.inmateId,
    required this.inmateName,
    required this.text,
    required this.status,
    this.imageUrl,
    this.adminRemark,
    this.createdAt,
    this.decidedAt,
  });

  factory Message.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Message(
      id: doc.id,
      senderId: (d['senderId'] ?? '') as String,
      senderName: (d['senderName'] ?? '') as String,
      inmateId: (d['inmateId'] ?? '') as String,
      inmateName: (d['inmateName'] ?? '') as String,
      text: (d['text'] ?? '') as String,
      imageUrl: d['imageUrl'] as String?,
      status: (d['status'] ?? 'pending') as String,
      adminRemark: d['adminRemark'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      decidedAt: (d['decidedAt'] as Timestamp?)?.toDate(),
    );
  }
}
