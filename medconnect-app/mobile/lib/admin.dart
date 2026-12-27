import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core.dart';
import 'prescriptions.dart';
import 'screens.dart';
import 'widgets.dart';

List<Tab_> allTabs(String role, WidgetRef ref, Map<int, int> cart, void Function(int) go) {
  final base = rxTabs(role, ref, cart, go);
  if (role != 'admin') return base;
  final api = ref.read(apiProvider);
  return [
    ('Money', Icons.bar_chart, const Money()),
    ('Users', Icons.people, ApiList('/admin/users', (c, u, act) {
          Widget action(String label, String path) => btn(label, () => act(() => api.post('/admin/users/${u['id']}/$path')));
          return row(u['email'], '${u['role']}${u['verified'] ? '' : ', awaiting approval'}${u['active'] ? '' : ', suspended'}', [
            if (!u['verified']) action('Approve', 'approve'),
            if (u['role'] != 'admin') u['active'] ? action('Suspend', 'suspend') : action('Reactivate', 'reactivate'),
          ]);
        })),
    base[1], // tokens
    base[2], // ledger
    ('Activity', Icons.history, ApiList('/admin/audit', (c, a, _) => row(a['action'], 'By user ${a['actor'] ?? 'system'}, target ${a['target'] ?? 'none'}\n${a['at']} (UTC)'))),
  ];
}

class Money extends ConsumerStatefulWidget {
  const Money({super.key});
  @override
  ConsumerState<Money> createState() => _MoneyState();
}

class _MoneyState extends ConsumerState<Money> {
  DateTimeRange? range;

  String get query {
    if (range == null) return '';
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    return '?start=${day(range!.start)}&end=${day(range!.end)}';
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiProvider);
    return ApiList('/admin/summary$query', (c, s, act) => row(
            '${s['type']}: \$${s['commission']} commission',
            '${s['count']} transactions, \$${s['gross']} gross, \$${s['payout']} to providers\nCurrent rate: ${s['rate'] ?? 'not set'}%', [
          btn('Change rate', () async {
            final v = await ask(c, 'New ${s['type']} rate', ['Percentage (0 to 100)']);
            if (v != null) await act(() => api.post('/admin/commissions', data: {'transaction_type': s['type'], 'percentage': v[0]}));
          }),
        ]), header: (c, act) => Wrap(spacing: 8, children: [
          btn(range == null ? 'All dates' : query.substring(1).replaceAll('&', ', '), () async {
            final picked = await showDateRangePicker(context: c, firstDate: DateTime(2025), lastDate: DateTime.now(), initialDateRange: range);
            if (picked != null && mounted) setState(() => range = picked);
          }),
          if (range != null) btn('Clear', () => setState(() => range = null)),
          btn('Copy CSV', () async {
            try {
              final r = await api.get<String>('/admin/export.csv$query');
              await Clipboard.setData(ClipboardData(text: r.data ?? ''));
              if (c.mounted) toast(c, 'CSV copied. Paste it into a spreadsheet.');
            } catch (e) {
              if (c.mounted) toast(c, message(e));
            }
          }),
        ]));
  }
}
