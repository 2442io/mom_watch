import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, HapticFeedback;
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../services/api.dart';
import '../services/i18n.dart';
import '../services/visible_timer.dart';
import '../services/models.dart';
import '../services/outbox.dart';
import 'offline_banner.dart';
import 'emoji_sheet.dart';
import 'motion.dart';
import 'palette.dart';
import 'ui.dart';
import 'help_screen.dart';

/// Reiter „Chat“: ein Chat je Netzwerk (alle lesen mit) und je Person.
class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  List<ChatInfo>? _chats;
  String? _error;
  VisibleTimer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = VisibleTimer(const Duration(seconds: 20), _load);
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
      appBar: AppBar(title: Text(tr('Chat')), actions: const [HelpButton()]),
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
  VisibleTimer? _poll;
  bool _sending = false;
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = VisibleTimer(const Duration(seconds: 4), _load);
    Outbox.items.addListener(_outboxChanged);
  }

  void _outboxChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Outbox.items.removeListener(_outboxChanged);
    _poll?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Reaktionen vom Server übernehmen (auch für ältere Nachrichten). true = etwas hat sich geändert.
  bool _applyReactions(Map<String, List<Reaction>> map) {
    var changed = false;
    for (final m in _msgs) {
      final rs = map[m.id] ?? const <Reaction>[];
      if (_sig(rs) != _sig(m.reactions)) {
        m.reactions = rs;
        changed = true;
      }
    }
    return changed;
  }

  static String _sig(List<Reaction> rs) => rs.map((r) => '${r.emoji}${r.count}${r.mine ? '*' : ''}').join();

  void _merge(List<ChatMessage> list) {
    final known = _msgs.map((m) => m.id).toSet();
    final fresh = list.where((m) => !known.contains(m.id)).toList();
    if (fresh.isEmpty && _loaded) {
      if (_applyReactions(Api.instance.chatReactions)) setState(() {});
      return;
    }
    setState(() {
      _msgs.addAll(fresh);
      _applyReactions(Api.instance.chatReactions);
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

  Future<void> _send({String? fileName, List<int>? bytes}) async {
    final t = _text.text.trim();
    if ((t.isEmpty && bytes == null) || _sending) return;
    if (bytes != null && bytes.length > 10 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Die Datei ist zu groß (höchstens 10 MB).'))));
      return;
    }
    setState(() => _sending = true);
    try {
      final list = await Api.instance.chat(widget.chat.key, send: t, fileName: fileName, fileBytes: bytes);
      _text.clear();
      if (mounted) _merge(list);
    } on QueuedOffline {
      _text.clear(); // steht jetzt als „wartet auf Netz“ unten im Chat
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Foto aufnehmen, aus der Galerie oder eine Datei anhängen. Ein Text im Feld geht als Beschreibung mit.
  Future<void> _attach() async {
    final what = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_rounded), title: Text(tr('Foto aufnehmen')), onTap: () => Navigator.pop(s, 'camera')),
          ListTile(leading: const Icon(Icons.photo_library_rounded), title: Text(tr('Foto aus der Galerie')), onTap: () => Navigator.pop(s, 'gallery')),
          ListTile(leading: const Icon(Icons.attach_file_rounded), title: Text(tr('Datei')), subtitle: Text(tr('z. B. PDF, höchstens 10 MB')), onTap: () => Navigator.pop(s, 'file')),
        ]),
      ),
    );
    if (what == null) return;
    try {
      if (what == 'file') {
        final f = await FilePicker.pickFile();
        if (f == null) return;
        await _send(fileName: f.name, bytes: await f.readAsBytes());
      } else {
        // verkleinert: spart Datenvolumen, für den Familien-Chat reicht das
        final img = await ImagePicker().pickImage(
            source: what == 'camera' ? ImageSource.camera : ImageSource.gallery, maxWidth: 1920, maxHeight: 1920, imageQuality: 82);
        if (img == null) return;
        await _send(fileName: img.name, bytes: await img.readAsBytes());
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// Reaktion umschalten: sofort anzeigen, dann an den Server.
  Future<void> _react(ChatMessage m, String emoji) async {
    HapticFeedback.selectionClick();
    final before = m.reactions;
    setState(() => m.reactions = Reaction.toggle(m.reactions, emoji, Api.instance.last?.myName ?? ''));
    try {
      final map = await Api.instance.react(widget.chat.key, m.id, emoji);
      if (mounted && _applyReactions(map)) setState(() {});
    } catch (e) {
      if (!mounted) return;
      setState(() => m.reactions = before);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// Lange drücken auf eine Nachricht: Smiley-Leiste (wie gewohnt) und „Kopieren“.
  Future<void> _reactMenu(ChatMessage m) async {
    if (m.locked) return;
    HapticFeedback.mediumImpact();
    final mine = m.reactions.where((r) => r.mine).map((r) => r.emoji).firstOrNull;
    final pick = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _ReactionBar(choices: Api.instance.reactionChoices, selected: mine, onPick: (e) => Navigator.pop(s, e), onMore: () => Navigator.pop(s, '…')),
            if (m.text.isNotEmpty && !m.locked) ...[
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: Text(tr('Text kopieren')),
                onTap: () => Navigator.pop(s, 'copy'),
              ),
            ],
          ]),
        ),
      ),
    );
    if (!mounted || pick == null) return;
    if (pick == 'copy') {
      await Clipboard.setData(ClipboardData(text: m.text));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Kopiert.'))));
      return;
    }
    if (pick == '…') {
      await showEmojiSheet(context, (e) {
        Navigator.of(context).pop();
        _react(m, e);
      });
      return;
    }
    _react(m, pick);
  }

  void _insertEmoji(String e) {
    final v = _text.value;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    final text = v.text.replaceRange(sel.start, sel.end, e);
    _text.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: sel.start + e.length));
  }

  Future<void> _openFile(ChatFile f) async {
    if (f.image) {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ImageView(chat: widget.chat.key, file: f)));
      return;
    }
    final m = ScaffoldMessenger.of(context);
    m.showSnackBar(SnackBar(content: Text(tr('Wird geladen …')), duration: const Duration(seconds: 1)));
    try {
      final bytes = await Api.instance.chatFile(widget.chat.key, f);
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(Uint8List.fromList(bytes), name: f.name, mimeType: f.mime)], fileNameOverrides: [f.name]));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// Foto ohne Text: abgerundetes Bild, Uhrzeit als kleines dunkles Schild unten rechts.
  Widget _imageOnly(ChatMessage m, ColorScheme cs, String time) {
    final f = m.file!;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .66),
      child: Column(crossAxisAlignment: m.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        if (!m.mine && widget.chat.isNetwork)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 3),
            child: Text(m.from, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: cs.primary)),
          ),
        GestureDetector(
          onTap: () => _openFile(f),
          child: Hero(
            tag: 'chatimg-${f.id}',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320, minWidth: 120, minHeight: 80),
                  child: _ChatImage(chat: widget.chat.key, file: f, fit: BoxFit.cover, error: cs.onSurfaceVariant),
                ),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: .5), borderRadius: BorderRadius.circular(10)),
                    child: Text(time, style: const TextStyle(fontSize: 11, color: Colors.white)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _fileView(ChatMessage m, ColorScheme cs) {
    final f = m.file!;
    if (f.image) {
      return GestureDetector(
        onTap: () => _openFile(f),
        child: Hero(
          tag: 'chatimg-${f.id}',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280, minWidth: 120, minHeight: 80),
              child: _ChatImage(chat: widget.chat.key, file: f, fit: BoxFit.cover, error: cs.onSurfaceVariant),
            ),
          ),
        ),
      );
    }
    final fg = m.mine ? cs.onPrimary : cs.onSurface;
    return InkWell(
      onTap: () => _openFile(f),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: fg.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(f.mime == 'application/pdf' ? Icons.picture_as_pdf_rounded : Icons.insert_drive_file_rounded, color: fg),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
              Text(f.sizeLabel, style: TextStyle(color: fg.withValues(alpha: .75), fontSize: 12.5)),
            ]),
          ),
          const SizedBox(width: 6),
          Icon(Icons.download_rounded, color: fg.withValues(alpha: .8), size: 20),
        ]),
      ),
    );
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
      // Foto ohne Text: ohne Blase, nur das Bild mit Uhrzeit darauf (sonst war alles grün)
      final imageOnly = m.file != null && m.file!.image && !m.locked && m.text.isEmpty;
      items.add(FadeSlideIn(child: Align(
        alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(crossAxisAlignment: m.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        GestureDetector(
        onLongPress: () => _reactMenu(m),
        onDoubleTap: m.locked ? null : () => _react(m, '❤️'),
        child: imageOnly ? _imageOnly(m, cs, time.format(d)) : Container(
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
          // nur so breit wie der Inhalt (früher zog die Uhrzeit die Blase über die ganze Breite)
          child: IntrinsicWidth(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!m.mine && widget.chat.isNetwork)
              Text(m.from, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: cs.primary)),
            if (m.file != null && !m.locked) Padding(padding: const EdgeInsets.only(top: 2, bottom: 4), child: _fileView(m, cs)),
            if (m.text.isNotEmpty)
              Text(m.text,
                  style: TextStyle(fontSize: m.bigEmoji ? 38 : 16, height: m.bigEmoji ? 1.2 : null, color: m.mine ? cs.onPrimary : cs.onSurface)),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(time.format(d),
                  style: TextStyle(fontSize: 11, color: (m.mine ? cs.onPrimary : cs.onSurfaceVariant).withValues(alpha: .8))),
            ),
          ])),
        ),
        ),
        // Reaktionen hängen direkt an der Blase (leicht überlappend)
        if (m.reactions.isNotEmpty)
          Transform.translate(
            offset: const Offset(0, -6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(spacing: 4, runSpacing: 4, children: [
                for (final r in m.reactions)
                  _ReactionPill(key: ValueKey('${m.id}${r.emoji}'), r: r, onTap: () => _react(m, r.emoji)),
              ]),
            ),
          ),
        ]),
      )));
    }
    // Ohne Netz geschrieben: grau mit Uhr, bis der Postausgang sie gesendet hat
    for (final o in Outbox.items.value.where((o) => o.kind == 'chat' && o.args['chat'] == widget.chat.key)) {
      items.add(Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            border: Border.all(color: const Color(0xFFB26A00).withValues(alpha: .5)),
            borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16), bottomLeft: Radius.circular(16), bottomRight: Radius.circular(4)),
          ),
          child: IntrinsicWidth(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${o.args['text']}', style: TextStyle(fontSize: 16, color: cs.onSurface)),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text(tr('wartet auf Netz · {t}', {'t': time.format(o.at)}), style: const TextStyle(fontSize: 11, color: Color(0xFFB26A00))),
                const SizedBox(width: 4),
                const Icon(Icons.schedule_rounded, size: 13, color: Color(0xFFB26A00)),
              ]),
            ]),
          ),
        ),
      ));
    }
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.chat.name),
          Text(
            widget.chat.isNetwork ? tr('🔒 Ende-zu-Ende verschlüsselt · alle im Netzwerk lesen mit') : tr('🔒 Ende-zu-Ende verschlüsselt'),
            style: const TextStyle(fontSize: 12),
          ),
        ]),
      ),
      body: Column(children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: OfflineBanner()),
        if (_error != null && Outbox.online.value) MaterialBanner(content: Text(_error!), actions: [TextButton(onPressed: _load, child: Text(tr('Nochmal')))]),
        Expanded(
          child: !_loaded && _error == null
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
              IconButton(
                tooltip: tr('Foto oder Datei anhängen'),
                onPressed: _sending ? null : _attach,
                icon: const Icon(Icons.add_circle_outline_rounded),
                iconSize: 28,
              ),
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
                    suffixIcon: IconButton(
                      tooltip: tr('Smileys'),
                      icon: const Icon(Icons.emoji_emotions_outlined),
                      onPressed: () => showEmojiSheet(context, _insertEmoji),
                    ),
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

/// Bild in groß, mit Zoomen; oben Teilen/Speichern.
class _ImageView extends StatelessWidget {
  final String chat;
  final ChatFile file;
  const _ImageView({required this.chat, required this.file});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              tooltip: tr('Teilen oder speichern'),
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () async {
                final bytes = await Api.instance.chatFile(chat, file);
                await SharePlus.instance.share(ShareParams(files: [XFile.fromData(Uint8List.fromList(bytes), name: file.name, mimeType: file.mime)], fileNameOverrides: [file.name]));
              },
            ),
          ],
        ),
        body: Center(
          child: InteractiveViewer(
            maxScale: 5,
            child: Hero(
              tag: 'chatimg-${file.id}',
              child: _ChatImage(chat: chat, file: file, error: Colors.white54),
            ),
          ),
        ),
      );
}

