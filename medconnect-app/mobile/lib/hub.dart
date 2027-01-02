import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'clinic.dart' show open;
import 'core.dart';
import 'info.dart';
import 'places.dart';
import 'prefs.dart';
import 'theme.dart';
import 'widgets.dart';

/// Verified repeat prescriptions that still have quantity left.
class Refills extends ConsumerStatefulWidget {
  const Refills({super.key, required this.go});
  final void Function(int) go;
  @override
  ConsumerState<Refills> createState() => _RefillsState();
}

class _RefillsState extends ConsumerState<Refills> {
  late Future<dynamic> data = ref.read(apiProvider).get('/prescriptions');
  final shown = <int>{};
  bool busy = false;

  Future<void> refill(Map p) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('Order your refill?'),
              content: Text(
                  '${p['qty_left']} units. You pay from Records afterwards.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Order')),
              ],
            ));
    if (yes != true || busy || !mounted) return;
    setState(() => busy = true);
    try {
      await ref.read(apiProvider).post('/orders', data: {
        'items': [
          {'medicine_id': p['medicine_id'], 'qty': p['qty_left']}
        ]
      });
      if (mounted) widget.go(2);
    } catch (e) {
      if (mounted) toast(context, message(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: data,
        builder: (c, s) {
          if (s.hasError) return Text(message(s.error!));
          if (!s.hasData) return const LinearProgressIndicator();
          final due = (s.data!.data as List).where((p) =>
              p['status'] == 'verified' &&
              !p['expired'] &&
              p['qty_left'] > 0);
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Your refills',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    if (due.isEmpty)
                      Text('Nothing to refill right now.',
                          style: TextStyle(color: BrandColors.textMuted)),
                    for (final p in due)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                            !Prefs.discreet.value || shown.contains(p['id'])
                                ? p['medicine']
                                : 'Item ${p['id']} (tap to show)'),
                        subtitle: Text('${p['qty_left']} left'),
                        onTap: () => setState(() => shown.contains(p['id'])
                            ? shown.remove(p['id'])
                            : shown.add(p['id'])),
                        trailing: FilledButton(
                            onPressed: busy ? null : () => refill(p),
                            child: const Text('Refill')),
                      ),
                  ]),
            ),
          );
        },
      );
}

class AccountHub extends ConsumerWidget {
  const AccountHub({super.key});

  Widget group(String title, List<Widget> children) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
            child: Text(title,
                style: TextStyle(
                    color: BrandColors.accentText,
                    fontWeight: FontWeight.w800))),
        Card(child: Column(children: children)),
      ]);

  Widget toggle(
          String key, ValueNotifier<bool> v, String title, String sub) =>
      ValueListenableBuilder<bool>(
          valueListenable: v,
          builder: (_, on, __) => SwitchListTile(
              title: Text(title),
              subtitle: Text(sub),
              value: on,
              onChanged: (x) => Prefs.set(key, x)));

  Widget soon(IconData icon, String title) => ListTile(
      enabled: false,
      leading: Icon(icon),
      title: Text(title),
      subtitle: const Text('Not available yet'));

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
          children: [
            const NameCard(),
            group('Vitals', [
              for (final v in const [
                'Blood pressure',
                'Blood sugar',
                'Weight',
                'Height',
                'Temperature'
              ])
                ListTile(
                    dense: true,
                    title: Text(v),
                    trailing: const Text('Not recorded')),
            ]),
            group('Privacy and alerts', [
              toggle('discreet', Prefs.discreet, 'Discreet mode',
                  'Hides medicine names in refills and prescriptions until you tap'),
              soon(Icons.group_outlined, 'Sponsor or family access'),
              soon(Icons.chat_outlined, 'WhatsApp reminders'),
            ]),
            group('App settings', [
              toggle('dark', Prefs.dark, 'Dark mode', 'Turn off for light mode'),
              toggle('glass', Prefs.glass, 'Glass effects',
                  'Turn off on older phones'),
              toggle('saver', Prefs.saver, 'Data saver',
                  'Checks for new messages less often'),
            ]),
            group('Support', [
              ListTile(
                  leading: const Icon(Icons.help_outline),
                  title: const Text('Help'),
                  onTap: () => open(context, 'Help', const HelpPage())),
              ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Sign out'),
                  onTap: () => ref.read(authProvider.notifier).logout()),
              ListTile(
                  leading: const Icon(Icons.delete_outline,
                      color: BrandColors.orange),
                  title: const Text('Delete account'),
                  subtitle: const Text('Request it from $helpNumber'),
                  onTap: () => open(context, 'Help', const HelpPage())),
            ]),
          ]);
}
