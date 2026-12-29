import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core.dart';
import 'screens.dart';
import 'theme.dart';
import 'widgets.dart';

String when(String iso) {
  final t = DateTime.parse(iso).toLocal();
  return '${t.day}/${t.month}/${t.year} at ${t.hour}:${t.minute.toString().padLeft(2, '0')}';
}

void open(BuildContext c, String title, Widget body) => Navigator.push(
    c,
    MaterialPageRoute(
        builder: (_) => Scaffold(
            appBar: AppBar(title: Text(title)), body: SafeArea(child: body))));

List<Tab_> appTabs(
    String role, WidgetRef ref, Map<int, int> cart, void Function(int) go) {
  final base = tabsFor(role, ref, cart);
  final api = ref.read(apiProvider);
  Widget appointments() => ApiList(
      '/appointments',
      (c, a, act) => row(
              '${a['with']}, ${when(a['starts_at'])}',
              '${a['status']}, \$${a['fee']}${a['paid'] ? ' paid' : ''}${a['notes'] == null ? '' : '\nNotes: ${a['notes']}'}',
              [
                if (role == 'patient' && !a['paid'])
                  btn(
                      'Pay (test)',
                      () =>
                          act(() => api.post('/appointments/${a['id']}/pay'))),
                if (role == 'doctor' && a['status'] == 'booked' && a['paid'])
                  btn('Complete', () async {
                    final v = await ask(
                        c, 'Consultation notes', ['Notes and prescription']);
                    if (v != null)
                      await act(() => api.post(
                          '/appointments/${a['id']}/complete',
                          data: {'notes': v[0]}));
                  }),
              ]),
      header: role != 'doctor'
          ? null
          : (c, act) => Wrap(spacing: 8, children: [
                btn('My profile', () async {
                  final v = await ask(
                      c, 'Profile', ['Name (without Dr.)', 'Specialty']);
                  if (v != null)
                    await act(() => api.post('/doctor/profile',
                        data: {'name': v[0], 'specialty': v[1]}));
                }),
                btn('Add slot', () async {
                  final v = await ask(c, 'New slot',
                      ['Start, e.g. 2027-01-05 10:30', 'Fee in USD']);
                  if (v != null)
                    await act(() => api.post('/doctor/slots', data: {
                          'starts_at':
                              DateTime.parse(v[0]).toUtc().toIso8601String(),
                          'fee': v[1]
                        }));
                }),
              ]));
  final Tab_ chats = (
    'Messages',
    Icons.chat_bubble_outline,
    ApiList(
        '/chats',
        (c, p, _) => ListTile(
            title: Text(p['name']),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(c, p['name'], Chat(p['id']))))
  );
  final Tab_ visits = ('Appointments', Icons.calendar_month, appointments());

  if (role == 'doctor') return [visits, chats];
  if (role != 'patient') return base;
  return [
    ('Home', Icons.home, Home(shop: base[0].$3, go: go)),
    visits,
    ('Records', Icons.folder_outlined, base[1].$3),
    chats,
    (
      'Profile',
      Icons.person_outline,
      Center(
          child: FilledButton(
              onPressed: () => ref.read(authProvider.notifier).logout(),
              child: const Text('Log out')))
    ),
  ];
}

class Home extends ConsumerStatefulWidget {
  const Home({super.key, required this.shop, required this.go});
  final Widget shop;
  final void Function(int) go;
  @override
  ConsumerState<Home> createState() => _HomeState();
}

class _HomeState extends ConsumerState<Home> {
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

