import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/models.dart';
import 'emergency_screen.dart';

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Fragt einen Text ab (Name eines Netzwerks, Einladungs-Link …).
Future<String?> _ask(BuildContext context,
    {required String title, String label = 'Name', String initial = '', String? hint, String ok = 'OK'}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(labelText: label, hintText: hint),
        onSubmitted: (v) => Navigator.pop(d, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Abbrechen')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: Text(ok)),
      ],
    ),
  );
}

Future<bool> _confirm(BuildContext context, String text, String ok) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(ok)),
        ],
      ),
    ) ==
    true;

/// Einladung annehmen: Link einfügen (wird aus der Zwischenablage vorgeschlagen).
Future<bool> acceptInviteDialog(BuildContext context) async {
  final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
  if (!context.mounted) return false;
  final link = await _ask(context,
      title: 'Einladung annehmen',
      label: 'Einladungs-Link',
      hint: '…/einladung/…',
      initial: clip.contains('/einladung/') ? clip.trim() : '',
      ok: 'Beitreten');
  if (link == null || link.isEmpty || !context.mounted) return false;
  try {
    final r = await Api.instance.acceptInvite(link);
    if (context.mounted) _snack(context, r['msg'] as String? ?? 'Beigetreten.');
    return true;
  } catch (e) {
    if (context.mounted) _snack(context, '$e');
    return false;
  }
}

/// Liste der eigenen Netzwerke: anlegen, Einladung annehmen, öffnen.
class NetworksScreen extends StatefulWidget {
  const NetworksScreen({super.key});

  @override
  State<NetworksScreen> createState() => _NetworksScreenState();
}

