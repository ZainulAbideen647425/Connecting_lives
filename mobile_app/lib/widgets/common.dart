import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';

const Color brandColor = Color(0xFF1E5AA8);

/// Coloured chip showing a message status.
class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (status) {
      'approved' => (Colors.green, Icons.check_circle),
      'rejected' => (Colors.red, Icons.cancel),
      'needs_review' => (Colors.orange, Icons.manage_search),
      _ => (Colors.grey, Icons.schedule),
    };
    return Chip(
      avatar: Icon(icon, size: 18, color: color),
      label: Text(tr(status)),
      side: BorderSide(color: color),
      backgroundColor: color.withValues(alpha: 0.08),
      visualDensity: VisualDensity.compact,
    );
  }
}

String formatDate(DateTime? d) =>
    d == null ? '...' : DateFormat('d MMM yyyy, h:mm a').format(d);

/// Button in the app bar that switches between English and Urdu.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => appLanguage.value = isUrdu ? 'en' : 'ur',
      child: Text(tr('language'), style: const TextStyle(color: Colors.white)),
    );
  }
}

void showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

/// Turns Firebase error codes into short readable text.
String friendlyError(Object e) {
  final s = e.toString();
  if (s.contains('invalid-credential') || s.contains('wrong-password') || s.contains('user-not-found')) {
    return 'Wrong email or password.';
  }
  if (s.contains('email-already-in-use')) return 'This email is already registered.';
  if (s.contains('weak-password')) return 'Password must be at least 6 characters.';
  if (s.contains('invalid-email')) return 'Please enter a valid email.';
  if (s.contains('permission-denied')) return 'You are not allowed to do this.';
  if (s.contains('network')) return 'No internet connection.';
  return s.replaceAll(RegExp(r'^\[.*?\]\s*'), '');
}
