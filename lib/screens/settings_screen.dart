import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/notification_service.dart';
import '../services/updater.dart';
import 'admin_screen.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback onUnpair;
  const SettingsScreen({super.key, required this.onUnpair});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  VoidCallback get onUnpair => widget.onUnpair;

  Future<void> _test(BuildContext context, {required bool alarm}) async {
    try {
      final msg = await Api.instance.sendTest(alarm: alarm);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _editProfile(BuildContext context) async {
    final s = Api.instance.last;
    final name = TextEditingController(text: s?.myName ?? '');
    final phone = TextEditingController(text: s?.myPhone ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Dein Profil'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
          TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                  labelText: 'Telefonnummer', hintText: '+43 …', helperText: 'Für den „Anrufen“-Knopf im Alarm')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Speichern')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.instance.saveProfile(name.text.trim(), phone.text.trim());
      if (mounted) setState(() {});
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = Api.instance;
    final mama = api.role == 'mama';
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            title: const Text('Verbunden mit'),
            subtitle: Text(api.server),
          ),
          ListTile(
            title: const Text('Push'),
            subtitle: Text(!(api.last?.push ?? false)
                ? 'am Server noch nicht eingerichtet (Meldungen kommen über ntfy)'
                : pushAvailable
                    ? 'aktiv'
                    : 'Server hat den Schlüssel, aber noch keine App-Werte – siehe System'),
          ),
          if (!mama) ...[
            ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(api.last?.myName ?? ''),
              subtitle: Text((api.last?.myPhone ?? '').isEmpty
                  ? 'Keine Telefonnummer – andere können dich im Notfall nicht anrufen'
                  : api.last!.myPhone),
              trailing: const Icon(Icons.edit_rounded),
              onTap: () => _editProfile(context),
            ),
            Row(children: [
              Expanded(
                  child: OutlinedButton(
                      onPressed: () => _test(context, alarm: false),
                      child: const Text('Test-Meldung'))),
              const SizedBox(width: 8),
              Expanded(
                  child: OutlinedButton(
                      onPressed: () => _test(context, alarm: true),
                      child: const Text('Probealarm'))),
            ]),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
              child: Text('Geht über den Server – so wie echte Meldungen.', style: TextStyle(fontSize: 13)),
            ),
          ],
          if (api.last?.isAdmin ?? false)
            FilledButton.tonalIcon(
              icon: const Icon(Icons.tune_rounded),
              label: const Text('System (Verwaltung)'),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const AdminScreen())),
            ),
          ListTile(
            title: const Text('Version'),
            subtitle: Text('App $appVersionLabel'
                '${(api.last?.serverVersion ?? '').isNotEmpty ? '\nServer ${api.last!.serverVersion}' : ''}'),
          ),
          _UpdateButton(onUnpair: onUnpair),
          const Divider(),
          OutlinedButton(
            onPressed: () => showLocal(
                id: 4242,
                title: '🔔 Test-Alarm',
                body: 'So klingt ein Alarm. Antippen zum Beenden.',
                alarm: true),
            child: const Text('Test-Alarm auf diesem Handy'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => requestAndroidPermissions(mama: mama),
            child: const Text('Berechtigungen erneut abfragen'),
          ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Wichtig bei Samsung: Einstellungen › Apps › Mom Watch › Akku › '
              '„Nicht eingeschränkt“ wählen, damit Alarme zuverlässig ankommen.',
            ),
          ),
          if (!mama)
            TextButton(
              onPressed: () => launchUrl(Uri.parse('${api.server}/netzwerke'),
                  mode: LaunchMode.externalApplication),
              child: const Text('Netzwerke verwalten (Webseite)'),
            ),
          const Divider(height: 32),
          TextButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  content: const Text('Dieses Handy entkoppeln?'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: const Text('Abbrechen')),
                    FilledButton(
                        onPressed: () => Navigator.pop(d, true),
                        child: const Text('Entkoppeln')),
                  ],
                ),
              );
              if (ok == true) {
                await api.unpair();
                if (context.mounted) await Navigator.of(context).maybePop();
                onUnpair();
              }
            },
            child: const Text('Entkoppeln'),
          ),
        ],
      ),
    );
  }
}

/// „Nach Update suchen“: fragt den Server und installiert bei Bedarf.
class _UpdateButton extends StatefulWidget {
  final VoidCallback onUnpair;
  const _UpdateButton({required this.onUnpair});

  @override
  State<_UpdateButton> createState() => _UpdateButtonState();
}

class _UpdateButtonState extends State<_UpdateButton> {
  bool _busy = false;

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      final s = await Api.instance.state();
      if (!mounted) return;
      final u = s.update;
      if (updateAvailable(u)) {
        await installUpdate(context, u!);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(u == null
                ? 'Am Server liegt keine App zum Aktualisieren.'
                : 'Du hast die neueste Version ($appVersionLabel).')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        icon: const Icon(Icons.system_update_rounded),
        label: Text(_busy ? 'Suche …' : 'Nach Update suchen'),
        onPressed: _busy ? null : _check,
      );
}
