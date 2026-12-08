import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';

/// Verwaltung für Admins: alles aus „System“ im Web.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  Map<String, dynamic>? _d;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _run('');
  }

  Future<void> _run(String action, [Map<String, dynamic>? body]) async {
    setState(() => _busy = true);
    try {
      final d = await Api.instance.admin(action, body);
      if (!mounted) return;
      setState(() {
        _d = d;
        _error = null;
      });
      final msg = d['msg'] as String?;
      if (msg != null && msg.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// JSON einfügen: Text aus der Zwischenablage wird vorgeschlagen.
  Future<void> _paste(String title, String hint, String action) async {
    final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted) return;
    final c = TextEditingController(text: clip.trim().startsWith('{') ? clip.trim() : '');
    final json = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(hint, style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 8),
          TextField(
            controller: c,
            maxLines: 6,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(border: OutlineInputBorder(), hintText: '{ … }'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Speichern')),
        ],
      ),
    );
    if (json != null && json.isNotEmpty) await _run(action, {'json': json});
  }

  Widget _section(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)));

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final status = (d?['status'] as List?) ?? [];
    final log = (d?['log'] as List?) ?? [];
    final missing = status.where((s) => s['ok'] != true).length;
    final day = DateFormat('E d.M. HH:mm', 'de_AT');
    return Scaffold(
      appBar: AppBar(title: const Text('System')),
      body: RefreshIndicator(
        onRefresh: () => _run(''),
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) Card(child: ListTile(leading: const Icon(Icons.error_outline_rounded), title: Text(_error!))),
            if (d != null) ...[
              Padding(
                padding: const EdgeInsets.all(4),
                child: Text(missing == 0 ? 'Alles läuft.' : '$missing ${missing == 1 ? 'Punkt' : 'Punkte'} offen. Der Rest läuft.',
                    style: const TextStyle(fontSize: 18)),
              ),
              Card(
                child: Column(children: [
                  for (final s in status)
                    ListTile(
                      leading: Icon(s['ok'] == true ? Icons.check_circle_rounded : Icons.error_rounded,
                          color: s['ok'] == true ? Colors.green : Colors.orange),
                      title: Text('${s['label']}'),
                      subtitle: Text('${s['hint']}'),
                    ),
                ]),
              ),
              _section('Push an die Android-App'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(d['fcm_project'] != null
                        ? 'Firebase-Projekt: ${d['fcm_project']}'
                        : 'Noch kein Firebase-Schlüssel. Bis dahin kommt alles über ntfy.'),
                    const SizedBox(height: 4),
                    Text(d['fcm_client'] != null
                        ? 'App-Werte bereit (${d['fcm_client']}). Die App nutzt sie automatisch.'
                        : (d['fcm_client_error'] as String? ?? 'App-Werte fehlen noch.'),
                        style: TextStyle(color: d['fcm_client'] != null ? null : Colors.orange.shade800)),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.key_rounded),
                      label: Text(d['fcm_project'] != null ? 'Schlüssel ersetzen' : 'Schlüssel einfügen'),
                      onPressed: _busy
                          ? null
                          : () => _paste('Firebase-Schlüssel',
                              'Firebase-Konsole › Projekteinstellungen › Dienstkonten › „Neuen privaten Schlüssel generieren“. Inhalt der JSON-Datei kopieren und hier einfügen. Bleibt nur auf deinem Server.',
                              'fcm'),
                    ),
                    if (d['fcm_project'] != null && d['fcm_client'] == null)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('App-Werte automatisch holen'),
                        onPressed: _busy ? null : () => _run('fcm-discover'),
                      ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _paste('google-services.json',
                              'Nur nötig, wenn das automatische Holen nicht klappt: Firebase-Konsole › Projekteinstellungen › Deine Apps › Android › google-services.json.',
                              'fcm-client'),
                      child: const Text('google-services.json einfügen'),
                    ),
                  ]),
                ),
              ),
              _section('Timer'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Cronjob beim Hoster (alle 5 Minuten):'),
                    SelectableText('${d['cron_cli']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    if (d['cron_url'] != null) ...[
                      const SizedBox(height: 8),
                      const Text('Optional genauer – cron-job.org jede Minute auf:'),
                      SelectableText('${d['cron_url']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    ],
                  ]),
                ),
              ),
              _section('Verbindung und Protokoll'),
              OutlinedButton.icon(
                icon: const Icon(Icons.network_check_rounded),
                label: const Text('Verbindung zu ntfy prüfen'),
                onPressed: _busy ? null : () => _run('probe'),
              ),
              Card(
                child: Column(children: [
                  if (log.isEmpty) const ListTile(title: Text('Noch keine Meldungen verschickt.')),
                  for (final l in log)
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.circle_rounded, size: 12, color: l['ok'] == true ? Colors.green : Colors.red),
                      title: Text('${l['type']} → ${l['name']}'),
                      subtitle: Text('${day.format(DateTime.fromMillisecondsSinceEpoch((l['at'] as num).toInt() * 1000))} · ${l['detail']}'),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Server ${d['version']}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
