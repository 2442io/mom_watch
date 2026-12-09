import 'package:flutter/cupertino.dart' show CupertinoTimerPicker, CupertinoTimerPickerMode;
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
import 'loc_mode.dart';

/// „Ich bin unterwegs“: Aktivität, Tour-Link, Zeitfenster, Netzwerke.
class TripNewScreen extends StatefulWidget {
  final List<Network> networks;
  const TripNewScreen({super.key, required this.networks});

  @override
  State<TripNewScreen> createState() => _TripNewScreenState();
}

class _TripNewScreenState extends State<TripNewScreen> {
  String _activity = 'wandern';
  late List<Activity> _mine = Api.instance.last?.myActivities ?? const [];
  final _title = TextEditingController();
  final _link = TextEditingController();
  final _note = TextEditingController();
  bool _later = false;
  int _locEvery = 0; // Standort: 0 live, N alle N Min., -1 aus
  final _with = <String>{}; // gemeinsame Tour: wer ist mit dabei
  List<NetworkDetail> _details = const [];
  late DateTime _start;
  late DateTime _until;
  late Set<String> _nets;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Mitglieder der Netzwerke für „Wer ist dabei?“ (ohne Netz einfach leer)
    Api.instance.networks().then((d) {
      if (mounted) setState(() => _details = d);
    }, onError: (_) {});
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

