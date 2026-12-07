import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/models.dart';
import 'emergency_screen.dart';
import 'settings_screen.dart';

/// Ansicht für die Kinder mit Android: Status, bestätigen, kümmern, anrufen.
class ChildHome extends StatefulWidget {
  final VoidCallback onUnpair;
  const ChildHome({super.key, required this.onUnpair});

  @override
  State<ChildHome> createState() => _ChildHomeState();
}

class _ChildHomeState extends State<ChildHome> with WidgetsBindingObserver {
  final api = Api.instance;
  AppState? _s;
  String? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _s = api.last;
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final s = await api.state();
      if (mounted) setState(() {
        _s = s;
        _error = null;
      });
    } on ApiException catch (e) {
      if (e.status == 401) {
        await api.unpair();
        widget.onUnpair();
        return;
      }
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _do(Future<AppState> Function() f) async {
    try {
      final s = await f();
      if (mounted) setState(() => _s = s);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mom Watch'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => SettingsScreen(onUnpair: widget.onUnpair))),
          ),
        ],
      ),
      body: s == null
          ? Center(
              child: _error != null
                  ? Text(_error!)
                  : const CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (_error != null)
                    Card(
                        color: Colors.amber.shade100,
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text('⚠️ $_error'))),
                  if (!s.push)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                            'Push ist am Server noch nicht eingerichtet. '
                            'Meldungen kommen bis dahin über ntfy.'),
                      ),
                    ),
                  if (s.open.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('✅ Gerade ist niemand unterwegs.',
                            style: TextStyle(fontSize: 20)),
                      ),
                    ),
                  for (final c in s.open)
                    _OpenCard(
                      checkin: c,
                      myId: s.myId,
                      onAck: () => _do(() => api.ack(c.id)),
                      onCare: () => _do(() => api.care(c.id)),
                      onClose: () => _do(() => api.close(c.id)),
                    ),
                  if (s.recent.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
                      child: Text('Verlauf',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                    for (final c in s.recent) _HistoryTile(checkin: c),
                  ],
                ],
              ),
            ),
    );
  }
}

class _OpenCard extends StatelessWidget {
  final Checkin checkin;
  final String myId;
  final VoidCallback onAck;
  final VoidCallback onCare;
  final VoidCallback onClose;
  const _OpenCard({
    required this.checkin,
    required this.myId,
    required this.onAck,
    required this.onCare,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final c = checkin;
    final a = activityByKey(c.activity);
    final t = DateFormat.Hm('de_AT');
    final left = c.deadline.difference(DateTime.now()).inMinutes;
    final iAcked = c.acks.any((x) => x.id == myId);

    final (Color color, String status) = switch (c.status) {
      'sos' => (Colors.red.shade100, '🆘 HILFE: ${c.sosReason ?? 'Notfall'}'),
      'escalated' => (Colors.red.shade100, '🚨 Keine Rückmeldung seit ${t.format(c.deadline)}!'),
      'due' => (Colors.orange.shade100, '⏰ Zeit abgelaufen, Alarm läuft bei ${c.traveler}'),
      _ => (
          Colors.green.shade50,
          left >= 0
              ? 'Zurück bis ca. ${t.format(c.deadline)} (noch $left Min.)'
              : 'Zeit gerade abgelaufen'
        ),
    };
    final acked = c.acks.map((x) => x.name).join(', ');

    return Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${a.emoji} ${c.traveler}: ${a.label}',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(status, style: const TextStyle(fontSize: 18)),
            Text('Los um ${t.format(c.startedAt)}'
                '${c.extensions > 0 ? ' · ${c.extensions}× verlängert' : ''}'),
            if (acked.isNotEmpty) Text('Gesehen: $acked'),
            if (c.handledBy != null)
              Text('👉 ${c.handledBy} kümmert sich',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            if (c.locAt != null) Text('Standort von ${t.format(c.locAt!)}'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (!iAcked)
                FilledButton.icon(
                    icon: const Icon(Icons.thumb_up),
                    label: const Text('Gesehen'),
                    onPressed: onAck),
              if (c.isAlarm && c.handledBy == null)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red),
                  icon: const Icon(Icons.directions_run),
                  label: const Text('Ich kümmere mich'),
                  onPressed: onCare,
                ),
              if (c.travelerPhone.isNotEmpty)
                OutlinedButton.icon(
                  icon: const Icon(Icons.call),
                  label: Text('${c.traveler} anrufen'),
                  onPressed: () => callNumber(c.travelerPhone),
                ),
              if (c.mapUrl != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.map),
                  label: const Text('Karte'),
                  onPressed: () => launchUrl(Uri.parse(c.mapUrl!),
                      mode: LaunchMode.externalApplication),
                ),
              if (c.isAlarm)
                TextButton(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        content: Text(
                            'Ist ${c.traveler} wohlauf? Dann wird der Alarm beendet.'),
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
                    if (ok == true) onClose();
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
      title: Text('${c.traveler}: ${a.label}'),
      subtitle: Text('${d.format(c.startedAt)}'
          '${c.endedAt != null ? ' – ${t.format(c.endedAt!)}' : ''}'
          '${c.sosReason != null ? ' · SOS' : ''}'),
    );
  }
}
