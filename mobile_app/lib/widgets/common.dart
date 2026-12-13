import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';

// ---- Brand colours (same palette as the admin portal) ----
const Color brandColor = Color(0xFF0B4A26); // dark green
const Color brandMid = Color(0xFF116B37);
const Color brandBright = Color(0xFF22C55E);
const Color brandMint = Color(0xFFE4F0E8);
const Color appBackground = Color(0xFFF1F1EF);
const Color inkColor = Color(0xFF111813);
const Color mutedInk = Color(0xFF5D6B62);
const Color lineColor = Color(0xFFE7E9E6);

/// The app-wide theme: grey background, white rounded cards, dark green buttons.
ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: brandColor, primary: brandColor, surface: Colors.white);
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: appBackground,
    appBarTheme: const AppBarTheme(
      backgroundColor: brandColor,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: Colors.white),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: brandColor,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 50),
        shape: rounded,
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: brandColor,
        minimumSize: const Size(64, 48),
        shape: rounded,
        side: const BorderSide(color: lineColor, width: 1.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: brandMid)),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: brandColor,
      foregroundColor: Colors.white,
      shape: StadiumBorder(),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: lineColor)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: lineColor)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: brandBright, width: 2)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: brandMint,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? brandColor : mutedInk),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? brandColor : mutedInk,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: brandColor,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))),
  );
}

/// Colours for a message status: (background, text, icon).
(Color, Color, IconData) statusStyle(String status) => switch (status) {
      'approved' => (const Color(0xFFDCFCE7), const Color(0xFF166534), Icons.check_circle),
      'rejected' => (const Color(0xFFFEE2E2), const Color(0xFF991B1B), Icons.cancel),
      'needs_review' => (const Color(0xFFFEF3C7), const Color(0xFF92400E), Icons.manage_search),
      _ => (const Color(0xFFFEF3C7), const Color(0xFF92400E), Icons.schedule),
    };

/// Rounded pill showing a message status (Pending amber, Approved green, Rejected red).
class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = statusStyle(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: fg),
        const SizedBox(width: 4),
        Text(tr(status), style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

/// Square logo tile used on the login screen and headers.
class BrandLogo extends StatelessWidget {
  final double size;
  final Color background;
  const BrandLogo({super.key, this.size = 44, this.background = brandColor});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(size * 0.3)),
        child: Icon(Icons.favorite_border, color: Colors.white, size: size * 0.5),
      );
}

/// Circle with the person's initials.
class InitialsAvatar extends StatelessWidget {
  final String name;
  final double size;
  const InitialsAvatar(this.name, {super.key, this.size = 52});
  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : parts.take(2).map((p) => p[0].toUpperCase()).join();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: const Color(0xFFDCF3E3), borderRadius: BorderRadius.circular(size * 0.32)),
      child: Text(initials,
          style: TextStyle(color: brandColor, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
    );
  }
}

String formatDate(DateTime? d) =>
    d == null ? '...' : DateFormat('d MMM yyyy, h:mm a').format(d);

/// "2 days ago" style text for the inmate tablet.
String timeAgo(DateTime? d) {
  if (d == null) return '...';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return tr('just_now');
  if (diff.inHours < 1) return '${diff.inMinutes} ${tr('min_ago')}';
  if (diff.inDays < 1) return '${diff.inHours} ${tr('hours_ago')}';
  if (diff.inDays == 1) return tr('yesterday');
  if (diff.inDays < 7) return '${diff.inDays} ${tr('days_ago')}';
  return DateFormat('d MMM yyyy').format(d);
}

/// EN / اردو switch shown in app bars and headers.
class LanguageButton extends StatelessWidget {
  final bool onDark;
  const LanguageButton({super.key, this.onDark = true});

  @override
  Widget build(BuildContext context) {
    Widget seg(String code, String label) {
      final on = appLanguage.value == code;
      return InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => appLanguage.value = code,
        child: Container(
          constraints: const BoxConstraints(minHeight: 34, minWidth: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: on ? (onDark ? Colors.white : brandColor) : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: on ? (onDark ? brandColor : Colors.white) : (onDark ? Colors.white : brandColor),
              )),
        ),
      );
    }

    return Semantics(
      label: 'Language',
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: onDark ? Colors.white.withValues(alpha: 0.14) : brandMint,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(mainAxisSize: MainAxisSize.min, children: [seg('en', 'EN'), seg('ur', 'اردو')]),
        ),
      ),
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
