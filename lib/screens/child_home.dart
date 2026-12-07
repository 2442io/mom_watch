import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/family_service.dart';
import '../services/models.dart';
import '../services/notification_service.dart';
import 'emergency_screen.dart';
import 'settings_screen.dart';

/// Ansicht für die Kinder: aktueller Status, bestätigen, kümmern, anrufen.
class ChildHome extends StatefulWidget {
  final VoidCallback onLeave;
  const ChildHome({super.key, required this.onLeave});

  @override
  State<ChildHome> createState() => _ChildHomeState();
}

class _ChildHomeState extends State<ChildHome> {
  final fs = FamilyService.instance;
  late final Stream<List<Checkin>> _recent = fs.recentCheckins();
  late final Stream<List<Member>> _members = fs.members();
  Timer? _tick;
  bool _pushOk = !kIsWeb;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _enablePush() async {
    try {
      final t = await setupPush();
      setState(() => _pushOk = t != null);
      if (t == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Push nicht möglich. Am iPhone die Seite zuerst zum Home-Bildschirm hinzufügen.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Push-Fehler: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mom Watch'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => SettingsScreen(onLeave: widget.onLeave)),
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<Member>>(
        stream: _members,
        builder: (context, msnap) {
          final members = msnap.data ?? [];
          return StreamBuilder<List<Checkin>>(
            stream: _recent,
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final list = snap.data!;
              final open = list.where((c) => c.isOpen).toList();
              final past = list.where((c) => !c.isOpen).toList();
              return ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (!_pushOk)
                    Card(
                      color: Colors.amber.shade100,
                      child: ListTile(
                        leading: const Icon(Icons.notifications_active),
                        title: const Text('Benachrichtigungen aktivieren'),
                        subtitle: const Text(
                            'iPhone: zuerst „Teilen > Zum Home-Bildschirm“, dann hier tippen.'),
                        onTap: _enablePush,
                      ),
                    ),
                  if (open.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('✅ Gerade ist niemand unterwegs.',
                            style: TextStyle(fontSize: 20)),
                      ),
                    ),
                  for (final c in open)
                    _OpenCard(checkin: c, members: members),
                  if (past.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
                      child: Text('Verlauf',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                    for (final c in past) _HistoryTile(checkin: c),
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _OpenCard extends StatelessWidget {
  final Checkin checkin;
  final List<Member> members;
  const _OpenCard({required this.checkin, required this.members});

  @override
  Widget build(BuildContext context) {
    final fs = FamilyService.instance;
    final c = checkin;
    final a = activityByKey(c.activity);
    final t = DateFormat.Hm('de_AT');
    final now = DateTime.now();
    final left = c.deadline.difference(now).inMinutes;
    final iAcked = c.acks.containsKey(fs.uid);
    final traveler = members.where((m) => m.uid == c.travelerUid).toList();
    final phone = traveler.isEmpty ? '' : traveler.first.phone;

    Color color;
    String status;
    switch (c.status) {
      case 'sos':
        color = Colors.red.shade100;
        status = '🆘 HILFE: ${c.sosReason ?? 'Notfall'}';
      case 'escalated':
        color = Colors.red.shade100;
        status = '🚨 Keine Rückmeldung seit ${t.format(c.deadline)}!';
      case 'due':
        color = Colors.orange.shade100;
        status = '⏰ Zeit abgelaufen, wartet auf Bestätigung';
      default:
        color = Colors.green.shade50;
        status = left >= 0
            ? 'Unterwegs, zurück bis ca. ${t.format(c.deadline)} (noch $left Min.)'
            : 'Zeit gerade abgelaufen';
    }

    final acked = c.acks.values
        .map((v) => (v as Map<String, dynamic>)['name'] as String? ?? '')
        .where((n) => n.isNotEmpty)
        .join(', ');

    return Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${a.emoji} ${c.travelerName}: ${a.label}',
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(status, style: const TextStyle(fontSize: 18)),
            Text('Los um ${t.format(c.startedAt)}'
                '${c.extensions > 0 ? ' · ${c.extensions}× verlängert' : ''}'),
            if (acked.isNotEmpty) Text('Gesehen: $acked'),
            if (c.handledByName != null)
              Text('👉 ${c.handledByName} kümmert sich',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            if (c.hasLocation)
              Text('Standort von ${c.locationAt == null ? '?' : t.format(c.locationAt!)}'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (!iAcked)
                FilledButton.icon(
                  icon: const Icon(Icons.thumb_up),
                  label: const Text('Gesehen'),
                  onPressed: () => fs.ack(c),
                ),
              if (c.isAlarm && c.handledByUid == null)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red),
                  icon: const Icon(Icons.directions_run),
                  label: const Text('Ich kümmere mich'),
                  onPressed: () => fs.takeCare(c),
                ),
              if (phone.isNotEmpty)
                OutlinedButton.icon(
                  icon: const Icon(Icons.call),
                  label: Text('${c.travelerName} anrufen'),
                  onPressed: () => callNumber(phone),
                ),
              if (c.hasLocation)
                OutlinedButton.icon(
                  icon: const Icon(Icons.map),
                  label: const Text('Karte'),
                  onPressed: () => launchUrl(Uri.parse(c.mapsUrl),
                      mode: LaunchMode.externalApplication),
                ),
              if (c.isAlarm)
                TextButton(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        content: Text(
                            'Ist ${c.travelerName} wohlauf? Dann wird der Alarm beendet.'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(d, false),
                              child: const Text('Nein')),
                          FilledButton(
                              onPressed: () => Navigator.pop(d, true),
                              child: const Text('Ja, alles ok')),
                        ],
                      ),
                    );
                    if (ok == true) await fs.closeByChild(c);
                  },
                  child: const Text('Alles ok, beenden'),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final Checkin checkin;
  const _HistoryTile({required this.checkin});

  @override
  Widget build(BuildContext context) {
    final c = checkin;
    final a = activityByKey(c.activity);
    final d = DateFormat('E d.M. HH:mm', 'de_AT');
    final t = DateFormat.Hm('de_AT');
    return ListTile(
      dense: true,
      leading: Text(a.emoji, style: const TextStyle(fontSize: 24)),
      title: Text('${c.travelerName}: ${a.label}'),
      subtitle: Text('${d.format(c.startedAt)}'
          '${c.endedAt != null ? ' – ${t.format(c.endedAt!)}' : ''}'
          '${c.sosReason != null ? ' · SOS' : ''}'),
    );
  }
}