/// Bild einer Nachricht: über die App geladen (bei Ende-zu-Ende entschlüsselt), im Speicher gehalten.
class _ChatImage extends StatefulWidget {
  final String chat;
  final ChatFile file;
  final BoxFit? fit;
  final Color error;
  const _ChatImage({required this.chat, required this.file, this.fit, required this.error});

  @override
  State<_ChatImage> createState() => _ChatImageState();
}

class _ChatImageState extends State<_ChatImage> {
  late final Future<List<int>> _bytes = Api.instance.chatFile(widget.chat, widget.file);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<int>>(
        future: _bytes,
        builder: (c, s) {
          if (s.hasError) return SizedBox(width: 200, height: 80, child: Center(child: Icon(Icons.broken_image_outlined, color: widget.error)));
          if (!s.hasData) return const SizedBox(width: 200, height: 150, child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
          return Image.memory(Uint8List.fromList(s.data!), fit: widget.fit, gaplessPlayback: true,
              errorBuilder: (c, e, st) => SizedBox(width: 200, height: 80, child: Center(child: Icon(Icons.broken_image_outlined, color: widget.error))));
        },
      );
}

/// Eine Reaktion unter der Nachricht: springt beim Erscheinen auf, hüpft, wenn die Zahl sich ändert.
class _ReactionPill extends StatelessWidget {
  final Reaction r;
  final VoidCallback onTap;
  const _ReactionPill({super.key, required this.r, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final cs = Theme.of(context).colorScheme;
    final reduced = Motion.reduced(context);
    return Tooltip(
      message: r.names.join(', '),
      triggerMode: TooltipTriggerMode.longPress,
      child: TweenAnimationBuilder<double>(
        // neuer Schlüssel bei neuer Zahl → kurzes Aufhüpfen
        key: ValueKey('${r.emoji}${r.count}${r.mine}'),
        tween: Tween(begin: reduced ? 1 : .4, end: 1),
        duration: reduced ? Duration.zero : const Duration(milliseconds: 420),
        curve: Curves.elasticOut,
        builder: (_, v, child) => Transform.scale(scale: v, child: child),
        child: Material(
          color: r.mine ? cs.primaryContainer : p.card,
          shape: StadiumBorder(side: BorderSide(color: r.mine ? cs.primary : cs.outlineVariant, width: r.mine ? 1.5 : 1)),
          elevation: 1,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(r.emoji, style: const TextStyle(fontSize: 16)),
                if (r.count > 1) ...[
                  const SizedBox(width: 3),
                  Text('${r.count}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: r.mine ? cs.primary : cs.onSurfaceVariant)),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Smiley-Leiste zum Reagieren: Smileys springen nacheinander auf.
class _ReactionBar extends StatelessWidget {
  final List<String> choices;
  final String? selected;
  final void Function(String) onPick;
  final VoidCallback onMore;
  const _ReactionBar({required this.choices, required this.selected, required this.onPick, required this.onMore});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = Motion.reduced(context);
    var i = 0;
    Widget pop(Widget child) {
      final delay = i++ * 40;
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: reduced ? Duration.zero : Duration(milliseconds: 380 + delay),
        curve: Interval(delay / (380 + delay), 1, curve: Curves.easeOutBack),
        builder: (_, v, c) => Transform.scale(scale: v, child: Opacity(opacity: v.clamp(0, 1), child: c)),
        child: child,
      );
    }

    return Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      for (final e in choices)
        pop(InkResponse(
          onTap: () => onPick(e),
          radius: 28,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(shape: BoxShape.circle, color: e == selected ? cs.primaryContainer : null),
            child: Text(e, style: const TextStyle(fontSize: 32)),
          ),
        )),
      pop(IconButton.filledTonal(onPressed: onMore, tooltip: tr('Mehr Smileys'), icon: const Icon(Icons.add_reaction_outlined))),
    ]);
  }
}
