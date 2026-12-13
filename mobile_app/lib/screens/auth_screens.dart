import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';
import '../services/app_service.dart';
import '../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  Future<void> _login() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AppService.instance.login(_email.text, _password.text);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    if (_email.text.trim().isEmpty) {
      showSnack(context, '${tr('email')}: ${tr('required')}');
      return;
    }
    try {
      await AppService.instance.sendPasswordReset(_email.text);
      if (mounted) showSnack(context, tr('reset_sent'));
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Align(alignment: AlignmentDirectional.centerEnd, child: LanguageButton(onDark: false)),
                const SizedBox(height: 12),
                Row(children: [
                  const BrandLogo(),
                  const SizedBox(width: 12),
                  Text(tr('app_name'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 28),
                Text(tr('welcome_back'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: inkColor)),
                const SizedBox(height: 6),
                Text(tr('tagline'), style: const TextStyle(color: mutedInk, fontSize: 15)),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(labelText: tr('email')),
                  validator: (v) => (v == null || v.trim().isEmpty) ? tr('required') : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: InputDecoration(labelText: tr('password')),
                  validator: (v) => (v == null || v.isEmpty) ? tr('required') : null,
                  onFieldSubmitted: (_) => _login(),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(onPressed: _forgot, child: Text(tr('forgot_password'))),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _login,
                    child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(tr('login')),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const RegisterScreen()),
                  ),
                  child: Text(tr('no_account')),
                ),
              ]),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _cnic = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  Future<void> _register() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AppService.instance.registerFamily(
        name: _name.text,
        email: _email.text,
        password: _password.text,
        phone: _phone.text,
        cnic: _cnic.text,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? tr('required') : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('register')), actions: const [LanguageButton()]),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _form,
              child: Column(children: [
                TextFormField(controller: _name, decoration: InputDecoration(labelText: tr('name')), validator: _req),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(labelText: tr('email')),
                  validator: _req,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: tr('phone')),
                  validator: _req,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _cnic,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: tr('cnic'), hintText: '35202-1234567-1'),
                  validator: _req,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: InputDecoration(labelText: tr('password')),
                  validator: (v) => (v == null || v.length < 6) ? 'Min 6 characters' : null,
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _register,
                    child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(tr('register')),
                  ),
                ),
                TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('have_account'))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}


/// Shows the 3 intro screens the first time the app is opened, then the login.
class OnboardingGate extends StatefulWidget {
  const OnboardingGate({super.key});
  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  bool? _seen;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance()
        .then((p) => p.getBool('onboarding_seen') ?? false)
        .catchError((_) => true)
        .then((v) {
      if (mounted) setState(() => _seen = v);
    });
  }

  Future<void> _finish() async {
    setState(() => _seen = true);
    try {
      (await SharedPreferences.getInstance()).setBool('onboarding_seen', true);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_seen == null) return const Scaffold(body: SizedBox());
    if (_seen!) return const LoginScreen();
    return OnboardingScreen(onDone: _finish);
  }
}

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  static const _icons = [Icons.chat_bubble_outline, Icons.verified_user_outlined, Icons.tablet_android_outlined];
  static const _chips = [Color(0xFFFEF3C7), Color(0xFFDCFCE7), Color(0xFFDCF3E3)];

  @override
  Widget build(BuildContext context) {
    final n = _step + 1;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(children: [
            Row(children: [
              Text('${tr('step_of')} $n / 3', style: const TextStyle(color: mutedInk, fontWeight: FontWeight.w600)),
              const Spacer(),
              const LanguageButton(onDark: false),
              TextButton(onPressed: widget.onDone, child: Text(tr('skip'))),
            ]),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(children: [
                    Container(
                      width: 220,
                      height: 220,
                      decoration: BoxDecoration(color: brandMint, borderRadius: BorderRadius.circular(48)),
                      child: Stack(alignment: Alignment.center, children: [
                        Positioned(
                          top: 26,
                          left: 26,
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        Positioned(
                          bottom: 28,
                          right: 24,
                          child: Container(
                            width: 56,
                            height: 22,
                            decoration: BoxDecoration(color: _chips[_step], borderRadius: BorderRadius.circular(99)),
                          ),
                        ),
                        Container(
                          width: 110,
                          height: 110,
                          decoration: BoxDecoration(color: brandColor, borderRadius: BorderRadius.circular(34)),
                          child: Icon(_icons[_step], color: Colors.white, size: 52),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 36),
                    Text(tr('onb${n}_t'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: inkColor)),
                    const SizedBox(height: 12),
                    Text(tr('onb${n}_b'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15, height: 1.6, color: mutedInk)),
                  ]),
                ),
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 3; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: i == _step ? 28 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == _step ? brandColor : lineColor,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
            ]),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _step < 2 ? () => setState(() => _step++) : widget.onDone,
                child: Text(_step < 2 ? tr('next') : tr('get_started')),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
