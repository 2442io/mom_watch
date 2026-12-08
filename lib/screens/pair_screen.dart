import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/i18n.dart';

/// Einmalig: Handy mit dem Mom-Watch-Server koppeln. Den Code gibt es in der
/// Web-App unter Einstellungen (für Mama: „Mama hinzufügen“, für Kinder:
/// „Kopplungs-Code für mein Handy“).
class PairScreen extends StatefulWidget {
  final VoidCallback onDone;
  const PairScreen({super.key, required this.onDone});

  @override
  State<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends State<PairScreen> {
  final _server = TextEditingController(text: Api.instance.server);
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _pair() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.instance.pair(_server.text, _code.text, 'Android');
      final mama = Api.instance.role == 'mama';
      await requestAndroidPermissions(mama: mama);
      if (mama) await LocationService.ensurePermission();
      widget.onDone();
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mom Watch einrichten'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              tr('Den 6-stelligen Code zeigt die Mom-Watch-Webseite: für dein Handy unter „Mein Handy“, für Mamas Handy unter „Familie“.'),
              style: TextStyle(fontSize: 18),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(fontSize: 28, letterSpacing: 4),
              decoration: InputDecoration(
                labelText: tr('Kopplungs-Code'),
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: tr('Einfügen'),
                  icon: const Icon(Icons.content_paste_rounded),
                  onPressed: () async {
                    final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
                    final code = t.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
                    if (code.isNotEmpty) setState(() => _code.text = code);
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),
            ExpansionTile(
              title: Text(tr('Server-Adresse')),
              subtitle: Text(_server.text),
              children: [
                TextField(
                  controller: _server,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  style: const TextStyle(color: Colors.red, fontSize: 18)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              height: 60,
              child: FilledButton(
                onPressed: _busy ? null : _pair,
                child: _busy
                    ? const CircularProgressIndicator()
                    : Text(tr('Koppeln'), style: TextStyle(fontSize: 22)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
