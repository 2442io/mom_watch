import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/family_service.dart';
import '../services/models.dart';
import '../services/notification_service.dart';
import 'emergency_screen.dart';
import 'settings_screen.dart';

/// Startseite für die Person, die unterwegs ist (Mama).
/// Bewusst sehr groß und mit wenigen Knöpfen.
class TravelerHome extends StatefulWidget {
  final VoidCallback onLeave;
  const TravelerHome({super.key, required this.onLeave});

  @override
  State<TravelerHome> createState() => _TravelerHomeState();
}

class _TravelerHomeState extends State<TravelerHome> {
  final fs = FamilyService.instance;
  late final Stream<Checkin?> _open = fs.myOpenCheckin();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Checkin?>(
      stream: _open,
      builder: (context, snap) {
        final c = snap.data;
        return Scaffold(
          appBar: AppBar(
            title: Text('Hallo ${fs.profile?.name ?? ''}'),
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
          body: SafeArea(
            child: snap.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : c == null
                    ? const _ActivityPicker()
                    : _ActiveCheckin(checkin: c),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: SizedBox(
                height: 72,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red),
                  icon: const Icon(Icons.sos, size: 36),
                  label: const Text('NOTRUF / HILFE',
                      style: TextStyle(fontSize: 26)),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => EmergencyScreen(openCheckin: c)),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ActivityPicker extends StatelessWidget {
  const _ActivityPicker();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Wohin gehst du?',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.15,
              children: [
                for (final a in activities)
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                    ),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => _DurationPicker(activity: a)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(a.emoji, style: const TextStyle(fontSize: 48)),
                        const SizedBox(height: 6),
                        Text(a.label, style: const TextStyle(fontSize: 24)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DurationPicker extends StatefulWidget {
  final Activity activity;
  const _DurationPicker({required this.activity});

  @override
  State<_DurationPicker> createState() => _DurationPickerState();
}

class _DurationPickerState extends State<_DurationPicker> {
  bool _busy = false;

  Future<void> _start(int min) async {
    setState(() => _busy = true);
    try {
      final id = await FamilyService.instance.startCheckin(widget.activity.key, min);
      await scheduleLocalDueAlarm(id, DateTime.now().add(Duration(minutes: min)));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Fehler: $e')));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const options = [15, 30, 60, 90, 120, 180];
    String label(int m) => m < 60
        ? '$m Minuten'
        : m % 60 == 0
            ? '${m ~/ 60} Stunde${m == 60 ? '' : 'n'}'
            : '${m ~/ 60}½ Stunden';
    return Scaffold(
      appBar: AppBar(
          title: Text('${widget.activity.emoji} ${widget.activity.label}')),
      body: SafeArea(
        child: _busy
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text('Wie lange ungefähr?',
                      style:
                          TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  for (final m in options)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: SizedBox(
                        height: 76,
                        child: FilledButton(
                          onPressed: () => _start(m),
                          child: Text(label(m),
                              style: const TextStyle(fontSize: 28)),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _ActiveCheckin extends StatefulWidget {
  final Checkin checkin;
  const _ActiveCheckin({required this.checkin});

  @override
  State<_ActiveCheckin> createState() => _ActiveCheckinState();
}

class _ActiveCheckinState extends State<_ActiveCheckin> {
  final fs = FamilyService.instance;
  Timer? _tick;
  Timer? _loc;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
    // Standort aktualisieren, solange die App offen ist.
    fs.updateLocation(widget.checkin.id);
    _loc = Timer.periodic(const Duration(minutes: 3),
        (_) => fs.updateLocation(widget.checkin.id));
    scheduleLocalDueAlarm(widget.checkin.id, widget.checkin.deadline);
  }

  @override
  void didUpdateWidget(covariant _ActiveCheckin old) {
    super.didUpdateWidget(old);
    if (old.checkin.deadline != widget.checkin.deadline) {
      scheduleLocalDueAlarm(widget.checkin.id, widget.checkin.deadline);
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _loc?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await cancelLocal(notificationIdFor(widget.checkin.id));
      await f();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Fehler: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.checkin;
    final a = activityByKey(c.activity);
    final now = DateTime.now();
    final left = c.deadline.difference(now).inMinutes;
    final overdue = c.isAlarm || left < 0;
    final timeFmt = DateFormat.Hm('de_AT');
    final acked = c.acks.values
        .map((v) => (v as Map<String, dynamic>)['name'] as String? ?? '')
        .where((n) => n.isNotEmpty)
        .toList();

    String headline;
    if (c.status == 'sos') {
      headline = 'Hilfe wurde gerufen.\nDie Familie ist informiert.';
    } else if (c.status == 'escalated') {
      headline = 'Die Familie wurde alarmiert.\nBitte melde dich!';
    } else if (overdue) {
      headline = 'Zeit ist um!\nIst alles in Ordnung?';
    } else {
      headline = '${a.emoji} ${a.label}\nzurück bis ca. ${timeFmt.format(c.deadline)}';
    }

    return Container(
      color: overdue ? Colors.red.shade50 : null,
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Text(headline,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: overdue ? Colors.red.shade800 : null)),
          if (!overdue)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('noch ca. $left Min.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22)),
            ),
          const SizedBox(height: 8),
          Text(
            acked.isEmpty
                ? 'Noch niemand hat es gesehen.'
                : 'Gesehen von: ${acked.join(', ')} ✓',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18),
          ),
          if (c.handledByName != null)
            Text('${c.handledByName} kümmert sich.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 24),
          SizedBox(
            height: 96,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700),
              icon: const Icon(Icons.home, size: 40),
              label: const Text('Bin zurück', style: TextStyle(fontSize: 32)),
              onPressed: _busy ? null : () => _run(() => fs.finish(c)),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 80,
                child: FilledButton.tonal(
                  onPressed: _busy ? null : () => _run(() => fs.extend(c, 15)),
                  child: const Text('+15 Min', style: TextStyle(fontSize: 26)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 80,
                child: FilledButton.tonal(
                  onPressed: _busy ? null : () => _run(() => fs.extend(c, 30)),
                  child: const Text('+30 Min', style: TextStyle(fontSize: 26)),
                ),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
