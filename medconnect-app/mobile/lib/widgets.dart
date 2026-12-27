import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core.dart';

void toast(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Future<List<String>?> ask(BuildContext context, String title, List<String> labels) {
  final fields = [for (final _ in labels) TextEditingController()];
  return showDialog<List<String>>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < labels.length; i++) TextField(controller: fields[i], decoration: InputDecoration(labelText: labels[i])),
      ]),
      actions: [FilledButton(onPressed: () => Navigator.pop(c, [for (final f in fields) f.text.trim()]), child: const Text('Save'))],
    ),
  );
}

typedef Act = Future<void> Function(Future<dynamic> Function() call);

class ApiList extends ConsumerStatefulWidget {
  ApiList(this.path, this.item, {this.header}) : super(key: ValueKey(path));
  final String path;
  final Widget Function(BuildContext, Map<String, dynamic>, Act) item;
  final Widget Function(BuildContext, Act)? header;
  @override
  ConsumerState<ApiList> createState() => _ApiListState();
}

class _ApiListState extends ConsumerState<ApiList> {
  late Future<List<dynamic>> data = load();
  Future<List<dynamic>> load() async => (await ref.read(apiProvider).get(widget.path)).data as List;

  Future<void> reload() async {
    final next = load();
    setState(() { data = next; });
    try { await next; } catch (_) {} // the FutureBuilder shows the error
  }

  Future<void> act(Future<dynamic> Function() call) async {
    try {
      await call();
      if (mounted) await reload();
    } catch (e) {
      if (mounted) toast(context, message(e));
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: reload,
        child: FutureBuilder<List<dynamic>>(
          future: data,
          builder: (c, s) => ListView(padding: const EdgeInsets.all(12), physics: const AlwaysScrollableScrollPhysics(), children: [
            if (widget.header != null) widget.header!(c, act),
            if (s.connectionState != ConnectionState.done) const LinearProgressIndicator()
            else if (s.hasError) Text(message(s.error!))
            else if (s.data!.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Nothing here yet. Pull down to refresh.'))
            else for (final m in s.data!) Card(child: widget.item(c, m as Map<String, dynamic>, act)),
          ]),
        ),
      );
}

Widget row(String title, String sub, [List<Widget> actions = const []]) => Padding(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(sub),
        if (actions.isNotEmpty) Wrap(spacing: 8, children: actions),
      ]),
    );
