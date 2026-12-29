import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'clinic.dart' show open, when;
import 'core.dart';
import 'screens.dart';
import 'theme.dart';
import 'widgets.dart';

class AnimatedHome extends ConsumerStatefulWidget {
  const AnimatedHome({super.key, required this.shop, required this.go});
  final Widget shop;
  final void Function(int) go;
  @override
  ConsumerState<AnimatedHome> createState() => _AnimatedHomeState();
}

class _AnimatedHomeState extends ConsumerState<AnimatedHome>
    with SingleTickerProviderStateMixin {
  static const art = [
    Icons.medication,
    Icons.monitor_heart,
    Icons.two_wheeler,
    Icons.local_pharmacy,
  ];
  late final pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));
  Timer? timer;
  int frame = 0;
  String? name;
  late Future<dynamic> visits, orders;

  @override
  void initState() {
    super.initState();
    load();
    ref.read(apiProvider).get('/me').then((r) {
      if (mounted) setState(() => name = r.data['name'] as String?);
    }).catchError((_) {}); // the greeting still works without a name
  }

  void load() {
    visits = ref.read(apiProvider).get('/appointments');
    orders = ref.read(apiProvider).get('/orders');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    timer?.cancel();
    if (MediaQuery.of(context).disableAnimations) {
      pulse.stop();
      return;
    }
    pulse.repeat(reverse: true);
    timer = Timer.periodic(const Duration(seconds: 2),
        (_) => setState(() => frame = (frame + 1) % art.length));
  }

  @override
  void dispose() {
    timer?.cancel();
    pulse.dispose();
    super.dispose();
  }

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
    if (mounted) setState(load);
  }

  Widget choice(IconData icon, String label, Color color, VoidCallback tap) =>
      Expanded(
        child: ScaleTransition(
          scale: Tween(begin: 1.0, end: 1.035).animate(
              CurvedAnimation(parent: pulse, curve: Curves.easeInOut)),
          child: Material(
            color: color,
            borderRadius: BorderRadius.circular(28),
            child: InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: tap,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
                child: Column(children: [
                  Icon(icon, size: 30, color: BrandColors.black),
                  const SizedBox(height: 6),
                  Text(label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: BrandColors.black,
                          fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
          ),
        ),
      );

  /// A card for the first matching item, or a short note.
  Widget next(Future<dynamic> future, bool Function(dynamic) match,
          String empty, IconData icon, String Function(dynamic) text, int tab) =>
      FutureBuilder(
        future: future,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator(color: BrandColors.orange);
          }
          if (s.hasError) return Text(message(s.error!));
          final found = (s.data!.data as List).where(match);
          return Card(
            child: ListTile(
              leading: Icon(icon, color: BrandColors.orange),
              title: Text(found.isEmpty ? empty : text(found.first)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => widget.go(tab),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.headlineSmall;
    return ListView(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
                color: BrandColors.black,
                borderRadius: BorderRadius.circular(28)),
            child: Column(children: [
              Text(name == null ? 'Welcome' : 'Welcome, $name',
                  textAlign: TextAlign.center,
                  style: title?.copyWith(
                      color: BrandColors.card, fontWeight: FontWeight.w800)),
              const SizedBox(height: 20),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                transitionBuilder: (child, a) => ScaleTransition(
                    scale: a,
                    child: FadeTransition(opacity: a, child: child)),
                child: Icon(art[frame],
                    key: ValueKey(frame),
                    size: 110,
                    color: BrandColors.limeBright),
              ),
              const SizedBox(height: 24),
              Row(children: [
                choice(
                    Icons.shopping_bag_outlined,
                    'Order Medicine',
                    BrandColors.lime,
                    () => open(context, 'Pharmacy', widget.shop)),
                const SizedBox(width: 14),
                choice(Icons.medical_services_outlined, 'See a Doctor',
                    BrandColors.card, book),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          next(
              visits,
              (a) =>
                  a['status'] == 'booked' &&
                  DateTime.parse(a['starts_at']).isAfter(DateTime.now()),
              'No upcoming visit',
              Icons.event,
              (a) => '${a['with']}, ${when(a['starts_at'])}',
              1),
          next(
              orders,
              (o) =>
                  o['delivery'] != null &&
                  o['delivery']['status'] != 'delivered',
              'No active delivery',
              Icons.two_wheeler,
              (o) => 'Order #${o['id']}: ${o['delivery']['status']}',
              2),
        ]);
  }
}
