import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'admin.dart';
import 'clinic.dart' show Chat, open, when;
import 'core.dart';
import 'glass.dart';
import 'screens.dart';
import 'theme.dart';
import 'widgets.dart';
import 'home.dart';

/// Other roles keep their tabs; patients get the new screens.
List<Tab_> shellTabs(
    String role, WidgetRef ref, Map<int, int> cart, void Function(int) go) {
  final base = allTabs(role, ref, cart, go);
  if (role != 'patient') return base;
  final shop = tabsFor(role, ref, cart)[0].$3;
  return [
    ('Home', Icons.home_rounded, AnimatedHome(shop: shop, go: go)),
    ('Visits', Icons.calendar_month, PatientVisits(go: go)),
    ('Records', Icons.folder_outlined, base[2].$3),
    ('Chats', Icons.chat_bubble_outline, const PatientChats()),
    ('Profile', Icons.person_outline, const PatientProfile()),
  ];
}

EdgeInsets _pad(BuildContext c) =>
    EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(c).bottom);

Widget avatar(String name) {
  final initials = name
      .replaceFirst('Dr. ', '')
      .split(' ')
      .where((w) => w.isNotEmpty && !w.startsWith('#'))
      .take(2)
      .map((w) => w[0].toUpperCase())
      .join();
  return CircleAvatar(
      radius: 24,
      backgroundColor: BrandColors.black,
      foregroundColor: BrandColors.limeBright,
      child: Text(initials,
          style: const TextStyle(fontWeight: FontWeight.w700)));
}

class Dock extends StatelessWidget {
  const Dock(
      {super.key,
      required this.tabs,
      required this.index,
      required this.onTap});
  final List<Tab_> tabs;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Glass(
          radius: 32,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Row(children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                    child: _DockItem(
                        tabs[i].$1, tabs[i].$2, i == index, () => onTap(i))),
            ]),
          ),
        ),
      );
}

class _DockItem extends StatefulWidget {
  const _DockItem(this.label, this.icon, this.active, this.onTap);
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  @override
  State<_DockItem> createState() => _DockItemState();
}

class _DockItemState extends State<_DockItem> {
  bool hover = false, down = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: widget.active,
        child: MouseRegion(
          onEnter: (_) => setState(() => hover = true),
          onExit: (_) => setState(() => hover = false),
          child: AnimatedScale(
            scale: down ? 0.92 : (hover ? 1.06 : 1),
            duration: const Duration(milliseconds: 120),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(26),
                onTap: widget.onTap,
                onHighlightChanged: (v) => setState(() => down = v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: BrandColors.lime
                        .withOpacity(widget.active ? 0.3 : 0),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    AnimatedScale(
                      scale: widget.active ? 1.15 : 1,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutBack,
                      child: Icon(widget.icon,
                          color: widget.active
                              ? BrandColors.black
                              : BrandColors.textMuted),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(widget.label,
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: widget.active
                                  ? FontWeight.w800
                                  : FontWeight.w500)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

class PatientHome extends ConsumerStatefulWidget {
  const PatientHome({super.key, required this.shop, required this.go});
  final Widget shop;
  final void Function(int) go;
  @override
  ConsumerState<PatientHome> createState() => _PatientHomeState();
}

class _PatientHomeState extends ConsumerState<PatientHome> {
  Future<void> book() async {
    final api = ref.read(apiProvider);
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Book a doctor')),
                  body: ApiList(
                      '/doctors/slots',
                      (c, s, act) => row('${s['with']}, ${s['specialty']}',
                              '${when(s['starts_at'])}, \$${s['fee']}', [
                            btn(
                                'Book',
                                () => act(() =>
                                    api.post('/appointments/${s['id']}/book'))),
                          ])),
                )));
    if (mounted) setState(() {});
  }

  Widget tile(IconData icon, String title, String sub, VoidCallback? tap) =>
      Expanded(
        child: Opacity(
          opacity: tap == null ? 0.55 : 1,
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: tap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  Icon(icon, size: 30),
                  const SizedBox(height: 8),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(sub,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 12, color: BrandColors.textMuted)),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget pair(Widget a, Widget b) => IntrinsicHeight(
      child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [a, const SizedBox(width: 4), b]));

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final h = DateTime.now().hour;
    return ListView(padding: _pad(context), children: [
      Text(
          h < 12
              ? 'Good morning'
              : h < 17
                  ? 'Good afternoon'
                  : 'Good evening',
          style: text.titleMedium),
      Text('Your health, sorted.',
          style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: BrandColors.black,
            borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Book an appointment',
                  style: text.titleLarge?.copyWith(color: BrandColors.card)),
              const SizedBox(height: 10),
              FilledButton(onPressed: book, child: const Text('Book now')),
            ]),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.event_available,
              size: 56, color: BrandColors.limeBright),
        ]),
      ),
      const SizedBox(height: 8),
      FutureBuilder(
        future: ref.read(apiProvider).get('/orders'),
        builder: (c, s) {
          final active = s.hasData
              ? (s.data!.data as List)
                  .where((o) =>
                      o['status'] != 'completed' ||
                      (o['delivery'] != null &&
                          o['delivery']['status'] != 'delivered'))
                  .length
              : null;
          return Card(
            child: ListTile(
              leading: const Icon(Icons.two_wheeler, color: BrandColors.orange),
              title: const Text('Orders and deliveries'),
              subtitle: Text(s.hasError
                  ? 'Could not load'
                  : active == null
                      ? 'Loading…'
                      : '$active active'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => widget.go(2),
            ),
          );
        },
      ),
      const SizedBox(height: 12),
      Text('Our services', style: text.titleMedium),
      pair(
          tile(Icons.monitor_heart, 'Consultation', 'Talk to a doctor', book),
          tile(Icons.medication, 'Medication', 'Order your meds',
              () => open(context, 'Pharmacy', widget.shop))),
      pair(tile(Icons.science, 'Lab tests', 'Coming soon', null),
          tile(Icons.health_and_safety, 'Checkup', 'Coming soon', null)),
    ]);
  }
}

