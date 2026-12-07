import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/family_service.dart';
import '../services/models.dart';

Future<void> callNumber(String number) async {
  final clean = number.replaceAll(RegExp(r'[^0-9+]'), '');
  await launchUrl(Uri(scheme: 'tel', path: clean));
}

/// Notfall-Bildschirm: große Kacheln zum Anrufen + Familie alarmieren.
class EmergencyScreen extends StatefulWidget {
  final Checkin? openCheckin;
  const EmergencyScreen({super.key, this.openCheckin});

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  final fs = FamilyService.instance;
  bool _sosSent = false;

  Future<void> _sos(String reason) async {
    if (_sosSent) return;
    _sosSent = true;
    try {
      await fs.sos(open: widget.openCheckin, reason: reason);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Familie wurde alarmiert.',
                style: TextStyle(fontSize: 20))));
      }
    } catch (e) {
      _sosSent = false;
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Fehler: $e')));
      }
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
            Expanded(
                child: Text(label, style: const TextStyle(fontSize: 26))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notruf')),
      body: SafeArea(
        child: StreamBuilder<List<Member>>(
          stream: fs.members(),
          builder: (context, snap) {
            final family = (snap.data ?? [])
                .where((m) => m.uid != fs.uid && m.phone.isNotEmpty)
                .toList();
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _tile('🔔', 'Familie alarmieren', Colors.orange.shade800,
                    () => _sos('Hilfe-Knopf')),
                const SizedBox(height: 18),
                for (final m in family) ...[
                  _tile('📞', m.name, Colors.green.shade700,
                      () => callNumber(m.phone)),
                  const SizedBox(height: 12),
                ],
                const Divider(height: 32),
                _tile('🚑', 'Rettung 144', Colors.red.shade700, () {
                  _sos('Ruft Rettung (144)');
                  callNumber('144');
                }),
                const SizedBox(height: 12),
                _tile('👮', 'Polizei 133', Colors.blue.shade800, () {
                  _sos('Ruft Polizei (133)');
                  callNumber('133');
                }),
                const SizedBox(height: 12),
                _tile('🆘', 'Euro-Notruf 112', Colors.red.shade900, () {
                  _sos('Ruft Notruf (112)');
                  callNumber('112');
                }),
              ],
            );
          },
        ),
      ),
    );
  }
}
