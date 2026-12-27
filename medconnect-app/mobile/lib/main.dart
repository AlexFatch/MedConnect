import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'admin.dart';
import 'core.dart';
import 'screens/splash_screen.dart';
import 'theme.dart';
import 'widgets.dart';
import 'widgets/brand_logo.dart';
import 'glass.dart';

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
  Widget build(BuildContext context, WidgetRef ref) => GlassBackground(
        child: ref.watch(authProvider).when(
              data: (role) => role == null ? const Login() : Shell(role),
              loading: () =>
                  const Scaffold(body: Center(child: CircularProgressIndicator())),
              error: (e, _) => const Login(),
            ),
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
    // allTabs wraps rxTabs and appTabs: admin money/activity and prescriptions
    final tabs =
        allTabs(widget.role, ref, cart, (i) => setState(() => index = i));
    return GlassBackground(
      child: Scaffold(
        extendBody: true,
        appBar: AppBar(title: Text(tabs[index].$1), actions: [
          IconButton(
              tooltip: 'Log out',
              icon: const Icon(Icons.logout),
              onPressed: () => ref.read(authProvider.notifier).logout()),
        ]),
        body: SafeArea(
          bottom: false,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            child: KeyedSubtree(key: ValueKey(index), child: tabs[index].$3),
          ),
        ),
        bottomNavigationBar: tabs.length < 2
            ? null
            : SafeArea(
                minimum: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Glass(
                  child: NavigationBar(
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    selectedIndex: index,
                    onDestinationSelected: (i) => setState(() => index = i),
                    destinations: [
                      for (final t in tabs)
                        NavigationDestination(icon: Icon(t.$2), label: t.$1)
                    ],
                  ),
                ),
              ),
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
  bool register = false, busy = false, hidden = true;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    token.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      if (register) {
        final r = await ref.read(apiProvider).post('/auth/register', data: {
          'email': email.text.trim(),
          'password': password.text,
          'token': token.text.trim()
        });
        if (mounted) {
          toast(
              context,
              r.data['is_verified'] == true
                  ? 'Account created. Log in.'
                  : 'Account created. An admin must approve it before you can log in.');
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
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: BrandColors.black,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: MedConnectLogo(size: 80)),
                    ),
                    Expanded(
                      child: Container(
                        padding: EdgeInsets.fromLTRB(24, 28, 24,
                            24 + MediaQuery.of(context).padding.bottom),
                        decoration: const BoxDecoration(
                          color: BrandColors.surface,
                          borderRadius:
                              BorderRadius.vertical(top: Radius.circular(28)),
                        ),
                        child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                  register
                                      ? 'Create your account'
                                      : 'Welcome back',
                                  style: text.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 20),
                              TextField(
                                controller: email,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.email],
                                autocorrect: false,
                                decoration: const InputDecoration(
                                    labelText: 'Email',
                                    prefixIcon: Icon(Icons.mail_outline)),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: password,
                                obscureText: hidden,
                                textInputAction: register
                                    ? TextInputAction.next
                                    : TextInputAction.done,
                                autofillHints: const [AutofillHints.password],
                                onSubmitted: register ? null : (_) => submit(),
                                decoration: InputDecoration(
                                  labelText: 'Password (8+ characters)',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    tooltip: hidden
                                        ? 'Show password'
                                        : 'Hide password',
                                    icon: Icon(hidden
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined),
                                    onPressed: () =>
                                        setState(() => hidden = !hidden),
                                  ),
                                ),
                              ),
                              if (register) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: token,
                                  autocorrect: false,
                                  onSubmitted: (_) => submit(),
                                  decoration: const InputDecoration(
                                      labelText: 'Registration token',
                                      prefixIcon: Icon(Icons.key_outlined)),
                                ),
                              ],
                              const SizedBox(height: 20),
                              FilledButton(
                                onPressed: busy ? null : submit,
                                child: busy
                                    ? const SizedBox.square(
                                        dimension: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: BrandColors.orange))
                                    : Text(
                                        register ? 'Create account' : 'Log in'),
                              ),
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () =>
                                        setState(() => register = !register),
                                child: Text(register
                                    ? 'I already have an account'
                                    : 'Register with a token'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
