import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/notification_service.dart';
import '../services/updater.dart';

class SettingsScreen extends StatelessWidget {
  final VoidCallback onUnpair;
  const SettingsScreen({super.key, required this.onUnpair});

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
            subtitle: Text(!kPushBuild
                ? 'Diese App wurde ohne Firebase gebaut.'
                : (api.last?.push ?? false)
                    ? 'aktiv'
                    : 'am Server noch nicht eingerichtet'),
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
                if (context.mounted) Navigator.pop(context);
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
        icon: const Icon(Icons.system_update),
        label: Text(_busy ? 'Suche …' : 'Nach Update suchen'),
        onPressed: _busy ? null : _check,
      );
}