class PatientVisits extends ConsumerWidget {
  const PatientVisits({super.key, required this.go});
  final void Function(int) go;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ApiList(
      '/appointments',
      (c, a, act) => Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                avatar(a['with']),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a['with'],
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800)),
                        Text(a['specialty'],
                            style: const TextStyle(
                                color: BrandColors.textMuted)),
                      ]),
                ),
                Text('\$${a['fee']}',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 10),
              Chip(
                  avatar: const Icon(Icons.schedule, size: 18),
                  label: Text(when(a['starts_at']))),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (!a['paid'])
                  // Swap this one call for Paynow in the next step
                  FilledButton.icon(
                      onPressed: () => act(() => ref
                          .read(apiProvider)
                          .post('/appointments/${a['id']}/pay')),
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text('Pay (test)'))
                else
                  FilledButton.icon(
                      onPressed: () => go(3),
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: const Text('Message doctor')),
                TextButton(
                    onPressed: () => showModalBottomSheet<void>(
                        context: c,
                        builder: (_) => SafeArea(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(20),
                                child: Column(children: [
                                  Text(a['notes'] ?? 'No notes yet.'),
                                  const SizedBox(height: 16),
                                  const OutlinedButton(
                                      onPressed: null,
                                      child: Text(
                                          'Cancel visit (not available yet)')),
                                ]),
                              ),
                            )),
                    child: const Text('Details')),
              ]),
            ]),
          ));
}

class PatientChats extends StatelessWidget {
  const PatientChats({super.key});

  @override
  Widget build(BuildContext context) => ApiList(
      '/chats',
      (c, p, _) => ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            leading: avatar(p['name']),
            title: Text(p['name'],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Doctor · ${p['last'] ?? 'No messages yet'}',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (p['at'] != null)
                    Text(when(p['at']).split(' at ').first,
                        style: const TextStyle(fontSize: 11)),
                  if (p['reply_due'] == true)
                    const Icon(Icons.circle,
                        size: 12, color: BrandColors.orange),
                ]),
            onTap: () => open(c, p['name'], Chat(p['id'])),
          ));
}

class PatientProfile extends ConsumerWidget {
  const PatientProfile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return ListView(padding: _pad(context), children: [
      FutureBuilder<String?>(
        future: store.read(key: 'email'),
        builder: (c, s) {
          final name = s.data?.split('@').first ?? 'Patient';
          return Card(
              child: ListTile(
                  contentPadding: const EdgeInsets.all(14),
                  leading: avatar(name),
                  title: Text(name, style: text.titleLarge),
                  subtitle: const Align(
                      alignment: Alignment.centerLeft,
                      child: StatusChip('Patient', BrandColors.lime))));
        },
      ),
      const SizedBox(height: 8),
      Text('Vitals', style: text.titleMedium),
      LayoutBuilder(builder: (c, box) {
        final w = (box.maxWidth - 4) / 2;
        return Wrap(spacing: 4, children: [
          for (final v in const [
            'Blood pressure',
            'Blood sugar',
            'Weight',
            'Height',
            'Temperature'
          ])
            SizedBox(
                width: w,
                child: Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(v,
                                  style: const TextStyle(
                                      color: BrandColors.textMuted)),
                              const Text('Not recorded',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                            ])))),
        ]);
      }),
      const Card(
          child: ListTile(
              leading: Icon(Icons.shield_outlined),
              title: Text('Account and security'),
              subtitle: Text('Password change coming soon'))),
      const SizedBox(height: 12),
      FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: BrandColors.black,
              foregroundColor: BrandColors.card),
          onPressed: () => ref.read(authProvider.notifier).logout(),
          icon: const Icon(Icons.logout),
          label: const Text('Log out')),
    ]);
  }
}
