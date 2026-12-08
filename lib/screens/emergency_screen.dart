import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/models.dart';
import '../services/i18n.dart';
import 'help_screen.dart';

Future<void> callNumber(String number) async {
  final clean = number.replaceAll(RegExp(r'[^0-9+]'), '');
  await launchUrl(Uri(scheme: 'tel', path: clean));
}

/// Notruf: große Kacheln zum Anrufen. Bei 144/133/112 und „Familie alarmieren“
/// bekommt die ganze Familie sofort einen Alarm mit Standort.
class EmergencyScreen extends StatefulWidget {
  final List<FamilyContact> family;
  final Future<void> Function(String reason) onSos;
  const EmergencyScreen({super.key, required this.family, required this.onSos});

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  bool _sent = false;

  Future<void> _sos(String reason) async {
    if (_sent) return;
    _sent = true;
    await widget.onSos(reason);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text(tr('Familie wurde alarmiert.'), style: TextStyle(fontSize: 20))));
    }
  }

  Widget _tile(String emoji, String label, Color color, VoidCallback onTap) =>
      SizedBox(
        height: 88,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: color,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          onPressed: onTap,
          child: Row(children: [
            Text(emoji, style: const TextStyle(fontSize: 40)),
            const SizedBox(width: 16),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 26))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final kids = widget.family.where((f) => f.phone.isNotEmpty).toList();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Notruf')), actions: const [HelpButton()]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _tile('🔔', tr('Familie alarmieren'), Colors.orange.shade800,
                () => _sos(tr('Hilfe-Knopf'))),
            const SizedBox(height: 18),
            for (final k in kids) ...[
              _tile('📞', k.name, Colors.green.shade700, () => callNumber(k.phone)),
              const SizedBox(height: 12),
            ],
            const Divider(height: 32),
            _tile('🚑', tr('Rettung 144'), Colors.red.shade700, () {
              _sos(tr('Ruft Rettung (144)'));
              callNumber('144');
            }),
            const SizedBox(height: 12),
            _tile('👮', tr('Polizei 133'), Colors.blue.shade800, () {
              _sos(tr('Ruft Polizei (133)'));
              callNumber('133');
            }),
            const SizedBox(height: 12),
            _tile('🆘', tr('Euro-Notruf 112'), Colors.red.shade900, () {
              _sos(tr('Ruft Notruf (112)'));
              callNumber('112');
            }),
          ],
        ),
      ),
    );
  }
}
