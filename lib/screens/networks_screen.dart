import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/models.dart';
import 'emergency_screen.dart';
import '../services/i18n.dart';
import 'daily_settings_screen.dart';
import 'help_screen.dart';
import 'qr.dart';

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Fragt einen Text ab (Name eines Netzwerks, Einladungs-Link …).
Future<String?> _ask(BuildContext context,
    {required String title, String? label, String initial = '', String? hint, String? ok, Widget? extra}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ?extra,
        TextField(
          controller: c,
          autofocus: extra == null,
          decoration: InputDecoration(labelText: label ?? tr('Name'), hintText: hint),
          onSubmitted: (v) => Navigator.pop(d, v.trim()),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Abbrechen'))),
        FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: Text(ok ?? tr('OK'))),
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
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(ok)),
        ],
      ),
    ) ==
    true;

/// Einladung annehmen: Link einfügen (wird aus der Zwischenablage vorgeschlagen).
Future<bool> acceptInviteDialog(BuildContext context) async {
  final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
  if (!context.mounted) return false;
  var link = await _ask(context,
      title: tr('Einladung annehmen'),
      label: tr('oder Einladungs-Link einfügen'),
      hint: tr('…/einladung/…'),
      initial: clip.contains('/einladung/') ? clip.trim() : '',
      ok: tr('Beitreten'),
      extra: Builder(
        builder: (d) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: Text(tr('QR-Code scannen')),
            onPressed: () => Navigator.pop(d, '__scan__'),
          ),
        ),
      ));
  if (link == '__scan__' && context.mounted) link = await scanInviteQr(context);
  if (link == null || link.isEmpty || !context.mounted) return false;
  try {
    final r = await Api.instance.acceptInvite(link);
    if (context.mounted) _snack(context, r['msg'] as String? ?? tr('Beigetreten.'));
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
        title: tr('Neues Netzwerk'), hint: tr('z. B. Familie, Wanderfreunde'), ok: tr('Anlegen'));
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
      appBar: AppBar(title: Text(tr('Netzwerke')), actions: const [HelpButton()]),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.group_add_rounded),
        label: Text(tr('Neues Netzwerk')),
        onPressed: _create,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(tr('Wer deine Unterwegs-Meldungen bekommt. Du kannst in mehreren Netzwerken sein, z. B. Familie und Wanderfreunde.')),
            ),
            if (_error != null) Card(child: ListTile(leading: const Icon(Icons.error_outline_rounded), title: Text(_error!))),
            if (nets == null && _error == null) const Center(child: CircularProgressIndicator()),
            if (nets != null && nets.isEmpty)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(tr('Du bist noch in keinem Netzwerk. Leg eins an oder nimm eine Einladung an.')),
                ),
              ),
            for (final n in nets ?? <NetworkDetail>[])
              Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.groups_rounded)),
                  title: Text(n.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${n.members.length} ${n.members.length == 1 ? tr('Person') : tr('Personen')}'
                      '${tr(' · du bist {role}', {'role': roleLabel(n.role)})}'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _open(n),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.mark_email_read_rounded),
              label: Text(tr('Einladung annehmen')),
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
        _snack(context, r['msg'] as String? ?? tr('Erledigt.'));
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
    // QR-Code zum Scannen, darunter Teilen und Kopieren
    await showInviteQr(context,
        link: link,
        network: n.name,
        shareText: tr('Komm in unser Netzwerk „{n}“ bei Mom Watch. Dann siehst du, wenn jemand unterwegs ist, und bekommst einen Alarm, wenn sich jemand nicht zurückmeldet:\n{link}', {'n': n.name, 'link': link}));
  }

  Future<void> _showCode(String code, String name) async {
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Code für {name}', {'name': name})),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: SelectableText(code,
                style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold, letterSpacing: 8)),
          ),
          const SizedBox(height: 12),
          Text(tr('1. Auf dem Handy von {name} die Mom-Watch-App installieren ({url}).\n', {'name': name, 'url': '${Api.instance.server}/app'})
              + tr('2. App öffnen, diesen Code eingeben, „Koppeln“ tippen.\n3. Alle Fragen mit „Erlauben“ beantworten.')),
          const SizedBox(height: 8),
          Text(tr('Gültig 30 Minuten und nur einmal.'), style: TextStyle(fontSize: 13)),
        ]),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.copy_rounded),
            label: Text(tr('Code kopieren')),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (mounted) _snack(context, tr('Code kopiert.'));
            },
          ),
          FilledButton(onPressed: () => Navigator.pop(d), child: Text(tr('Fertig'))),
        ],
      ),
    );
  }

  Future<void> _inviteEmail() async {
    final email = await _ask(context,
        title: tr('Per E-Mail einladen'), label: tr('E-Mail-Adresse'), hint: 'name@beispiel.at', ok: tr('Einladen'));
    if (email == null || email.isEmpty) return;
    final r = await _act('invite_email', {'email': email});
    if (r == null || !mounted) return;
    if (r['msg'] != null) _snack(context, r['msg'] as String);
  }

  Future<void> _addMama() async {
    final name = TextEditingController(text: tr('Mama'));
    final phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Jemanden ohne eigenes Konto dazunehmen')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('Für Mama, Oma, Opa …: Sie bekommen die einfache App mit großen Knöpfen.')),
          TextField(controller: name, decoration: InputDecoration(labelText: tr('Name'))),
          TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: tr('Telefonnummer'), hintText: '+43 …')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Anlegen und Code zeigen'))),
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
              subtitle: Text(roleLabel(m.role))),
          if (m.phone.isNotEmpty && !m.me)
            ListTile(
                leading: const Icon(Icons.call_rounded),
                title: Text(tr('{name} anrufen', {'name': m.name})),
                onTap: () {
                  Navigator.pop(d);
                  callNumber(m.phone);
                }),
          if (m.isMama && n.canManage)
            ListTile(
                leading: const Icon(Icons.pin_rounded),
                title: Text(m.paired ? tr('Code für weiteres Handy') : tr('Code fürs Handy')),
                onTap: () async {
                  Navigator.pop(d);
                  final r = await _act('pair', {'id': m.id});
                  final code = r?['code'] as String?;
                  if (code != null && mounted) await _showCode(code, m.name);
                }),
          if (n.canManage || m.me)
            ListTile(
                leading: const Icon(Icons.today_rounded),
                title: Text(tr('Täglicher Check-in')),
                subtitle: Text(tr('Zeiten für Grün/Gelb/Rot einstellen')),
                onTap: () {
                  Navigator.pop(d);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => DailySettingsScreen(memberId: m.id)));
                }),
          if (m.isMama && n.canManage)
            ListTile(
                leading: const Icon(Icons.edit_rounded),
                title: Text(tr('Name / Nummer ändern')),
                onTap: () async {
                  Navigator.pop(d);
                  final name = await _ask(context, title: tr('Name'), initial: m.name);
                  if (name == null || !mounted) return;
                  final phone = await _ask(context, title: tr('Telefonnummer'), label: tr('Nummer'), initial: m.phone);
                  if (phone == null) return;
                  await _act('edit', {'id': m.id, 'name': name, 'phone': phone});
                }),
          if (n.isFounder && !m.me && !m.isMama)
            ListTile(
                leading: const Icon(Icons.shield_rounded),
                title: Text(m.role == 'moderator' ? tr('Moderator entziehen') : tr('Zum Moderator machen')),
                subtitle: Text(tr('Moderatoren können einladen und Mitglieder verwalten')),
                onTap: () {
                  Navigator.pop(d);
                  _act('role', {'id': m.id, 'role': m.role == 'moderator' ? 'member' : 'moderator'});
                }),
          if (canRemove)
            ListTile(
                leading: const Icon(Icons.person_remove_rounded, color: Colors.red),
                title: Text(tr('Aus dem Netzwerk entfernen'), style: TextStyle(color: Colors.red)),
                onTap: () async {
                  Navigator.pop(d);
                  if (await _confirm(context, tr('{name} aus „{n}“ entfernen?', {'name': m.name, 'n': n.name}), tr('Entfernen'))) {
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
                  final name = await _ask(context, title: tr('Netzwerk umbenennen'), initial: n.name, ok: tr('Speichern'));
                  if (name != null && name.isNotEmpty) _act('rename', {'name': name});
                case 'revoke':
                  _act('revoke');
                case 'delete':
                  if (await _confirm(context, tr('Netzwerk „{n}“ für alle löschen?', {'n': n.name}), tr('Löschen'))) _act('delete');
                case 'leave':
                  if (await _confirm(context, tr('Netzwerk „{n}“ verlassen?', {'n': n.name}), tr('Verlassen'))) _act('leave');
              }
            },
            itemBuilder: (_) => [
              if (n.isFounder) PopupMenuItem(value: 'rename', child: Text(tr('Umbenennen'))),
              if (n.canManage && n.openInvites > 0)
                PopupMenuItem(value: 'revoke', child: Text(tr('Einladungs-Links ungültig machen'))),
              if (n.isFounder) PopupMenuItem(value: 'delete', child: Text(tr('Netzwerk löschen'))),
              if (!n.isFounder) PopupMenuItem(value: 'leave', child: Text(tr('Netzwerk verlassen'))),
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
            child: Text('${n.members.length} ${n.members.length == 1 ? tr('Person') : tr('Personen')}'
                '${tr(' · du bist {role}', {'role': roleLabel(n.role)})}'),
          ),
          if (n.canManage) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              icon: const Icon(Icons.qr_code_2_rounded),
              label: Text(tr('Jemanden einladen (QR-Code oder Link)'), style: TextStyle(fontSize: 17)),
              onPressed: _busy ? null : _invite,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              icon: const Icon(Icons.alternate_email_rounded),
              label: Text(tr('Per E-Mail einladen')),
              onPressed: _busy ? null : _inviteEmail,
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(4, 6, 4, 12),
              child: Text(tr('Du schickst einen Link (z. B. per WhatsApp). Er gilt 7 Tage. Wer ihn öffnet, meldet sich an und ist dabei. Per E-Mail erscheint die Einladung direkt in der App, auch wenn sich die Person erst registriert.'),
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
                    if (m.role != 'member') roleLabel(m.role),
                    if (m.isMama) m.paired ? tr('Einfache App') : tr('Handy noch nicht verbunden'),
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
              label: Text(tr('Mama / Oma ohne eigenes Konto dazunehmen')),
              onPressed: _busy ? null : _addMama,
            ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => launchUrl(Uri.parse('${Api.instance.server}/netzwerke/${n.id}'),
                mode: LaunchMode.externalApplication),
            child: Text(tr('Auch im Web öffnen')),
          ),
        ],
      ),
    );
  }
}
