import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/notification_service.dart';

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
              onPressed: () => launchUrl(Uri.parse('${api.server}/settings'),
                  mode: LaunchMode.externalApplication),
              child: const Text('Familie verwalten (Webseite)'),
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