  /// „Eigenes …“: Name und Symbol wählen; der Server merkt es sich für nächstes Mal.
  Future<void> _addOwn() async {
    final a = await showModalBottomSheet<Activity>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _OwnActivitySheet(),
    );
    if (a == null || !mounted) return;
    setState(() {
      _mine = [a, ..._mine.where((x) => x.label != a.label)];
      _activity = a.key;
    });
    try {
      final s = await Api.instance.addActivity(a.label, a.emoji);
      if (mounted && s.myActivities.isNotEmpty) setState(() => _mine = s.myActivities);
    } catch (_) {
      // nicht schlimm: beim Melden wird sie ohnehin gemerkt
    }
  }

  Future<void> _removeOwn(Activity a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('„{a}“ entfernen?', {'a': a.label})),
        content: Text(tr('Frühere Meldungen bleiben, wie sie sind.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Zurück'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Entfernen'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _mine = _mine.where((x) => x.key != a.key).toList();
      if (_activity == a.key) _activity = 'wandern';
    });
    try {
      await Api.instance.removeActivity(a.label);
    } catch (_) {}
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
      final own = _mine.where((a) => a.key == _activity).firstOrNull;
      final s = await Api.instance.startTrip(
        activity: own != null ? 'sonstiges' : _activity,
        custom: own,
        until: _until,
        startsAt: _later ? _start : null,
        title: _title.text.trim(),
        link: _link.text.trim(),
        note: _note.text.trim(),
        networks: _nets.toList(),
        locEvery: _locEvery,
        companions: _with.where((id) => _people.any((m) => m.id == id)).toList(),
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

  /// Leute aus den gewählten Netzwerken (ohne mich und ohne Mama), je einmal.
  List<NetMember> get _people {
    final seen = <String>{};
    return [
      for (final n in _details.where((n) => _nets.contains(n.id)))
        for (final m in n.members)
          if (!m.me && m.kind != 'mama' && seen.add(m.id)) m,
    ];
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
              children: [
                for (final a in activities) _ActivityTile(a: a, selected: _activity == a.key, onTap: () => setState(() => _activity = a.key)),
                for (final a in _mine)
                  _ActivityTile(a: a, selected: _activity == a.key, onTap: () => setState(() => _activity = a.key), onLongPress: () => _removeOwn(a)),
                _ActivityTile(a: Activity('neu', tr('Eigenes …'), '➕', custom: true), selected: false, onTap: _addOwn),
              ],
            ),
          ),
          if (_mine.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(tr('Eigene lange drücken zum Entfernen.'), style: TextStyle(color: p.muted, fontSize: 13)),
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
                  for (final h in [1, 3, 6]) ...[
                    Expanded(
                      child: Pressable(
                        child: ActionChip(
                          label: SizedBox(width: double.infinity, child: Text(tr('+{h} Std', {'h': h}), textAlign: TextAlign.center)),
                          onPressed: () => setState(() => _until = _from.add(Duration(hours: h))),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  // Dauer frei wählen (Stunden und Minuten)
                  Expanded(
                    child: Pressable(
                      child: ActionChip(
                        avatar: const Icon(Icons.tune_rounded, size: 16),
                        label: Text(tr('Dauer'), textAlign: TextAlign.center),
                        onPressed: () async {
                          final d = await pickDuration(context, dur.isNegative ? const Duration(hours: 2) : dur);
                          if (d != null && mounted) setState(() => _until = _from.add(d));
                        },
                      ),
                    ),
                  ),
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
          if (_people.isNotEmpty) ...[
            SectionTitle(tr('Wer ist mit dabei? (optional)')),
            FadeSlideIn(
              index: i++,
              child: SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Z. B. die Wandergruppe. Alle, die dabei sind, können die Meldung beenden oder verlängern.'),
                      style: TextStyle(color: p.muted, fontSize: 13.5)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final m in _people)
                      FilterChip(
                        avatar: Avatar(m.name, size: 24),
                        label: Text(m.name),
                        selected: _with.contains(m.id),
                        onSelected: (v) => setState(() => v ? _with.add(m.id) : _with.remove(m.id)),
                      ),
                  ]),
                ]),
              ),
            ),
          ],
          SectionTitle(tr('Standort teilen')),
          FadeSlideIn(
            index: i++,
            child: SoftCard(child: LocModePicker(value: _locEvery, onChanged: (m) => setState(() => _locEvery = m))),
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
  final VoidCallback? onLongPress;
  const _ActivityTile({required this.a, required this.selected, required this.onTap, this.onLongPress});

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
            onLongPress: onLongPress,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedScale(
                scale: selected ? 1.18 : 1,
                duration: Motion.move,
                curve: Curves.easeOutBack,
                child: Text(a.emoji, style: const TextStyle(fontSize: 30)),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(a.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w600, fontSize: 14, color: selected ? p.brand : null)),
              ),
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
/// Beim Verlängern: +30 Min / +1 Std / +2 Std oder eigene Dauer bzw. „bis Uhrzeit“ ([deadline] = bisheriges Ende).
Future<(int, String)?> askReason(BuildContext context, {required bool extend, DateTime? deadline}) {
  final ctrl = TextEditingController();
  int minutes = 60;
  bool custom = false;
  String dur(int m) => m < 60 ? '$m Min' : (m % 60 == 0 ? tr('{h} Std', {'h': m ~/ 60}) : tr('{h} Std {m} Min', {'h': m ~/ 60, 'm': m % 60}));
  return showDialog<(int, String)>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        // ab dem späteren von „jetzt“ und bisherigem Ende (so rechnet auch der Server)
        final now = DateTime.now();
        final base = deadline != null && deadline.isAfter(now) ? deadline : now;
        final newEnd = base.add(Duration(minutes: minutes));
        return AlertDialog(
        title: Text(extend ? tr('Verlängern') : tr('Abbrechen')),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (extend) ...[
            // drei gleich breite Knöpfe in einer Zeile (früher brach „+2 Std“ um)
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                emptySelectionAllowed: true,
                segments: [
                  for (final m in [30, 60, 120])
                    ButtonSegment(value: m, label: Text(m < 60 ? '+$m Min' : tr('+{h} Std', {'h': m ~/ 60}), maxLines: 1, softWrap: false)),
                ],
                selected: custom ? <int>{} : {minutes},
                onSelectionChanged: (v) {
                  if (v.isNotEmpty) set(() {
                      minutes = v.first;
                      custom = false;
                    });
                },
              ),
            ),
            const SizedBox(height: 6),
            // eigene Zeit: Dauer oder Uhrzeit
            Row(children: [
              Expanded(
                child: TextButton.icon(
                  icon: const Icon(Icons.timelapse_rounded, size: 20),
                  label: Text(tr('Andere Dauer'), maxLines: 1, overflow: TextOverflow.ellipsis),
                  onPressed: () async {
                    final v = await pickDuration(d, Duration(minutes: minutes));
                    if (v != null) set(() {
                      minutes = v.inMinutes.clamp(5, 24 * 60);
                      custom = true;
                    });
                  },
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  icon: const Icon(Icons.schedule_rounded, size: 20),
                  label: Text(tr('Bis Uhrzeit'), maxLines: 1, overflow: TextOverflow.ellipsis),
                  onPressed: () async {
                    final t = await showTimePicker(context: d, initialTime: TimeOfDay.fromDateTime(newEnd));
                    if (t == null) return;
                    var end = DateTime(base.year, base.month, base.day, t.hour, t.minute);
                    if (!end.isAfter(base)) end = end.add(const Duration(days: 1)); // z. B. 1:00 = morgen früh
                    set(() {
                      minutes = end.difference(base).inMinutes.clamp(5, 24 * 60);
                      custom = true;
                    });
                  },
                ),
              ),
            ]),
            Text(tr('Neu: bis {t} ({d} länger)', {'t': DateFormat('HH:mm').format(newEnd), 'd': dur(minutes)}),
                style: TextStyle(color: Pal.of(d).muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: ctrl,
            autofocus: !extend,
            maxLength: 120,
            decoration: InputDecoration(
                labelText: tr('Grund'),
                hintText: extend ? tr('z. B. Hütte hat noch offen') : tr('z. B. Wetter schlägt um')),
          ),
        ])),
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
      );
      },
    ),
  );
}

