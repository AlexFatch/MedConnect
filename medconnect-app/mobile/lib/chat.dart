import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core.dart';
import 'patient.dart' show avatar;
import 'prefs.dart';
import 'theme.dart';
import 'widgets.dart';

bool get _visible =>
    WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused;

String clock(String iso) {
  final t = DateTime.parse(iso).toLocal(), n = DateTime.now();
  return t.day == n.day && t.month == n.month && t.year == n.year
      ? '${t.hour}:${t.minute.toString().padLeft(2, '0')}'
      : '${t.day}/${t.month}';
}

Widget ticks(Map m) => Icon(m['read'] ? Icons.done_all : Icons.done,
    size: 16, color: m['read'] ? BrandColors.orange : BrandColors.textMuted);

/// Runs [run] now and then repeatedly while the app is on screen.
mixin Polling<T extends StatefulWidget> on State<T> {
  Timer? _timer;
  void poll(int seconds, Future<void> Function() run) {
    run();
    _timer = Timer.periodic(Duration(seconds: Prefs.saver.value ? seconds * 3 : seconds), (_) {
      if (_visible) run();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Tells the server this user is online. Wrap the signed-in shell in it.
class Heartbeat extends ConsumerStatefulWidget {
  const Heartbeat({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<Heartbeat> createState() => _HeartbeatState();
}

class _HeartbeatState extends ConsumerState<Heartbeat> with Polling {
  @override
  void initState() {
    super.initState();
    poll(30, () async {
      try {
        await ref.read(apiProvider).post('/im/ping');
        final r = await ref.read(apiProvider).get('/im/contacts');
        Prefs.unread.value = (r.data as List)
            .fold<int>(0, (n, c) => n + (c['unread'] as int));
      } catch (_) {} // presence is optional
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Widget face(String name, bool online) => Stack(children: [
      avatar(name),
      if (online)
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
                color: BrandColors.lime,
                shape: BoxShape.circle,
                border: Border.all(color: BrandColors.panel, width: 2)),
          ),
        ),
    ]);

class ChatsScreen extends ConsumerStatefulWidget {
  const ChatsScreen({super.key});
  @override
  ConsumerState<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends ConsumerState<ChatsScreen> with Polling {
  List<dynamic>? chats;
  String? error;
  String filter = 'all';

  @override
  void initState() {
    super.initState();
    poll(5, load);
  }

  Future<void> load() async {
    try {
      final r = await ref.read(apiProvider).get('/im/contacts');
      if (mounted) {
        setState(() {
          chats = r.data as List;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    }
  }

  Widget tile(Map<String, dynamic> c) {
    final last = c['last'];
    return ListTile(
      leading: face(c['name'], c['online']),
      title: Text(c['name'],
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Row(children: [
        if (last != null && last['mine']) ...[
          ticks(last),
          const SizedBox(width: 4)
        ],
        Expanded(
            child: Text(last == null ? c['role'] : last['text'],
                maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]),
      trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (last != null)
              Text(clock(last['at']), style: const TextStyle(fontSize: 11)),
            if (c['unread'] > 0)
              Badge(
                  backgroundColor: BrandColors.orange,
                  label: Text('${c['unread']}')),
          ]),
      onTap: () async {
        await Navigator.push(context,
            MaterialPageRoute(builder: (_) => ChatScreen(c['id'], c['name'])));
        if (mounted) load();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = chats;
    if (all == null) {
      return Center(
          child: error == null
              ? const CircularProgressIndicator()
              : Text(error!));
    }
    final roles = {for (final c in all) c['role'] as String};
    final shown = all.where((c) => filter == 'all' || c['role'] == filter);
    return ListView(
        padding:
            EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 8, children: [
              for (final r in ['all', ...roles])
                ChoiceChip(
                    label: Text('${r[0].toUpperCase()}${r.substring(1)}'),
                    selected: filter == r,
                    onSelected: (_) => setState(() => filter = r)),
            ]),
          ),
          if (error != null) Center(child: Text(error!)),
          if (all.isEmpty)
            const Padding(
                padding: EdgeInsets.all(32),
                child: Text('Chats appear after a booking or order.',
                    textAlign: TextAlign.center)),
          for (final c in shown) tile(c as Map<String, dynamic>),
        ]);
  }
}

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen(this.other, this.name, {super.key});
  final int other;
  final String name;
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> with Polling {
  final input = TextEditingController();
  List<dynamic> messages = [];
  bool online = false, sending = false;
  String? error;

  @override
  void initState() {
    super.initState();
    poll(3, load);
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> load() async {
    // only the screen in front marks messages as read
    if (ModalRoute.of(context)?.isCurrent == false) return;
    try {
      final r = await ref.read(apiProvider).get('/im/${widget.other}');
      if (mounted) {
        setState(() {
          messages = r.data['messages'] as List;
          online = r.data['online'];
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    }
  }

  Future<void> send() async {
    final t = input.text.trim();
    if (t.isEmpty || sending) return;
    sending = true;
    try {
      await ref
          .read(apiProvider)
          .post('/im/${widget.other}', data: {'text': t});
      if (mounted) {
        input.clear();
        await load();
      }
    } catch (e) {
      if (mounted) toast(context, message(e));
    }
    sending = false;
  }

  Widget bubble(Map m) => Align(
        alignment: m['mine'] ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.78),
          child: Card(
            color: m['mine']
                ? Color.alphaBlend(
                    BrandColors.lime.withOpacity(0.25), BrandColors.panel)
                : BrandColors.panel,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(m['text']),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(clock(m['at']),
                          style: TextStyle(
                              fontSize: 10, color: BrandColors.textMuted)),
                      if (m['mine']) ...[const SizedBox(width: 4), ticks(m)],
                    ]),
                  ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Row(children: [
            face(widget.name, online),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16)),
                    Text(online ? 'online' : 'offline',
                        style: const TextStyle(fontSize: 12)),
                  ]),
            ),
          ]),
        ),
        body: SafeArea(
          child: Column(children: [
            if (error != null) Text(error!),
            Expanded(
              child: ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: messages.length,
                  itemBuilder: (_, i) => bubble(messages[i])),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                Expanded(
                    child: TextField(
                        controller: input,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                            hintText: 'Message', counterText: ''))),
                const SizedBox(width: 8),
                IconButton.filled(
                    tooltip: 'Send',
                    onPressed: send,
                    icon: const Icon(Icons.send)),
              ]),
            ),
          ]),
        ),
      );
}
