import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core.dart';
import 'screens/splash_screen.dart';
import 'theme.dart';
import 'chat.dart';
import 'info.dart';
import 'glass.dart';
import 'patient.dart';
import 'prefs.dart';
import 'screens/auth_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Prefs.load();
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: Prefs.dark,
        builder: (context, dark, _) {
          final theme = buildMedConnectTheme(dark);
          // Repaint open screens too, without losing where the user is
          WidgetsBinding.instance.addPostFrameCallback((_) {
            void redraw(Element e) {
              e.markNeedsBuild();
              e.visitChildren(redraw);
            }

            (context as Element).visitChildren(redraw);
          });
          return MaterialApp(
            title: 'MedConnect',
            theme: theme,
            home: const SplashScreen(next: AuthGate()),
          );
        },
      );
}

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => GlassBackground(
        child: ref.watch(authProvider).when(
              data: (role) => role == null ? const AuthScreen() : Shell(role),
              loading: () => const Scaffold(
                  body: Center(child: CircularProgressIndicator())),
              error: (e, _) => const AuthScreen(),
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
        shellTabs(widget.role, ref, cart, (i) => setState(() => index = i));
    return GlassBackground(
      child: Scaffold(
        extendBody: true,
        endDrawer: widget.role == 'patient'
            ? PatientMenu(go: (i) => setState(() => index = i))
            : null,
        appBar: AppBar(
            title: Text(tabs[index].$1),
            actions: widget.role == 'patient'
                ? null
                : [
                    IconButton(
                        tooltip: 'Light or dark',
                        icon: const Icon(Icons.brightness_6),
                        onPressed: () =>
                            Prefs.set('dark', !Prefs.dark.value)),
                    IconButton(
                        tooltip: 'Log out',
                        icon: const Icon(Icons.logout),
                        onPressed: () =>
                            ref.read(authProvider.notifier).logout()),
                  ]),
        body: SafeArea(
          bottom: false,
          child: Heartbeat(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              child: KeyedSubtree(key: ValueKey(index), child: tabs[index].$3),
            ),
          ),
        ),
        bottomNavigationBar: tabs.length < 2
            ? null
            : Dock(
                tabs: tabs,
                index: index,
                onTap: (i) => setState(() => index = i)),
      ),
    );
  }
}
