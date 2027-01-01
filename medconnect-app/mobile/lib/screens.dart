import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core.dart';
import 'glass.dart';
import 'widgets.dart';

typedef Tab_ = (String, IconData, Widget);
const mockPoint = {
  'lat': -17.8292,
  'lng': 31.0522
}; // MOCK GPS: replace with a location plugin

Widget btn(String label, VoidCallback tap) => FilledButton.tonalIcon(
    onPressed: tap,
    icon: Icon(actionIcon(label), size: 18),
    label: Text(label));
Widget earnings() => ApiList('/earnings',
    (c, e, _) => row('\$${e['payout']}', '${e['type']} #${e['ref']}'));

List<Tab_> tabsFor(String role, WidgetRef ref, Map<int, int> cart) {
  final api = ref.read(apiProvider);
  Widget orders(bool patient) => ApiList('/orders', (c, o, act) {
        final d = o['delivery'];
        return row(
            'Order #${o['id']}: \$${o['total']}',
            '${o['status']}, ${o['paid'] ? 'paid' : 'unpaid'}'
                '${d == null ? '' : '\nDelivery ${d['status']}${d['fee'] == null ? '' : ', fee \$${d['fee']}'}'}'
                '${patient && d != null ? '\nDelivery code: ${d['otp']} (give it to the rider on arrival)' : ''}',
            [
              if (patient && !o['paid'])
                btn('Pay (test)',
                    () => act(() => api.post('/dev/pay/order/${o['id']}'))),
              if (patient && d == null)
                btn(
                    'Request delivery',
                    () => act(() => api.post('/orders/${o['id']}/delivery',
                        data: mockPoint))),
              if (patient && d != null && d['fee'] != null && !d['paid'])
                btn('Pay delivery (test)',
                    () => act(() => api.post('/dev/pay/delivery/${d['id']}'))),
              if (!patient && o['status'] != 'completed')
                btn('Next status',
                    () => act(() => api.post('/orders/${o['id']}/advance'))),
              if (!patient && d?['status'] == 'requested')
                btn(
                    'Dispatch rider',
                    () => act(() => api.post('/deliveries/${d['id']}/dispatch',
                        data: mockPoint))),
            ]);
      },
          empty: !patient
              ? null
              : Builder(
                  builder: (c) => FilledButton(
                    onPressed: () => Navigator.push(
                      c,
                      MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('Pharmacy')),
                          body: tabsFor(role, ref, cart)[0].$3,
                        ),
                      ),
                    ),
                    child: const Text('Browse medicines'),
                  ),
                ));

  return switch (role) {
    'patient' => [
        (
          'Pharmacy',
          Icons.medication,
          ApiList(
              '/medicines',
              (c, m, act) =>
                  row(m['name'], '\$${m['price']}, ${m['stock']} in stock', [
                    btn('Add to cart', () {
                      cart.update(m['id'], (q) => q + 1, ifAbsent: () => 1);
                      toast(c, 'Added to cart');
                    }),
                  ]),
              header: (c, act) => Wrap(spacing: 8, children: [
                    btn(
                        'Place order',
                        () => act(() async {
                              if (cart.isEmpty) throw 'Your cart is empty.';
                              await api.post('/orders', data: {
                                'items': [
                                  for (final e in cart.entries)
                                    {'medicine_id': e.key, 'qty': e.value}
                                ]
                              });
                              cart.clear();
                              if (c.mounted) toast(c, 'Order placed');
                            })),
                    TextButton(
                        onPressed: () {
                          cart.clear();
                          toast(c, 'Cart cleared');
                        },
                        child: const Text('Clear cart')),
                  ]))
        ),
        ('Orders', Icons.local_shipping, orders(true)),
      ],
    'pharmacy' => [
        ('Orders', Icons.receipt_long, orders(false)),
        (
          'Inventory',
          Icons.inventory_2,
          ApiList(
              '/my/medicines',
              (c, m, _) =>
                  row(m['name'], '\$${m['price']}, ${m['stock']} in stock'),
              header: (c, act) => btn('Add medicine', () async {
                    final v = await ask(
                        c, 'Add medicine', ['Name', 'Price', 'Stock']);
                    if (v != null)
                      await act(() => api.post('/medicines',
                          data: {'name': v[0], 'price': v[1], 'stock': v[2]}));
                  }))
        ),
        ('Earnings', Icons.payments, earnings()),
      ],
    'driver' => [
        (
          'Jobs',
          Icons.work,
          ApiList(
              '/driver/jobs',
              (c, j, act) => row('Job #${j['id']}', 'Fee \$${j['fee']}', [
                    btn(
                        'Accept',
                        () => act(
                            () => api.post('/deliveries/${j['id']}/accept'))),
                    btn(
                        'Reject',
                        () => act(
                            () => api.post('/deliveries/${j['id']}/reject'))),
                  ]),
              header: (c, act) => Wrap(spacing: 8, children: [
                    btn(
                        'Go online',
                        () => act(() => api
                            .post('/driver/online', data: {'online': true}))),
                    btn(
                        'Go offline',
                        () => act(() => api
                            .post('/driver/online', data: {'online': false}))),
                  ]))
        ),
        (
          'Active',
          Icons.two_wheeler,
          ApiList(
              '/driver/active',
              (c, d, act) => row('Delivery #${d['id']}', d['status'], [
                    btn(
                        'Send location (test)',
                        () => act(() => api.post('/deliveries/${d['id']}/ping',
                            data: mockPoint))),
                    if (d['status'] == 'accepted')
                      btn(
                          'Picked up',
                          () => act(
                              () => api.post('/deliveries/${d['id']}/pickup'))),
                    if (d['status'] == 'picked_up')
                      btn('Enter code', () async {
                        final v =
                            await ask(c, 'Delivery code', ['6-digit code']);
                        if (v != null)
                          await act(() => api.post(
                              '/deliveries/${d['id']}/confirm',
                              data: {'code': v[0]}));
                      }),
                  ]))
        ),
        ('Payouts', Icons.payments, earnings()),
      ],
    'admin' => [
        (
          'Users',
          Icons.people,
          ApiList(
              '/admin/users',
              (c, u, act) => row(
                      u['email'],
                      '${u['role']}${u['verified'] ? '' : ', awaiting approval'}${u['active'] ? '' : ', suspended'}',
                      [
                        if (!u['verified'])
                          btn(
                              'Approve',
                              () => act(() =>
                                  api.post('/admin/users/${u['id']}/approve'))),
                        if (u['active'] && u['role'] != 'admin')
                          btn(
                              'Suspend',
                              () => act(() =>
                                  api.post('/admin/users/${u['id']}/suspend'))),
                      ]))
        ),
        (
          'Tokens',
          Icons.key,
          ApiList(
              '/admin/tokens',
              (c, t, act) => row(
                      '${t['role']} token #${t['id']}',
                      'Used ${t['used']} of ${t['max']}${t['revoked'] ? ', revoked' : ''}',
                      [
                        if (!t['revoked'])
                          btn(
                              'Revoke',
                              () => act(() =>
                                  api.post('/admin/tokens/${t['id']}/revoke'))),
                      ]),
              header: (c, act) => btn('New token', () async {
                    final v = await ask(c, 'New token',
                        ['Role (patient, doctor, pharmacy, driver)']);
                    if (v == null) return;
                    await act(() async {
                      final r =
                          await api.post('/admin/tokens', data: {'role': v[0]});
                      if (c.mounted)
                        await showDialog(
                            context: c,
                            builder: (_) => AlertDialog(
                                title: const Text('Copy it now'),
                                content: SelectableText(r.data['token'])));
                    });
                  }))
        ),
        (
          'Ledger',
          Icons.account_balance,
          ApiList(
              '/admin/ledger',
              (c, e, _) => row('${e['type']} #${e['ref']}: \$${e['gross']}',
                  'Commission \$${e['commission']}, payout \$${e['payout']}'))
        ),
      ],
    _ => [
        (
          'Queue',
          Icons.medical_services,
          const Center(child: Text('Consultations are not available yet.'))
        )
      ],
  };
}
