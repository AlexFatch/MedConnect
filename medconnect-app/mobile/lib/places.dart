import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'core.dart';
import 'patient.dart' show avatar;
import 'theme.dart';
import 'widgets.dart';

Future<Position> currentPosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw 'Turn on location on your phone.';
  }
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) {
    p = await Geolocator.requestPermission();
  }
  if (p == LocationPermission.denied ||
      p == LocationPermission.deniedForever) {
    throw 'Location permission is needed to save this place.';
  }
  return Geolocator.getCurrentPosition();
}

/// Returns the chosen saved place, or null if the sheet is closed.
Future<Map<String, dynamic>?> pickPlace(BuildContext context) =>
    showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const FractionallySizedBox(
          heightFactor: 0.7, child: _Places()),
    );

class _Places extends ConsumerWidget {
  const _Places();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiProvider);
    return ApiList(
      '/me/places',
      (c, p, act) => row(p['label'], p['address'], [
        FilledButton(
            onPressed: () => Navigator.pop(c, p),
            child: const Text('Deliver here')),
        TextButton(
            onPressed: () => act(() => api.delete('/me/places/${p['id']}')),
            child: const Text('Delete')),
      ]),
      header: (c, act) => FilledButton.icon(
        icon: const Icon(Icons.my_location),
        label: const Text('Add where I am now'),
        onPressed: () async {
          final v = await ask(
              c, 'New location', ['Label, e.g. Home', 'Address or landmark']);
          if (v == null) return;
          await act(() async {
            final at = await currentPosition();
            await api.post('/me/places', data: {
              'label': v[0],
              'address': v[1],
              'lat': at.latitude,
              'lng': at.longitude
            });
          });
        },
      ),
    );
  }
}

class NameCard extends ConsumerStatefulWidget {
  const NameCard({super.key});
  @override
  ConsumerState<NameCard> createState() => _NameCardState();
}

class _NameCardState extends ConsumerState<NameCard> {
  String? name;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await ref.read(apiProvider).get('/me');
      if (mounted) setState(() => name = r.data['name'] as String?);
    } catch (e) {
      if (mounted) toast(context, message(e));
    }
  }

  Future<void> edit() async {
    final v = await ask(context, 'Your name', ['Full name']);
    if (v == null) return;
    try {
      await ref.read(apiProvider).put('/me', data: {'name': v[0]});
      await load();
    } catch (e) {
      if (mounted) toast(context, message(e));
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          contentPadding: const EdgeInsets.all(14),
          leading: avatar(name ?? 'Patient'),
          title: Text(name ?? 'Add your name',
              style: Theme.of(context).textTheme.titleLarge),
          subtitle: const Text('Patient'),
          trailing: const Icon(Icons.edit, color: BrandColors.textMuted),
          onTap: edit,
        ),
      );
}
