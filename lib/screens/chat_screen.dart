import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/i18n.dart';
import '../services/models.dart';
import 'motion.dart';
import 'palette.dart';
import 'ui.dart';

/// Reiter „Chat“: ein Chat je Netzwerk (alle lesen mit) und je Person.
class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  List<ChatInfo>? _chats;
  String? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final c = await Api.instance.chats();
      if (mounted) setState(() {
        _chats = c;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _open(ChatInfo c) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(chat: c)));
    _load();
  }

  String _when(int? at) {
    if (at == null) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(at * 1000);
    final now = DateTime.now();
    final same = d.year == now.year && d.month == now.month && d.day == now.day;
    return DateFormat(same ? 'HH:mm' : 'd.M.', I18n.locale).format(d);
  }

  @override
  Widget build(BuildContext context) {
    final chats = _chats;
    final nets = chats?.where((c) => c.isNetwork).toList() ?? [];
    final people = chats?.where((c) => !c.isNetwork).toList() ?? [];
    Widget tile(ChatInfo c) => ListTile(
          leading: Avatar(c.name, size: 48, icon: c.isNetwork ? Icons.groups_rounded : null),
          title: Text(c.name, style: TextStyle(fontWeight: c.unread > 0 ? FontWeight.w700 : FontWeight.w500)),
          subtitle: Text(
            c.last == null
                ? (c.isNetwork ? tr('Nachricht an alle im Netzwerk') : tr('Noch keine Nachrichten'))
                : '${c.lastFrom == '' ? tr('Du') : c.lastFrom}: ${c.last}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_when(c.at), style: const TextStyle(fontSize: 12)),
            if (c.unread > 0)
              Badge(label: Text('${c.unread}'), backgroundColor: Theme.of(context).colorScheme.primary),
          ]),
          onTap: () => _open(c),
        );
    return Scaffold(
      appBar: AppBar(title: Text(tr('Chat'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            if (_error != null) Card(child: ListTile(leading: const Icon(Icons.error_outline_rounded), title: Text(_error!))),
            if (chats == null && _error == null) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
            if (chats != null && chats.isEmpty)
              EmptyState(emoji: '💬', title: tr('Noch keine Chats'), text: tr('Sobald du in einem Netzwerk bist, kannst du hier schreiben.')),
            if (nets.isNotEmpty) ...[
              SectionTitle(tr('Netzwerke')),
              SoftCard(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(children: nets.map(tile).toList())),
            ],
            if (people.isNotEmpty) ...[
              SectionTitle(tr('Personen')),
              SoftCard(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(children: people.map(tile).toList())),
            ],
          ],
        ),
      ),
    );
  }
}

/// Ein Chat: Nachrichten, unten Eingabe. Neue Nachrichten alle 4 Sekunden.
class ChatScreen extends StatefulWidget {
  final ChatInfo chat;
  const ChatScreen({super.key, required this.chat});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _msgs = <ChatMessage>[];
  final _text = TextEditingController();
  final _scroll = ScrollController();
  Timer? _poll;
  bool _sending = false;
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _merge(List<ChatMessage> list) {
    final known = _msgs.map((m) => m.id).toSet();
    final fresh = list.where((m) => !known.contains(m.id)).toList();
    if (fresh.isEmpty && _loaded) return;
    setState(() {
      _msgs.addAll(fresh);
      _loaded = true;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _load() async {
    try {
      final after = _msgs.isEmpty ? 0 : _msgs.last.at;
      final list = await Api.instance.chat(widget.chat.key, after: after);
      if (mounted) _merge(list);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final list = await Api.instance.chat(widget.chat.key, send: t);
      _text.clear();
      if (mounted) _merge(list);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final time = DateFormat('HH:mm', I18n.locale);
    final day = DateFormat('EEEE, d. MMMM', I18n.locale);
    String? lastDay;
    final items = <Widget>[];
    for (final m in _msgs) {
      final d = DateTime.fromMillisecondsSinceEpoch(m.at * 1000);
      final dk = '${d.year}-${d.month}-${d.day}';
      if (dk != lastDay) {
        lastDay = dk;
        items.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(child: Text(day.format(d), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))),
        ));
      }
      items.add(FadeSlideIn(child: Align(
        alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          decoration: BoxDecoration(
            gradient: m.mine ? Pal.of(context).brandGradient : null,
            color: m.mine ? null : Pal.of(context).card,
            boxShadow: m.mine ? null : Pal.of(context).shadow(context, lift: .4),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(m.mine ? 16 : 4),
              bottomRight: Radius.circular(m.mine ? 4 : 16),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!m.mine && widget.chat.isNetwork)
              Text(m.from, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: cs.primary)),
            SelectableText(m.text, style: TextStyle(fontSize: 16, color: m.mine ? cs.onPrimary : cs.onSurface)),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(time.format(d),
                  style: TextStyle(fontSize: 11, color: (m.mine ? cs.onPrimary : cs.onSurfaceVariant).withValues(alpha: .8))),
            ),
          ]),
        ),
      )));
    }
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.chat.name),
          if (widget.chat.isNetwork) Text(tr('Alle im Netzwerk lesen mit.'), style: const TextStyle(fontSize: 12)),
        ]),
      ),
      body: Column(children: [
        if (_error != null) MaterialBanner(content: Text(_error!), actions: [TextButton(onPressed: _load, child: Text(tr('Nochmal')))]),
        Expanded(
          child: !_loaded
              ? const Center(child: CircularProgressIndicator())
              : _msgs.isEmpty
                  ? Center(child: Text(tr('Noch keine Nachrichten. Schreib die erste.')))
                  : ListView(controller: _scroll, padding: const EdgeInsets.all(12), children: items),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  onSubmitted: (_) => _send(),
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: tr('Nachricht'),
                    counterText: '',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Pressable(
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: Pal.of(context).brandGradient),
                  child: IconButton(
                    tooltip: tr('Senden'),
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.send_rounded, color: Colors.white),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
