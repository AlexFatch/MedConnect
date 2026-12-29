import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core.dart';
import 'theme.dart';
import 'glass.dart';

void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Future<List<String>?> ask(
    BuildContext context, String title, List<String> labels) {
  final fields = [for (final _ in labels) TextEditingController()];
  return showDialog<List<String>>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < labels.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
                controller: fields[i],
                decoration: InputDecoration(labelText: labels[i])),
          ),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        FilledButton(
            onPressed: () =>
                Navigator.pop(c, [for (final f in fields) f.text.trim()]),
            child: const Text('Save')),
      ],
    ),
  );
}

/// Lime: done. Orange: in progress or needs action. Grey: closed.
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, this.color, {super.key});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withOpacity(0.16),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: color),
        ),
        child: Text(label,
            style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: BrandColors.black)),
      );
}

const _done = {'completed', 'delivered', 'verified'};
const _closed = {'rejected', 'expired', 'revoked'};

/// Chips come from the API fields, so every list gets them.
List<Widget> _chips(Map<String, dynamic> m) {
  final status = m['expired'] == true
      ? 'expired'
      : m['revoked'] == true
          ? 'revoked'
          : m['status'] as String?;
  final label = status?.replaceAll('_', ' ');
  return [
    if (label != null)
      StatusChip(
          '${label[0].toUpperCase()}${label.substring(1)}',
          _done.contains(status)
              ? BrandColors.lime
              : _closed.contains(status)
                  ? BrandColors.textMuted
                  : BrandColors.orange),
    // An open appointment slot has nothing to pay yet
    if (m['paid'] is bool && status != 'open')
      m['paid'] == true
          ? const StatusChip('Paid', BrandColors.lime)
          : const StatusChip('Unpaid', BrandColors.orange),
  ];
}

typedef Act = Future<void> Function(Future<dynamic> Function() call);

class ApiList extends ConsumerStatefulWidget {
  ApiList(this.path, this.item, {this.header, this.empty}) : super(key: ValueKey(path));
  final Widget? empty;
  final String path;
  final Widget Function(BuildContext, Map<String, dynamic>, Act) item;
  final Widget Function(BuildContext, Act)? header;
  @override
  ConsumerState<ApiList> createState() => _ApiListState();
}

class _ApiListState extends ConsumerState<ApiList> {
  late Future<List<dynamic>> data = load();
  bool busy = false;

  Future<List<dynamic>> load() async =>
      (await ref.read(apiProvider).get(widget.path)).data as List;

  Future<void> reload() async {
    final next = load();
    setState(() {
      data = next;
    });
    try {
      await next;
    } catch (_) {} // the FutureBuilder shows the error
  }

  Future<void> act(Future<dynamic> Function() call) async {
    if (busy) return; // stops double taps, important for payments
    setState(() => busy = true);
    try {
      await call();
      if (mounted) await reload();
    } catch (e) {
      if (mounted) toast(context, message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget notice(IconData icon, String text) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [
          Icon(icon, size: 48, color: BrandColors.textMuted),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: reload, child: const Text('Refresh')),
        ]),
      );

  Widget card(BuildContext c, Map<String, dynamic> m) {
    final chips = _chips(m);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (chips.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Wrap(spacing: 6, runSpacing: 6, children: chips),
          ),
        widget.item(c, m, act),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: reload,
        child: FutureBuilder<List<dynamic>>(
          future: data,
          builder: (c, s) {
            final loading = s.connectionState != ConnectionState.done;
            return ListView(
                padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.paddingOf(c).bottom),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (widget.header != null)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: widget.header!(c, act)),
                  if (loading || busy)
                    const LinearProgressIndicator(color: BrandColors.orange),
                  if (!loading)
                    if (s.hasError)
                      notice(Icons.cloud_off, message(s.error!))
                    else if (s.data!.isEmpty) ...[
                      notice(Icons.inbox_outlined, 'Nothing here yet.'),
                      if (widget.empty != null) Center(child: widget.empty!),
                    ]
                    else
                      for (final (i, m) in s.data!.indexed)
                        Entrance(
                            i,
                            child: card(c, m as Map<String, dynamic>)),
                ]);
          },
        ),
      );
}

Widget row(String title, String sub, [List<Widget> actions = const []]) =>
    Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(sub,
              style:
                  const TextStyle(color: BrandColors.textMuted, height: 1.4)),
        ],
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ]),
    );
