import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'clinic.dart';
import 'core.dart';
import 'screens.dart';
import 'widgets.dart';
import 'theme.dart';
import 'screens/splash_screen.dart';

void main() => runApp(const ProviderScope(child: MyApp()));

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MedConnect',
        theme: buildMedConnectTheme(),
        home: const SplashScreen(next: AuthGate()),
      );
}

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(authProvider)
      .when(
        data: (role) => role == null ? const Login() : Shell(role),
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (e, _) => const Login(),
      );
}

class Shell extends ConsumerStatefulWidget {
  const Shell(this.role, {super.key});
  final String role;
  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  int index = 0;
  final cart = <int, int>{};
  @override
  Widget build(BuildContext context) {
    final tabs =
        appTabs(widget.role, ref, cart, (i) => setState(() => index = i));
    return Scaffold(
      appBar: AppBar(title: Text(tabs[index].$1), actions: [
        IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authProvider.notifier).logout()),
      ]),
      body: SafeArea(child: tabs[index].$3),
      bottomNavigationBar: tabs.length < 2
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) => setState(() => index = i),
              destinations: [
                for (final t in tabs)
                  NavigationDestination(icon: Icon(t.$2), label: t.$1)
              ],
            ),
    );
  }
}

class Login extends ConsumerStatefulWidget {
  const Login({super.key});
  @override
  ConsumerState<Login> createState() => _LoginState();
}

class _LoginState extends ConsumerState<Login> {
  final email = TextEditingController(),
      password = TextEditingController(),
      token = TextEditingController();
  bool register = false, busy = false;

  Future<void> submit() async {
    setState(() => busy = true);
    try {
      if (register) {
        await ref.read(apiProvider).post('/auth/register', data: {
          'email': email.text.trim(),
          'password': password.text,
          'token': token.text.trim()
        });
        if (mounted) {
          toast(context, 'Account created. Log in.');
          setState(() => register = false);
        }
      } else {
        await ref
            .read(authProvider.notifier)
            .login(email.text.trim(), password.text);
      }
    } catch (e) {
      if (mounted) toast(context, message(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('MedConnect',
                        style: Theme.of(context).textTheme.headlineLarge),
                    TextField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Email')),
                    TextField(
                        controller: password,
                        obscureText: true,
                        decoration: const InputDecoration(
                            labelText: 'Password (8+ characters)')),
                    if (register)
                      TextField(
                          controller: token,
                          decoration: const InputDecoration(
                              labelText: 'Registration token')),
                    const SizedBox(height: 16),
                    FilledButton(
                        onPressed: busy ? null : submit,
                        child: Text(register ? 'Create account' : 'Log in')),
                    TextButton(
                        onPressed: () => setState(() => register = !register),
                        child: Text(register
                            ? 'I already have an account'
                            : 'Register with a token')),
                  ]),
            ),
          ),
        ),
      );
}
