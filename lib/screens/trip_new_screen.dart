import 'package:flutter/cupertino.dart' show CupertinoTimerPicker, CupertinoTimerPickerMode;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  /// Zuletzt gemeldete Aktivitäten (neueste zuerst); sie stehen in ihrer Reihe vorne.
  List<String> _recent = const [];
  /// Aufgeklappte Zeilen unter „Wer & wie“
  final _open = <String>{};
  static const _recentKey = 'trip_recent';
  static const _locKey = 'trip_loc_every';

  void _toggle(String k) => setState(() => _open.contains(k) ? _open.remove(k) : _open.add(k));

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
    // Zuletzt genutzte Aktivität vorauswählen, Standort-Einstellung wie beim letzten Mal
    SharedPreferences.getInstance().then((sp) {
      if (!mounted) return;
      final r = sp.getStringList(_recentKey) ?? const [];
      final known = {...activities.map((a) => a.key), ..._mine.map((a) => a.key)};
      setState(() {
        _recent = r.where(known.contains).toList();
        if (_recent.isNotEmpty) _activity = _recent.first;
        _locEvery = sp.getInt(_locKey) ?? _locEvery;
      });
    }, onError: (_) {});
  }

  Future<void> _remember() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setStringList(_recentKey, [_activity, ..._recent.where((k) => k != _activity)].take(8).toList());
      await sp.setInt(_locKey, _locEvery);
    } catch (_) {}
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
      setState(() => _open.add('nets'));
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
      await _remember();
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

  /// Aktivitäten einer Reihe; zuletzt genutzte stehen vorne.
  List<Activity> _row(List<String> keys, {bool own = false}) {
    final list = [
      for (final k in keys) activityByKey(k),
      if (own) ..._mine,
    ];
    int rank(Activity a) {
      final r = _recent.indexOf(a.key);
      return r < 0 ? 1000 : r;
    }
    final order = {for (final (i, a) in list.indexed) a.key: i};
    list.sort((a, b) {
      final c = rank(a).compareTo(rank(b));
      return c != 0 ? c : order[a.key]!.compareTo(order[b.key]!);
    });
    return list;
  }

  String get _netSummary {
    final on = widget.networks.where((n) => _nets.contains(n.id)).toList();
    if (on.isEmpty) return tr('Noch kein Netzwerk gewählt');
    final seen = <String>{};
    for (final n in _details.where((n) => _nets.contains(n.id))) {
      for (final m in n.members) {
        if (!m.me) seen.add(m.id);
      }
    }
    final people = _details.isEmpty ? on.fold<int>(0, (s, n) => s + n.size - 1) : seen.length;
    final who = people == 1 ? tr('1 Person') : tr('{n} Personen', {'n': people});
    if (on.length == widget.networks.length && on.length > 1) return '${tr('Alle {n} Netzwerke', {'n': on.length})} · $who';
    return '${on.map((n) => n.name).join(', ')} · $who';
  }

  String get _withSummary {
    final names = _people.where((m) => _with.contains(m.id)).map((m) => m.name).toList();
    return names.isEmpty ? tr('Nur ich') : names.join(', ');
  }

  String get _detailSummary {
    final parts = [
      if (_title.text.trim().isNotEmpty) _title.text.trim(),
      if (_link.text.trim().isNotEmpty) tr('Link'),
      if (_note.text.trim().isNotEmpty) tr('Notiz'),
    ];
    return parts.isEmpty ? tr('Titel, Link zur Tour, Notiz') : parts.join(' · ');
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
    final mine = _mine.map((a) => a.key).toSet();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Ich bin unterwegs')), actions: const [HelpButton()]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: BrandButton(label: tr('Melden'), icon: Icons.send_rounded, busy: _busy, onPressed: _submit),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            child: Text(tr('Dein Netzwerk bekommt eine Meldung. 15 Minuten vor Ende erinnern wir dich.'), style: TextStyle(color: p.muted)),
          ),
          // Was? – drei wischbare Reihen
          for (final (k, (label, keys)) in activityGroups.indexed)
            FadeSlideIn(
              index: i++,
              child: _ActivityRow(
                title: tr(label),
                first: k == 0,
                hint: k == activityGroups.length - 1 && _mine.isNotEmpty ? tr('Lange drücken: entfernen') : null,
                children: [
                  for (final a in _row(keys, own: k == activityGroups.length - 1))
                    _ActivityTile(
                      a: a,
                      selected: _activity == a.key,
                      onTap: () => setState(() => _activity = a.key),
                      onLongPress: mine.contains(a.key) ? () => _removeOwn(a) : null,
                    ),
                  if (k == activityGroups.length - 1)
                    _ActivityTile(a: Activity('neu', tr('Eigenes …'), '➕', custom: true), selected: false, onTap: _addOwn),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SectionTitle(tr('Wann?')),
              FadeSlideIn(
                index: i++,
                child: SoftCard(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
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
                      label: '${tr('Zurück spätestens')} · $durText',
                      value: '${f.format(_until)}, ${hm.format(_until)}',
                      big: true,
                      onTap: () async {
                        final d = await _pick(_until);
                        if (d != null) setState(() => _until = d);
                      },
                    ),
                    Row(children: [
                      for (final h in [1, 3, 6]) ...[
                        Expanded(
                          child: _QuickChip(
                            label: tr('+{h} Std', {'h': h}),
                            onTap: () => setState(() => _until = _from.add(Duration(hours: h))),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      // Dauer frei wählen (Stunden und Minuten)
                      Expanded(
                        child: _QuickChip(
                          icon: Icons.tune_rounded,
                          label: tr('Dauer'),
                          onTap: () async {
                            final d = await pickDuration(context, dur.isNegative ? const Duration(hours: 2) : dur);
                            if (d != null && mounted) setState(() => _until = _from.add(d));
                          },
                        ),
                      ),
                    ]),
                  ]),
                ),
              ),
              SectionTitle(tr('Wer & wie')),
              FadeSlideIn(
                index: i++,
                child: SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    _Fold(
                      icon: Icons.groups_rounded,
                      title: tr('Wer soll es wissen?'),
                      summary: _netSummary,
                      warn: _nets.isEmpty,
                      open: _open.contains('nets'),
                      onToggle: () => _toggle('nets'),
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
                    if (_people.isNotEmpty) ...[
                      const Divider(indent: 70, endIndent: 18),
                      _Fold(
                        icon: Icons.hiking_rounded,
                        title: tr('Wer ist mit dabei?'),
                        summary: _withSummary,
                        open: _open.contains('with'),
                        onToggle: () => _toggle('with'),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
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
                    const Divider(indent: 70, endIndent: 18),
                    _Fold(
                      icon: _locEvery < 0 ? Icons.location_off_rounded : Icons.my_location_rounded,
                      title: tr('Standort teilen'),
                      summary: locModeLabel(_locEvery),
                      open: _open.contains('loc'),
                      onToggle: () => _toggle('loc'),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                        child: LocModePicker(value: _locEvery, onChanged: (m) => setState(() => _locEvery = m)),
                      ),
                    ),
                    const Divider(indent: 70, endIndent: 18),
                    _Fold(
                      icon: Icons.notes_rounded,
                      title: tr('Details (optional)'),
                      summary: _detailSummary,
                      open: _open.contains('details'),
                      onToggle: () => _toggle('details'),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                        child: Column(children: [
                          TextField(
                              controller: _title,
                              maxLength: 80,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.title_rounded),
                                  labelText: tr('Titel (optional)'),
                                  hintText: tr('z. B. Hochschwab über die Häuselalm'))),
                          TextField(
                              controller: _link,
                              keyboardType: TextInputType.url,
                              maxLength: 500,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.link_rounded), labelText: tr('Link zur Tour (optional)'), hintText: 'https://…')),
                          TextField(
                              controller: _note,
                              maxLines: 2,
                              maxLength: 300,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.notes_rounded),
                                  labelText: tr('Notiz (optional)'),
                                  hintText: tr('Route, Begleitung, Auto-Kennzeichen …'))),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// Eine Reihe Aktivitäten, seitlich wischbar. Die nächste Kachel schaut am Rand heraus,
/// damit man sieht, dass es weitergeht.
class _ActivityRow extends StatelessWidget {
  final String title;
  final bool first;
  final String? hint;
  final List<Widget> children;
  const _ActivityRow({required this.title, required this.children, this.first = false, this.hint});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(22, first ? 18 : 10, 22, 6),
        child: Row(children: [
          Text(title.toUpperCase(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: p.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: hint == null
                ? const SizedBox()
                : Text(hint!, maxLines: 1, textAlign: TextAlign.end, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 11.5)),
          ),
        ]),
      ),
      SizedBox(
        height: 84,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          clipBehavior: Clip.none,
          itemCount: children.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, k) => SizedBox(width: 82, child: children[k]),
        ),
      ),
    ]);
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
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? p.brand : p.line, width: selected ? 2 : 1),
          boxShadow: selected ? null : p.shadow(context, lift: .4),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            onLongPress: onLongPress,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedScale(
                scale: selected ? 1.15 : 1,
                duration: Motion.move,
                curve: Curves.easeOutBack,
                child: Text(a.emoji, style: const TextStyle(fontSize: 26)),
              ),
              const SizedBox(height: 5),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                // lange Namen („Gassi gehen“) werden etwas kleiner statt abgeschnitten
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(a.label,
                      maxLines: 1,
                      style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w600, fontSize: 12.5, color: selected ? p.brand : null)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Schnellwahl der Dauer: gleich breite, flache Knöpfe (der Text schrumpft, statt abgeschnitten zu werden).
