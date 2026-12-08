import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/models.dart';
import '../services/notification_service.dart';
import '../services/i18n.dart';
import 'motion.dart';
import 'palette.dart';
import 'ui.dart';
import 'help_screen.dart';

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
    final p = Pal.of(context);
    final f = DateFormat('E d.M.', I18n.locale);
    final hm = DateFormat.Hm(I18n.locale);
    final dur = _until.difference(_from);
    final durText = dur.isNegative
        ? '–'
        : dur.inMinutes < 60
            ? tr('{m} Min.', {'m': dur.inMinutes})
            : tr('{h} Std. {m} Min.', {'h': dur.inHours, 'm': dur.inMinutes % 60}).replaceAll(' 0 Min.', '');
    var i = 0;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Ich bin unterwegs')), actions: const [HelpButton()]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: BrandButton(label: tr('Melden'), icon: Icons.send_rounded, busy: _busy, onPressed: _submit),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
            child: Text(tr('Dein Netzwerk bekommt eine Meldung. 15 Minuten vor Ende erinnern wir dich.'), style: TextStyle(color: p.muted)),
          ),
          SectionTitle(tr('Was?')),
          FadeSlideIn(
            index: i++,
            child: GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.15,
              children: [for (final a in activities) _ActivityTile(a: a, selected: _activity == a.key, onTap: () => setState(() => _activity = a.key))],
            ),
          ),
          SectionTitle(tr('Wann?')),
          FadeSlideIn(
            index: i++,
            child: SoftCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, icon: const Icon(Icons.bolt_rounded), label: Text(tr('Jetzt los'))),
                    ButtonSegment(value: true, icon: const Icon(Icons.event_rounded), label: Text(tr('Später'))),
                  ],
                  selected: {_later},
                  onSelectionChanged: (v) => setState(() => _later = v.first),
                ),
                AnimatedSize(
                  duration: Motion.move,
                  curve: Motion.out,
                  child: _later
                      ? _TimeRow(
                          icon: Icons.play_arrow_rounded,
                          label: tr('Start'),
                          value: '${f.format(_start)}, ${hm.format(_start)}',
                          onTap: () async {
                            final d = await _pick(_start);
                            if (d != null) setState(() => _start = d);
                          },
                        )
                      : const SizedBox(width: double.infinity),
                ),
                _TimeRow(
                  icon: Icons.flag_rounded,
                  label: tr('Zurück spätestens'),
                  value: '${f.format(_until)}, ${hm.format(_until)}',
                  big: true,
                  onTap: () async {
                    final d = await _pick(_until);
                    if (d != null) setState(() => _until = d);
                  },
                ),
                const SizedBox(height: 4),
                Row(children: [
                  for (final h in [1, 2, 3, 6]) ...[
                    Expanded(
                      child: Pressable(
                        child: ActionChip(
                          label: SizedBox(width: double.infinity, child: Text(tr('+{h} Std', {'h': h}), textAlign: TextAlign.center)),
                          onPressed: () => setState(() => _until = _from.add(Duration(hours: h))),
                        ),
                      ),
                    ),
                    if (h != 6) const SizedBox(width: 6),
                  ],
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Icon(Icons.timelapse_rounded, size: 18, color: p.muted),
                  const SizedBox(width: 6),
                  Text(tr('Dauer: {d}', {'d': durText}), style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
                ]),
              ]),
            ),
          ),
          SectionTitle(tr('Wer soll es wissen?')),
          FadeSlideIn(
            index: i++,
            child: SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                for (final (k, n) in widget.networks.indexed) ...[
                  if (k > 0) const Divider(indent: 76, endIndent: 18),
                  _NetToggle(
                    name: n.name,
                    sub: '${n.size - 1} ${n.size - 1 == 1 ? tr('Person') : tr('Personen')}',
                    on: _nets.contains(n.id),
                    onTap: () => setState(() => _nets.contains(n.id) ? _nets.remove(n.id) : _nets.add(n.id)),
                  ),
                ],
              ]),
            ),
          ),
          SectionTitle(tr('Details (optional)')),
          FadeSlideIn(
            index: i++,
            child: Column(children: [
              TextField(
                  controller: _title,
                  maxLength: 80,
                  decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.title_rounded), labelText: tr('Titel (optional)'), hintText: tr('z. B. Hochschwab über die Häuselalm'))),
              TextField(
                  controller: _link,
                  keyboardType: TextInputType.url,
                  maxLength: 500,
                  decoration: InputDecoration(prefixIcon: const Icon(Icons.link_rounded), labelText: tr('Link zur Tour (optional)'), hintText: 'https://…')),
              TextField(
                  controller: _note,
                  maxLines: 2,
                  maxLength: 300,
                  decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.notes_rounded), labelText: tr('Notiz (optional)'), hintText: tr('Route, Begleitung, Auto-Kennzeichen …'))),
            ]),
          ),
        ],
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  final Activity a;
  final bool selected;
  final VoidCallback onTap;
  const _ActivityTile({required this.a, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Pressable(
      child: AnimatedContainer(
        duration: Motion.move,
        curve: Motion.out,
        decoration: BoxDecoration(
          color: selected ? p.okSoft : p.card,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: selected ? p.brand : p.line, width: selected ? 2 : 1),
          boxShadow: selected ? null : p.shadow(context, lift: .5),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedScale(
                scale: selected ? 1.18 : 1,
                duration: Motion.move,
                curve: Curves.easeOutBack,
                child: Text(a.emoji, style: const TextStyle(fontSize: 30)),
              ),
              const SizedBox(height: 6),
              Text(a.label,
                  style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w600, fontSize: 14, color: selected ? p.brand : null)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool big;
  final VoidCallback onTap;
  const _TimeRow({required this.icon, required this.label, required this.value, required this.onTap, this.big = false});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: p.okSoft, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: p.brand),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(color: p.muted, fontSize: 13.5, fontWeight: FontWeight.w600)),
              Text(value, style: TextStyle(fontSize: big ? 21 : 17, fontWeight: FontWeight.w700, letterSpacing: -.3)),
            ]),
          ),
          Icon(Icons.edit_calendar_rounded, color: p.muted),
        ]),
      ),
    );
  }
}

class _NetToggle extends StatelessWidget {
  final String name;
  final String sub;
  final bool on;
  final VoidCallback onTap;
  const _NetToggle({required this.name, required this.sub, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ListTile(
      onTap: onTap,
      leading: Avatar(name, size: 42, icon: Icons.groups_rounded),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(sub, style: TextStyle(color: p.muted)),
      trailing: AnimatedContainer(
        duration: Motion.move,
        curve: Motion.out,
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: on ? p.brandGradient : null,
          border: on ? null : Border.all(color: p.line, width: 2),
        ),
        child: AnimatedScale(
          scale: on ? 1 : 0,
          duration: Motion.move,
          curve: Curves.easeOutBack,
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 19),
        ),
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
          if (extend) ...[
            // drei gleich breite Knöpfe in einer Zeile (früher brach „+2 Std“ um)
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  for (final m in [30, 60, 120])
                    ButtonSegment(value: m, label: Text(m < 60 ? '+$m Min' : tr('+{h} Std', {'h': m ~/ 60}), maxLines: 1, softWrap: false)),
                ],
                selected: {minutes},
                onSelectionChanged: (v) => set(() => minutes = v.first),
              ),
            ),
            const SizedBox(height: 16),
          ],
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