/// Nur für die Bilder in tool/shots.
@visibleForTesting
class OwnActivitySheetForShots extends _OwnActivitySheet {
  const OwnActivitySheetForShots();
}

/// Eigene Aktivität anlegen: Name + Symbol.
class _OwnActivitySheet extends StatefulWidget {
  const _OwnActivitySheet();

  @override
  State<_OwnActivitySheet> createState() => _OwnActivitySheetState();
}

class _OwnActivitySheetState extends State<_OwnActivitySheet> {
  static const emojis = ['😌', '🧘', '😴', '🏠', '🚗', '🏊', '⛷️', '🎣', '⛪', '🏥', '🎉', '📍'];
  final _name = TextEditingController();
  String _emoji = emojis.first;

  void _done() {
    final n = _name.text.trim();
    if (n.isEmpty) return;
    Navigator.pop(context, Activity.own(n, _emoji));
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Eigene Aktivität'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(tr('Z. B. Ruhe, Auszeit oder Schlafen. Sie steht dann jedes Mal zur Auswahl.'), style: TextStyle(color: p.muted)),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _done(),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: tr('Was machst du?'), hintText: tr('z. B. Auszeit')),
        ),
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          for (final e in emojis)
            ChoiceChip(
              showCheckmark: false,
              label: Text(e, style: const TextStyle(fontSize: 22)),
              selected: _emoji == e,
              onSelected: (_) => setState(() => _emoji = e),
            ),
        ]),
        const SizedBox(height: 16),
        BrandButton(label: tr('Übernehmen'), icon: Icons.check_rounded, onPressed: _name.text.trim().isEmpty ? null : _done),
      ]),
    );
  }
}

/// Dauer frei wählen (Stunden und Minuten, in 5-Minuten-Schritten, bis 23:55).
Future<Duration?> pickDuration(BuildContext context, Duration initial) {
  var d = Duration(minutes: (initial.inMinutes.clamp(5, 23 * 60 + 55) ~/ 5) * 5);
  return showModalBottomSheet<Duration>(
    context: context,
    showDragHandle: true,
    builder: (s) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Wie lange?'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          SizedBox(
            height: 200,
            child: CupertinoTimerPicker(
              mode: CupertinoTimerPickerMode.hm,
              minuteInterval: 5,
              initialTimerDuration: d,
              onTimerDurationChanged: (v) => d = v,
            ),
          ),
          BrandButton(
            label: tr('Übernehmen'),
            icon: Icons.check_rounded,
            onPressed: () => Navigator.pop(s, d.inMinutes < 5 ? const Duration(minutes: 5) : d),
          ),
        ]),
      ),
    ),
  );
}