class _NetworksScreenState extends State<NetworksScreen> {
  List<NetworkDetail>? _nets;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final n = await Api.instance.networks();
      if (mounted) setState(() {
        _nets = n;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _create() async {
    final name = await _ask(context,
        title: 'Neues Netzwerk', hint: 'z. B. Familie, Wanderfreunde', ok: 'Anlegen');
    if (name == null || name.isEmpty) return;
    try {
      final n = await Api.instance.createNetwork(name);
      if (!mounted) return;
      setState(() => _nets = n);
      final created = n.where((x) => x.name == name && x.isFounder).lastOrNull;
      if (created != null) _open(created);
    } catch (e) {
      if (mounted) _snack(context, '$e');
    }
  }

  Future<void> _open(NetworkDetail n) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => NetworkScreen(network: n)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final nets = _nets;
    return Scaffold(
      appBar: AppBar(title: const Text('Netzwerke')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.group_add_rounded),
        label: const Text('Neues Netzwerk'),
        onPressed: _create,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text('Wer deine Unterwegs-Meldungen bekommt. Du kannst in mehreren '
                  'Netzwerken sein, z. B. Familie und Wanderfreunde.'),
            ),
            if (_error != null) Card(child: ListTile(leading: const Icon(Icons.error_outline_rounded), title: Text(_error!))),
            if (nets == null && _error == null) const Center(child: CircularProgressIndicator()),
            if (nets != null && nets.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Du bist noch in keinem Netzwerk. Leg eins an oder nimm eine Einladung an.'),
                ),
              ),
            for (final n in nets ?? <NetworkDetail>[])
              Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.groups_rounded)),
                  title: Text(n.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${n.members.length} ${n.members.length == 1 ? 'Person' : 'Personen'}'
                      ' · du bist ${roleLabels[n.role] ?? n.role}'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _open(n),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.mark_email_read_rounded),
              label: const Text('Einladung annehmen'),
              onPressed: () async {
                if (await acceptInviteDialog(context)) _load();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Ein Netzwerk: Mitglieder, einladen, Moderatoren, Mama dazunehmen.
class NetworkScreen extends StatefulWidget {
  final NetworkDetail network;
  const NetworkScreen({super.key, required this.network});

  @override
  State<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends State<NetworkScreen> {
  late NetworkDetail n = widget.network;
  bool _busy = false;

  /// Führt eine Aktion aus und übernimmt den neuen Stand. Gibt die Antwort zurück.
  Future<Map<String, dynamic>?> _act(String action, [Map<String, dynamic> body = const {}]) async {
    setState(() => _busy = true);
    try {
      final r = await Api.instance.networkAction(n.id, action, body);
      final list = ((r['networks'] as List?) ?? [])
          .map((e) => NetworkDetail.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return r;
      if (r['gone'] == true) {
        _snack(context, r['msg'] as String? ?? 'Erledigt.');
        Navigator.pop(context);
        return r;
      }
      final updated = list.where((x) => x.id == n.id).firstOrNull;
      setState(() => n = updated ?? n);
      if (r['msg'] != null && r['link'] == null && r['code'] == null) _snack(context, r['msg'] as String);
      return r;
    } catch (e) {
      if (mounted) _snack(context, '$e');
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite() async {
    final r = await _act('invite');
    final link = r?['link'] as String?;
    if (link == null || !mounted) return;
    await SharePlus.instance.share(ShareParams(
      subject: 'Einladung: ${n.name}',
      text: 'Komm in unser Netzwerk „${n.name}“ bei Mom Watch. Dann siehst du, wenn jemand '
          'unterwegs ist, und bekommst einen Alarm, wenn sich jemand nicht zurückmeldet:\n$link',
    ));
  }

  Future<void> _showCode(String code, String name) async {
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Code für $name'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: SelectableText(code,
                style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold, letterSpacing: 8)),
          ),
          const SizedBox(height: 12),
          Text('1. Auf dem Handy von $name die Mom-Watch-App installieren (${Api.instance.server}/app).\n'
              '2. App öffnen, diesen Code eingeben, „Koppeln“ tippen.\n'
              '3. Alle Fragen mit „Erlauben“ beantworten.'),
          const SizedBox(height: 8),
          const Text('Gültig 30 Minuten und nur einmal.', style: TextStyle(fontSize: 13)),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(d), child: const Text('Fertig'))],
      ),
    );
  }

  Future<void> _addMama() async {
    final name = TextEditingController(text: 'Mama');
    final phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Jemanden ohne eigenes Konto dazunehmen'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Für Mama, Oma, Opa …: Sie bekommen die einfache App mit großen Knöpfen.'),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
          TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Telefonnummer', hintText: '+43 …')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Anlegen und Code zeigen')),
        ],
      ),
    );
    if (ok != true) return;
    final r = await _act('add_mama', {'name': name.text.trim(), 'phone': phone.text.trim()});
    final code = r?['code'] as String?;
    if (code != null && mounted) await _showCode(code, name.text.trim());
  }

  Future<void> _memberMenu(NetMember m) async {
    final canRemove = !m.me && m.role != 'founder' && (n.isFounder || (n.canManage && m.role == 'member'));
    await showModalBottomSheet<void>(
      context: context,
      builder: (d) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(roleLabels[m.role] ?? m.role)),
          if (m.phone.isNotEmpty && !m.me)
            ListTile(
                leading: const Icon(Icons.call_rounded),
                title: Text('${m.name} anrufen'),
                onTap: () {
                  Navigator.pop(d);
                  callNumber(m.phone);
                }),
          if (m.isMama && n.canManage)
            ListTile(
                leading: const Icon(Icons.pin_rounded),
                title: Text(m.paired ? 'Code für weiteres Handy' : 'Code fürs Handy'),
                onTap: () async {
                  Navigator.pop(d);
                  final r = await _act('pair', {'id': m.id});
                  final code = r?['code'] as String?;
                  if (code != null && mounted) await _showCode(code, m.name);
                }),
          if (m.isMama && n.canManage)
            ListTile(
                leading: const Icon(Icons.edit_rounded),
                title: const Text('Name / Nummer ändern'),
                onTap: () async {
                  Navigator.pop(d);
                  final name = await _ask(context, title: 'Name', initial: m.name);
                  if (name == null || !mounted) return;
                  final phone = await _ask(context, title: 'Telefonnummer', label: 'Nummer', initial: m.phone);
                  if (phone == null) return;
                  await _act('edit', {'id': m.id, 'name': name, 'phone': phone});
                }),
          if (n.isFounder && !m.me && !m.isMama)
            ListTile(
                leading: const Icon(Icons.shield_rounded),
                title: Text(m.role == 'moderator' ? 'Moderator entziehen' : 'Zum Moderator machen'),
                subtitle: const Text('Moderatoren können einladen und Mitglieder verwalten'),
                onTap: () {
                  Navigator.pop(d);
                  _act('role', {'id': m.id, 'role': m.role == 'moderator' ? 'member' : 'moderator'});
                }),
          if (canRemove)
            ListTile(
                leading: const Icon(Icons.person_remove_rounded, color: Colors.red),
                title: const Text('Aus dem Netzwerk entfernen', style: TextStyle(color: Colors.red)),
                onTap: () async {
                  Navigator.pop(d);
                  if (await _confirm(context, '${m.name} aus „${n.name}“ entfernen?', 'Entfernen')) {
                    _act('remove', {'id': m.id});
                  }
                }),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(n.name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'rename':
                  final name = await _ask(context, title: 'Netzwerk umbenennen', initial: n.name, ok: 'Speichern');
                  if (name != null && name.isNotEmpty) _act('rename', {'name': name});
                case 'revoke':
                  _act('revoke');
                case 'delete':
                  if (await _confirm(context, 'Netzwerk „${n.name}“ für alle löschen?', 'Löschen')) _act('delete');
                case 'leave':
                  if (await _confirm(context, 'Netzwerk „${n.name}“ verlassen?', 'Verlassen')) _act('leave');
              }
            },
            itemBuilder: (_) => [
              if (n.isFounder) const PopupMenuItem(value: 'rename', child: Text('Umbenennen')),
              if (n.canManage && n.openInvites > 0)
                const PopupMenuItem(value: 'revoke', child: Text('Einladungs-Links ungültig machen')),
              if (n.isFounder) const PopupMenuItem(value: 'delete', child: Text('Netzwerk löschen')),
              if (!n.isFounder) const PopupMenuItem(value: 'leave', child: Text('Netzwerk verlassen')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_busy) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
            child: Text('${n.members.length} ${n.members.length == 1 ? 'Person' : 'Personen'}'
                ' · du bist ${roleLabels[n.role] ?? n.role}'),
          ),
          if (n.canManage) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              icon: const Icon(Icons.share_rounded),
              label: const Text('Jemanden einladen', style: TextStyle(fontSize: 18)),
              onPressed: _busy ? null : _invite,
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 6, 4, 12),
              child: Text('Du schickst einen Link (z. B. per WhatsApp). Er gilt 7 Tage. '
                  'Wer ihn öffnet, meldet sich an und ist dabei.',
                  style: TextStyle(fontSize: 13)),
            ),
          ],
          Card(
            child: Column(children: [
              for (final m in n.members)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: m.isMama ? Colors.orange.shade100 : null,
                    child: Text(m.name.isEmpty ? '?' : m.name.characters.first.toUpperCase()),
                  ),
                  title: Text(m.me ? '${m.name} (du)' : m.name),
                  subtitle: Text([
                    if (m.role != 'member') roleLabels[m.role] ?? m.role,
                    if (m.isMama) m.paired ? 'Einfache App' : 'Handy noch nicht verbunden',
                    if (m.phone.isNotEmpty) m.phone,
                  ].join(' · ')),
                  trailing: const Icon(Icons.more_vert_rounded),
                  onTap: () => _memberMenu(m),
                ),
            ]),
          ),
          if (n.canManage)
            OutlinedButton.icon(
              icon: const Icon(Icons.elderly_rounded),
              label: const Text('Mama / Oma ohne eigenes Konto dazunehmen'),
              onPressed: _busy ? null : _addMama,
            ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => launchUrl(Uri.parse('${Api.instance.server}/netzwerke/${n.id}'),
                mode: LaunchMode.externalApplication),
            child: const Text('Auch im Web öffnen'),
          ),
        ],
      ),
    );
  }
}
