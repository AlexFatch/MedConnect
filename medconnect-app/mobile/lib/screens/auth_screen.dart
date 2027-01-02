import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core.dart';
import '../../glass.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../widgets/brand_logo.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final name = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController(),
      confirm = TextEditingController(),
      token = TextEditingController();
  bool register = true, busy = false;
  bool? approved; // set after a successful sign-up

  @override
  void dispose() {
    for (final c in [name, email, password, confirm, token]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> run(Future<void> Function() call) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      await call();
    } catch (e) {
      if (mounted) toast(context, message(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> signUp() => run(() async {
        if (name.text.trim().length < 2) throw 'Enter your full name.';
        if (password.text.length < 8) throw 'Use 8 or more characters.';
        if (password.text != confirm.text) throw 'Passwords do not match.';
        final r = await ref.read(apiProvider).post('/auth/register', data: {
          'email': email.text.trim(),
          'password': password.text,
          'token': token.text.trim()
        });
        if (mounted) {
          setState(() => approved = r.data['is_verified'] == true);
        }
      });

  Future<void> logIn({String? fullName}) =>
      run(() => ref.read(authProvider.notifier).login(
          email.text.trim(), password.text,
          name: fullName));

  Widget field(TextEditingController c, String label, IconData icon,
          {bool secret = false, TextInputType? type}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          obscureText: secret,
          keyboardType: type,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          decoration:
              InputDecoration(hintText: label, prefixIcon: Icon(icon)),
        ),
      );

  Widget button(String label, VoidCallback tap) => FilledButton(
        onPressed: busy ? null : tap,
        child: busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2.5, color: BrandColors.orange))
            : Text(label),
      );

  Widget success() => Column(
        key: const ValueKey('done'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: const Icon(Icons.check_circle_outline,
                size: 110, color: BrandColors.lime),
          ),
          const SizedBox(height: 16),
          Text(
              approved!
                  ? 'Your account is ready.'
                  : 'Account created. An admin must approve it before you can log in.',
              textAlign: TextAlign.center),
          const SizedBox(height: 20),
          button(approved! ? 'Continue' : 'Back to log in', () {
            if (approved!) {
              logIn(fullName: name.text.trim());
            } else {
              setState(() {
                approved = null;
                register = false;
              });
            }
          }),
        ],
      );

  Widget form() {
    final items = <Widget>[
      if (register) field(name, 'Full name', Icons.person_outline),
      field(email, 'Email address', Icons.mail_outline,
          type: TextInputType.emailAddress),
      field(password, 'Password', Icons.lock_outline, secret: true),
      if (register) ...[
        field(confirm, 'Confirm password', Icons.lock_outline, secret: true),
        field(token, 'Registration token', Icons.key_outlined),
      ],
      const SizedBox(height: 4),
      button(register ? 'Sign Up' : 'Log in', register ? signUp : logIn),
      TextButton(
          onPressed:
              busy ? null : () => setState(() => register = !register),
          child: Text(register
              ? 'Already have an account? Log in'
              : 'New here? Create an account')),
    ];
    return Column(
        key: ValueKey(register),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++)
            Entrance(i, child: items[i]),
        ]);
  }

  @override
  Widget build(BuildContext context) => GlassBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  MedConnectLogo(size: 68, darkBackground: BrandColors.dark),
                  const SizedBox(height: 20),
                  Text(register ? 'Create Account' : 'Welcome back',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 20),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: approved == null ? form() : success(),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}
