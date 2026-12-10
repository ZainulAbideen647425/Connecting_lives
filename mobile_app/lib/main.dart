import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'l10n.dart';
import 'models.dart';
import 'screens/auth_screens.dart';
import 'screens/family_screens.dart';
import 'screens/inmate_screens.dart';
import 'services/app_service.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? setupError;
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    setupError = e.toString();
  }
  runApp(ConnectingLivesApp(setupError: setupError));
}

class ConnectingLivesApp extends StatelessWidget {
  final String? setupError;
  const ConnectingLivesApp({super.key, this.setupError});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLanguage,
      builder: (context, lang, _) => MaterialApp(
        title: 'Connecting Lives',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: brandColor),
          appBarTheme: const AppBarTheme(
            backgroundColor: brandColor,
            foregroundColor: Colors.white,
          ),
          inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
        ),
        // Urdu is written right-to-left.
        builder: (context, child) => Directionality(
          textDirection: lang == 'ur' ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        ),
        home: setupError != null ? SetupErrorScreen(error: setupError!) : const AuthGate(),
      ),
    );
  }
}

/// Decides which home screen to show based on the logged-in user's role.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AppService.instance.authChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Loading();
        final user = snap.data;
        if (user == null) return const LoginScreen();
        return StreamBuilder<AppUser?>(
          stream: AppService.instance.watchProfile(user.uid),
          builder: (context, p) {
            if (p.connectionState == ConnectionState.waiting) return const Loading();
            final profile = p.data;
            if (profile == null) return InfoScreen(text: tr('account_missing'));
            switch (profile.role) {
              case 'family':
                return FamilyHome(user: profile);
              case 'inmate':
                return InmateHome(user: profile);
              default:
                return InfoScreen(text: tr('admin_use_portal'));
            }
          },
        );
      },
    );
  }
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class InfoScreen extends StatelessWidget {
  final String text;
  const InfoScreen({super.key, required this.text});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('app_name'))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 16),
              FilledButton(onPressed: AppService.instance.logout, child: Text(tr('logout'))),
            ]),
          ),
        ),
      );
}

class SetupErrorScreen extends StatelessWidget {
  final String error;
  const SetupErrorScreen({super.key, required this.error});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off, size: 64, color: Colors.orange),
              const SizedBox(height: 12),
              const Text('Firebase is not configured',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              const Text(
                'Open a terminal in the mobile_app folder and run:\n\nflutterfire configure\n\nthen restart the app. See README.md step 4.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(error, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ]),
          ),
        ),
      );
}
