import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/models.dart';
import '../services/notification_service.dart';
import '../services/i18n.dart';

/// „Ich bin unterwegs“: Aktivität, Tour-Link, Zeitfenster, Netzwerke.
class TripNewScreen extends StatefulWidget {
  final List<Network> networks;
  const TripNewScreen({super.key, required this.networks});

  @override
  State<TripNewScreen> createState() => _TripNewScreenState();
}

class _TripNewScreenState extends State<TripNewScreen> {
  String _activity = 'wandern';
  final _title = TextEditingController();
  final _link = TextEditingController();
  final _note = TextEditingController();
  bool _later = false;
  late DateTime _start;
  late DateTime _until;
  late Set<String> _nets;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final q = DateTime(now.year, now.month, now.day, now.hour, (now.minute ~/ 15 + 1) * 15);
    _start = q.add(const Duration(hours: 1));
    _until = q.add(const Duration(hours: 2));
    _nets = widget.networks.map((n) => n.id).toSet();
  }

  DateTime get _from => _later ? _start : DateTime.now();

  Future<DateTime?> _pick(DateTime initial) async {
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (d == null || !mounted) return null;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _submit() async {
    if (!_until.isAfter(_from.add(const Duration(minutes: 4)))) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Bitte eine Rückkehrzeit nach dem Start wählen.'))));
      return;
    }
    if (_nets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Bitte mindestens ein Netzwerk wählen.'))));
      return;
    }
    setState(() => _busy = true);
    try {
      final s = await Api.instance.startTrip(
        activity: _activity,
        until: _until,
        startsAt: _later ? _start : null,
        title: _title.text.trim(),
        link: _link.text.trim(),
        note: _note.text.trim(),
        networks: _nets.toList(),
      );
      final c = s.checkin;
      if (c != null) {
        await scheduleLocalSoonReminder(c.id, c.deadline);
        await scheduleLocalDueAlarm(c.id, c.deadline);
      }
      if (mounted) Navigator.pop(context, s);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('E d.M., HH:mm', I18n.locale);
    Widget section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)));
    return Scaffold(
      appBar: AppBar(title: Text(tr('Ich bin unterwegs'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(tr('Dein Netzwerk bekommt eine Meldung. 15 Minuten vor Ende erinnern wir dich.')),
          section(tr('Was?')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in activities)
              ChoiceChip(
                label: Text('${a.emoji} ${a.label}'),
                selected: _activity == a.key,
                onSelected: (_) => setState(() => _activity = a.key),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _title, maxLength: 80,
              decoration: InputDecoration(labelText: tr('Titel (optional)'), hintText: tr('z. B. Hochschwab über die Häuselalm'))),
          TextField(controller: _link, keyboardType: TextInputType.url, maxLength: 500,
              decoration: InputDecoration(labelText: tr('Link zur Tour (optional)'), hintText: 'https://…')),
          section(tr('Wann?')),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(tr('Jetzt los'))),
              ButtonSegment(value: true, label: Text(tr('Später'))),
            ],
            selected: {_later},
            onSelectionChanged: (v) => setState(() => _later = v.first),
          ),
          if (_later)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.play_arrow_rounded),
              title: Text(tr('Start')),
              subtitle: Text(f.format(_start)),
              onTap: () async {
                final d = await _pick(_start);
                if (d != null) setState(() => _start = d);
              },
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.flag_rounded),
            title: Text(tr('Zurück spätestens')),
            subtitle: Text(f.format(_until), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            onTap: () async {
              final d = await _pick(_until);
              if (d != null) setState(() => _until = d);
            },
          ),
          Wrap(spacing: 8, children: [
            for (final h in [1, 3, 6])
              ActionChip(
                label: Text(tr('+{h} Std', {'h': h})),
                onPressed: () => setState(() => _until = _from.add(Duration(hours: h))),
              ),
          ]),
          section(tr('Wer soll es wissen?')),
          for (final n in widget.networks)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _nets.contains(n.id),
              title: Text(n.name),
              subtitle: Text('${n.size - 1} ${n.size - 1 == 1 ? tr('Person') : tr('Personen')}'),
              onChanged: (v) => setState(() => v == true ? _nets.add(n.id) : _nets.remove(n.id)),
            ),
          TextField(controller: _note, maxLines: 2, maxLength: 300,
              decoration: InputDecoration(labelText: tr('Notiz (optional)'), hintText: tr('Route, Begleitung, Auto-Kennzeichen …'))),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
            icon: const Icon(Icons.send_rounded),
            label: Text(tr('Melden'), style: TextStyle(fontSize: 20)),
            onPressed: _busy ? null : _submit,
          ),
        ],
      ),
    );
  }
}

/// Fragt einen Grund ab (Verlängern / Abbrechen). Gibt null zurück, wenn abgebrochen.
Future<(int, String)?> askReason(BuildContext context, {required bool extend}) {
  final ctrl = TextEditingController();
  int minutes = 60;
  return showDialog<(int, String)>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: Text(extend ? tr('Verlängern') : tr('Abbrechen')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (extend)
            Wrap(spacing: 8, children: [
              for (final m in [30, 60, 120])
                ChoiceChip(
                  label: Text(m < 60 ? '+$m Min' : tr('+{h} Std', {'h': m ~/ 60})),
                  selected: minutes == m,
                  onSelected: (_) => set(() => minutes = m),
                ),
            ]),
          TextField(
            controller: ctrl,
            autofocus: true,
            maxLength: 120,
            decoration: InputDecoration(
                labelText: tr('Grund'),
                hintText: extend ? tr('z. B. Hütte hat noch offen') : tr('z. B. Wetter schlägt um')),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Zurück'))),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.pop(d, (minutes, ctrl.text.trim()));
            },
            child: Text(extend ? tr('Verlängern') : tr('Abbrechen')),
          ),
        ],
      ),
    ),
  );
}