class _QuickChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  const _QuickChip({required this.label, required this.onTap, this.icon});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Pressable(
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.line)),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            height: 38,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (icon != null) ...[Icon(icon, size: 16), const SizedBox(width: 4)],
                    Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Einklappbare Zeile: zu sieht man nur die Zusammenfassung, offen die ganze Auswahl.
class _Fold extends StatelessWidget {
  final IconData icon;
  final String title;
  final String summary;
  final bool open;
  final bool warn;
  final VoidCallback onToggle;
  final Widget child;
  const _Fold({
    required this.icon,
    required this.title,
    required this.summary,
    required this.open,
    required this.onToggle,
    required this.child,
    this.warn = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Column(children: [
      InkWell(
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: warn ? p.dangerSoft : p.okSoft, borderRadius: BorderRadius.circular(13)),
              child: Icon(icon, color: warn ? p.danger : p.brand, size: 21),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(color: p.muted, fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 1),
                Text(summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: warn ? p.danger : null)),
              ]),
            ),
            AnimatedRotation(
              turns: open ? .5 : 0,
              duration: Motion.move,
              curve: Motion.out,
              child: Icon(Icons.expand_more_rounded, color: p.muted),
            ),
          ]),
        ),
      ),
      AnimatedSize(
        duration: Motion.move,
        curve: Motion.out,
        alignment: Alignment.topCenter,
        child: open ? child : const SizedBox(width: double.infinity),
      ),
    ]);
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
            Wrap(alignment: WrapAlignment.center, children: [
              TextButton.icon(
                  icon: const Icon(Icons.timelapse_rounded, size: 20),
                  label: Text(tr('Andere Dauer')),
                  onPressed: () async {
                    final v = await pickDuration(d, Duration(minutes: minutes));
                    if (v != null) set(() {
                      minutes = v.inMinutes.clamp(5, 24 * 60);
                      custom = true;
                    });
                  },
                ),
              TextButton.icon(
                  icon: const Icon(Icons.schedule_rounded, size: 20),
                  label: Text(tr('Bis Uhrzeit')),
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
  static const emojis = ['😌', '🧘', '😴', '🏠', '🎣', '🏥', '🎉', '🎭', '🎶', '🃏', '🧶', '⛺', '📍'];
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
