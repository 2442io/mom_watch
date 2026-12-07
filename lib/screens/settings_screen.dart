import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/family_service.dart';
import '../services/models.dart';
import '../services/notification_service.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback onLeave;
  const SettingsScreen({super.key, required this.onLeave});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final fs = FamilyService.instance;
  final _phone = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final isChild = fs.profile?.role == Role.child;
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: StreamBuilder<Map<String, dynamic>>(
        stream: fs.family(),
        builder: (context, snap) {
          final fam = snap.data ?? {};
          final code = fam['code'] as String? ?? '…';
          final topic = fam['ntfyTopic'] as String? ?? '';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ListTile(
                title: const Text('Familien-Code'),
                subtitle: Text(code,
                    style: const TextStyle(
                        fontSize: 28, fontWeight: FontWeight.bold)),
                trailing: IconButton(
                  icon: const Icon(Icons.copy),
                  onPressed: () => Clipboard.setData(ClipboardData(text: code)),
                ),
              ),
              if (isChild && topic.isNotEmpty) ...[
                const Divider(),
                const ListTile(
                  title: Text('ntfy (für iPhone, kostenlos)'),
                  subtitle: Text(
                      'Die App „ntfy“ installieren, auf + tippen und dieses '
                      'Thema abonnieren. Dann kommen alle Meldungen und Alarme '
                      'auch dort an.'),
                ),
                ListTile(
                  title: SelectableText(topic),
                  trailing: IconButton(
                    icon: const Icon(Icons.copy),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: topic)),
                  ),
                ),
                TextButton(
                  onPressed: () => launchUrl(Uri.parse('https://ntfy.sh/$topic'),
                      mode: LaunchMode.externalApplication),
                  child: const Text('Im Browser öffnen'),
                ),
              ],
              const Divider(),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                    labelText: 'Meine Telefonnummer ändern',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () async {
                  await fs.updateMe({'phone': _phone.text.trim()});
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Gespeichert')));
                  }
                },
                child: const Text('Speichern'),
              ),
              const Divider(height: 32),
              OutlinedButton(
                onPressed: () async {
                  await setupPush();
                  if (!kIsWeb) {
                    await requestAndroidPermissions(
                        traveler: fs.profile?.role == Role.traveler);
                  }
                },
                child: const Text('Benachrichtigungen neu einrichten'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => showLocal(
                    id: 4242,
                    title: '🔔 Test-Alarm',
                    body: 'So klingt ein Alarm.',
                    alarm: true),
                child: const Text('Test-Alarm auf diesem Handy'),
              ),
              if (!kIsWeb)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(
                    'Wichtig bei Samsung: Einstellungen > Apps > Mom Watch > '
                    'Akku > „Nicht eingeschränkt“ wählen, damit Alarme '
                    'zuverlässig ankommen.',
                  ),
                ),
              const Divider(height: 32),
              TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                      content: const Text(
                          'Dieses Handy von der Familie abmelden?'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(d, false),
                            child: const Text('Abbrechen')),
                        FilledButton(
                            onPressed: () => Navigator.pop(d, true),
                            child: const Text('Abmelden')),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await fs.leave();
                    if (context.mounted) Navigator.pop(context);
                    widget.onLeave();
                  }
                },
                child: const Text('Abmelden / neu einrichten'),
              ),
            ],
          );
        },
      ),
    );
  }
}