  Widget tile(double width, IconData icon, String title, String sub,
          VoidCallback? tap) =>
      SizedBox(
        width: width,
        child: Card(
          child: InkWell(
            onTap: tap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(children: [
                CircleAvatar(
                  backgroundColor: BrandColors.lime.withOpacity(0.2),
                  child: Icon(icon, color: BrandColors.black),
                ),
                const SizedBox(height: 8),
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    textAlign: TextAlign.center),
                Text(sub,
                    style: const TextStyle(fontSize: 12),
                    textAlign: TextAlign.center),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final text = Theme.of(context).textTheme;
    return ListView(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 20 + MediaQuery.paddingOf(context).bottom),
        children: [
          Text(
              h < 12
                  ? 'Good morning'
                  : h < 17
                      ? 'Good afternoon'
                      : 'Good evening',
              style: text.titleMedium),
          Text('Your health,\nsorted in one place.',
              style:
                  text.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: BrandColors.black,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: BrandColors.lime, width: 1),
            ),
            child: Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Book an appointment',
                          style:
                              text.titleLarge?.copyWith(color: Colors.white)),
                      const Text('Talk to a doctor from your phone.',
                          style: TextStyle(color: Colors.white)),
                      const SizedBox(height: 12),
                      FilledButton(
                          onPressed: book, child: const Text('Book now')),
                    ]),
              ),
              const Icon(Icons.event_available,
                  size: 72, color: BrandColors.limeBright),
            ]),
          ),
          const SizedBox(height: 20),
          Text('Our services', style: text.titleMedium),
          LayoutBuilder(builder: (c, box) {
            final w = (box.maxWidth - 8) / 2;
            return Wrap(spacing: 8, children: [
              tile(w, Icons.monitor_heart, 'Consultation', 'Talk to a doctor',
                  book),
              tile(w, Icons.medication, 'Medication', 'Order your meds',
                  () => open(context, 'Pharmacy', widget.shop)),
              tile(w, Icons.science, 'Lab tests', 'Coming soon', null),
              tile(w, Icons.health_and_safety, 'Health checkup', 'Coming soon',
                  null),
            ]);
          }),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
                onPressed: () => widget.go(2),
                icon: const Icon(Icons.local_shipping_outlined),
                label: const Text('My orders')),
            OutlinedButton.icon(
                onPressed: () => widget.go(3),
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Messages')),
          ]),
          const SizedBox(height: 12),
          Text('Upcoming appointment', style: text.titleMedium),
          FutureBuilder(
            future: ref.read(apiProvider).get('/appointments'),
            builder: (c, s) {
              if (s.hasError) return Text(message(s.error!));
              if (!s.hasData) return const LinearProgressIndicator();
              final next = (s.data!.data as List).where((a) =>
                  a['status'] == 'booked' &&
                  DateTime.parse(a['starts_at']).isAfter(DateTime.now()));
              if (next.isEmpty)
                return const Text('No upcoming appointment. Tap Book now.');
              final a = next.first;
              return Card(
                  child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person)),
                      title: Text(a['with']),
                      subtitle:
                          Text('${a['specialty']}\n${when(a['starts_at'])}'),
                      onTap: () => widget.go(1)));
            },
          ),
        ]);
  }
}

class Chat extends ConsumerStatefulWidget {
  const Chat(this.other, {super.key});
  final int other;
  @override
  ConsumerState<Chat> createState() => _ChatState();
}


class _ChatState extends ConsumerState<Chat> {
  final input = TextEditingController();
  List<dynamic> messages = [];
  String? error;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(
        const Duration(seconds: 5), (_) => load()); // polling; WebSockets later
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final r = await ref.read(apiProvider).get('/chats/${widget.other}');
      if (mounted)
        setState(() {
          messages = r.data as List;
          error = null;
        });
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    }
  }

  Future<void> send() async {
    final t = input.text.trim();
    if (t.isEmpty) return;
    try {
      await ref
          .read(apiProvider)
          .post('/chats/${widget.other}', data: {'text': t});
      if (!mounted) return;
      input.clear();
      await load();
    } catch (e) {
      if (mounted) toast(context, message(e));
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        if (error != null) Text(error!),
        Expanded(
          child: ListView(
              reverse: true,
              padding: const EdgeInsets.all(12),
              children: [
                for (final m in messages)
                  Align(
                    alignment: m['mine']
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Card(
                      color: m['mine']
                          ? BrandColors.lime.withOpacity(0.2)
                          : Colors.white,
                      child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(
                            m['text'],
                            style: const TextStyle(color: Colors.black87),
                          )),
                    ),
                  ),
              ]),
        ),
        Row(children: [
          Expanded(
              child: TextField(
                  controller: input,
                  decoration: const InputDecoration(
                      hintText: 'Write a message',
                      contentPadding: EdgeInsets.all(12)))),
          IconButton(
              tooltip: 'Send', icon: const Icon(Icons.send), onPressed: send),
        ]),
      ]);
}
