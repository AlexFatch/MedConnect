import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'clinic.dart';
import 'core.dart';
import 'prefs.dart';
import 'screens.dart';
import 'widgets.dart';
import 'theme.dart';

Future<int?> pickMedicine(BuildContext c, List<dynamic> meds) => showDialog<int>(
    context: c,
    builder: (d) => SimpleDialog(title: const Text('Choose medicine'), children: [
          for (final m in meds) SimpleDialogOption(onPressed: () => Navigator.pop(d, m['id'] as int), child: Text('${m['name']}${m['rx_only'] ? ' (prescription only)' : ''}')),
        ]));

Widget twoTabs(String a, Widget first, String b, Widget second) => DefaultTabController(
    length: 2,
    child: Column(children: [
      Material(
          color: BrandColors.panel,
          child: TabBar(
              indicatorColor: BrandColors.lime,
              indicatorWeight: 4,
              indicatorSize: TabBarIndicatorSize.tab,
              labelColor: BrandColors.ink,
              unselectedLabelColor: BrandColors.textMuted,
              tabs: [Tab(text: a), Tab(text: b)])),
      Expanded(child: TabBarView(children: [first, second])),
    ]));

List<Tab_> rxTabs(String role, WidgetRef ref, Map<int, int> cart, void Function(int) go) {
  final base = appTabs(role, ref, cart, go);
  final api = ref.read(apiProvider);
  Future<List<dynamic>> catalog() async => (await api.get('/rx/catalog')).data as List;

  Future<void> showPhoto(BuildContext c, int id) async {
    try {
      final r = await api.get<List<int>>('/prescriptions/$id/photo', options: Options(responseType: ResponseType.bytes));
      if (c.mounted) await showDialog(context: c, builder: (_) => Dialog(child: InteractiveViewer(child: Image.memory(Uint8List.fromList(r.data!)))));
    } catch (e) {
      if (c.mounted) toast(c, message(e));
    }
  }

  Widget list(bool patient) => ApiList('/prescriptions', (c, p, act) => row(
          patient && Prefs.discreet.value ? 'Prescription ${p['id']}' : '${p['medicine']}${patient ? '' : ', patient #${p['patient_id']}'}',
          '${p['expired'] ? 'expired' : p['status']}, ${p['qty_left']} left\n${p['dosage'] ?? 'Awaiting pharmacist'}', [
        if (patient && Prefs.discreet.value) btn('Show name', () => toast(c, p['medicine'])),
        if (p['photo']) btn('View photo', () => showPhoto(c, p['id'])),
        if (patient && p['status'] == 'verified' && !p['expired'] && p['qty_left'] > 0)
          btn('Add to cart', () { cart[p['medicine_id']] = p['qty_left']; toast(c, 'Added. Place the order from Pharmacy.'); }),
        if (!patient && p['status'] == 'pending') ...[
          btn('Verify', () async {
            final v = p['photo'] ? await ask(c, 'As written on the prescription', ['Quantity', 'Dosage and duration']) : <String>[];
            if (v != null) await act(() => api.post('/prescriptions/${p['id']}/review', data: {'approve': true, if (v.isNotEmpty) 'qty': v[0], if (v.isNotEmpty) 'dosage': v[1]}));
          }),
          btn('Reject', () => act(() => api.post('/prescriptions/${p['id']}/review', data: {'approve': false}))),
        ],
      ]), header: (c, act) => patient
          ? btn('Upload paper prescription', () => act(() async {
                final id = await pickMedicine(c, (await catalog()).where((m) => m['rx_only']).toList());
                if (id == null) return;
                final photo = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80, maxWidth: 1600);
                if (photo == null) return;
                await catalog(); // refreshes the login first: an upload body cannot be replayed
                await api.post('/prescriptions/upload', data: FormData.fromMap({'medicine_id': id, 'file': await MultipartFile.fromFile(photo.path, filename: 'rx.jpg')}));
              }))
          : btn('Set prescription-only medicines', () => act(() async {
                final id = await pickMedicine(c, await catalog());
                if (id != null) await api.post('/rx/catalog/$id/toggle');
              })));

  if (role == 'patient') {
    return [for (var i = 0; i < base.length; i++) i == 2 ? ('Records', Icons.folder_outlined, twoTabs('Orders', base[2].$3, 'Prescriptions', list(true))) : base[i]];
  }
  if (role == 'pharmacy') return [...base, ('Scripts', Icons.description, list(false))];
  if (role == 'doctor') {
    return [...base, ('Prescribe', Icons.edit_note, ApiList('/appointments', (c, a, act) => row('${a['with']}, ${when(a['starts_at'])}', a['status'], [
          if (a['paid']) btn('Write prescription', () => act(() async {
                final id = await pickMedicine(c, await catalog());
                if (id == null || !c.mounted) return;
                final v = await ask(c, 'Prescription', ['Quantity', 'Dosage and duration']);
                if (v == null) return;
                await api.post('/appointments/${a['id']}/prescriptions', data: {'medicine_id': id, 'qty': v[0], 'dosage': v[1]});
                if (c.mounted) toast(c, 'Prescription sent');
              })),
        ])))];
  }
  return base;
}
