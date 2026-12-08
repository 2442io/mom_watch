import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/i18n.dart';
import 'palette.dart';
import 'ui.dart';
import 'help_screen.dart';

/// Täglicher Check-in einrichten: für mich selbst und (als Gründer/Moderator) für andere, z. B. Mama.
class DailySettingsScreen extends StatefulWidget {
  final String? memberId; // direkt diese Person öffnen
  const DailySettingsScreen({super.key, this.memberId});

  @override
  State<DailySettingsScreen> createState() => _DailySettingsScreenState();
}

class _DailySettingsScreenState extends State<DailySettingsScreen> {
  List<Map<String, dynamic>>? _people;
  List<int> _repeats = const [1, 2, 3, 5, 10];
  List<int> _graces = const [10, 15, 20, 30, 45, 60, 90, 120];
  String? _error;
  bool _opened = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.instance.dailyPlans();
      _apply(r);
      if (!_opened && widget.memberId != null && mounted) {
        _opened = true;
        final p = _people!.where((p) => p['id'] == widget.memberId).firstOrNull;
        if (p != null) _edit(p);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _apply(Map<String, dynamic> r) {
    if (!mounted) return;
    setState(() {
      _people = [for (final p in (r['people'] as List?) ?? []) (p as Map).cast<String, dynamic>()];
      if (r['repeats'] is List) _repeats = [for (final v in r['repeats'] as List) (v as num).toInt()];
      if (r['graces'] is List) _graces = [for (final v in r['graces'] as List) (v as num).toInt()];
      _error = null;
    });
  }

  Future<void> _edit(Map<String, dynamic> person) async {
    final r = await Navigator.push<Map<String, dynamic>>(
        context, MaterialPageRoute(builder: (_) => DailyPlanEditor(person: person, repeats: _repeats, graces: _graces)));
    if (r != null) {
      _apply(r);
      if (mounted && r['msg'] is String) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(r['msg'] as String))));
    }
  }

  static String summary(Map<String, dynamic>? plan) {
    if (plan == null) return tr('nicht eingerichtet');
    final times = [for (final t in (plan['times'] as List?) ?? []) '$t'].join(', ');
    final days = '${plan['days'] ?? '1234567'}';
    final dayText = days == '1234567' ? tr('täglich') : dayNames(days);
    final paused = plan['paused_until'] is num && (plan['paused_until'] as num) * 1000 > DateTime.now().millisecondsSinceEpoch;
    if (plan['active'] == false) return tr('ausgeschaltet');
    return '$times · $dayText${paused ? ' · ${tr('pausiert')}' : ''}';
  }

  static String dayNames(String days) {
    final base = DateTime(2024, 1, 1); // Montag
    return [for (final d in days.split('')) DateFormat('E', I18n.locale).format(base.add(Duration(days: int.parse(d) - 1))).replaceAll('.', '')].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final people = _people;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Täglicher Check-in')), actions: const [HelpButton()]),
      body: people == null
          ? Center(child: _error != null ? Padding(padding: const EdgeInsets.all(24), child: Text(_error!)) : const CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                  child: Text(
                    tr('Zu festen Zeiten meldet die Person per Slider Grün (gut), Gelb (Problem) oder Rot (Alarm). Die Erinnerung läutet, bis ein Code kommt. Ohne Meldung erfährt es das Netzwerk.'),
                    style: TextStyle(color: p.muted, fontSize: 15),
                  ),
                ),
                SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (final (k, person) in people.indexed) ...[
                      if (k > 0) const Divider(indent: 72, endIndent: 18),
                      ListTile(
                        leading: Avatar(person['name'] as String? ?? '?', size: 42),
                        title: Text(person['me'] == true ? tr('Du') : '${person['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(summary(person['plan'] is Map ? (person['plan'] as Map).cast<String, dynamic>() : null)),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _edit(person),
                      ),
                    ],
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                  child: Text(tr('Für andere einrichten können Gründer und Moderatoren eines gemeinsamen Netzwerks. Die Person bekommt eine Nachricht.'),
                      style: TextStyle(color: p.muted, fontSize: 13.5)),
                ),
              ]),
            ),
    );
  }
}

/// Einstellungen einer Person: Zeiten, Tage, Erinnerung, Frist, „Gut“ melden, Netzwerke, Pause.
class DailyPlanEditor extends StatefulWidget {
  final Map<String, dynamic> person;
  final List<int> repeats;
  final List<int> graces;
  const DailyPlanEditor({super.key, required this.person, required this.repeats, required this.graces});

  @override
  State<DailyPlanEditor> createState() => _DailyPlanEditorState();
}

class _DailyPlanEditorState extends State<DailyPlanEditor> {
  late final bool _isNew;
  late bool _active;
  late List<String> _times;
  late Set<int> _days;
  late int _repeat;
  late int _grace;
  late bool _okPush;
  late Set<String> _nets;
  DateTime? _pausedUntil;
  bool _busy = false;

  List<Map<String, dynamic>> get _allNets => [for (final n in (widget.person['networks'] as List?) ?? []) (n as Map).cast<String, dynamic>()];

  @override
  void initState() {
    super.initState();
    final plan = widget.person['plan'] is Map ? (widget.person['plan'] as Map).cast<String, dynamic>() : null;
    _isNew = plan == null;
    _active = plan?['active'] != false;
    _times = plan == null ? ['09:00', '20:00'] : [for (final t in (plan['times'] as List?) ?? []) '$t'];
    _days = {for (final c in '${plan?['days'] ?? '1234567'}'.split('')) int.tryParse(c) ?? 0}..remove(0);
    _repeat = (plan?['repeat_min'] as num?)?.toInt() ?? 3;
    _grace = (plan?['grace_min'] as num?)?.toInt() ?? 30;
    _okPush = plan?['ok_push'] == true;
    final sel = [for (final n in (plan?['networks'] as List?) ?? []) '$n'];
    _nets = sel.isEmpty ? {for (final n in _allNets) '${n['id']}'} : sel.toSet();
    final pu = plan?['paused_until'];
    _pausedUntil = pu is num && pu * 1000 > DateTime.now().millisecondsSinceEpoch ? DateTime.fromMillisecondsSinceEpoch(pu.toInt() * 1000) : null;
  }

  Future<void> _addTime() async {
    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 12, minute: 0));
    if (t == null) return;
    final s = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    setState(() => _times = ({..._times, s}.toList()..sort()));
  }

  Future<void> _pause() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: _pausedUntil ?? now.add(const Duration(days: 7)),
      helpText: tr('Pausieren bis (einschließlich)'),
    );
    if (d != null) setState(() => _pausedUntil = DateTime(d.year, d.month, d.day).add(const Duration(days: 1)));
  }

  Future<void> _save({bool delete = false}) async {
    if (!delete && _times.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Bitte mindestens eine Uhrzeit wählen.'))));
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await Api.instance.saveDailyPlan(
        '${widget.person['id']}',
        delete
            ? {'delete': true}
            : {
                'times': _times,
                'days': (_days.toList()..sort()).join(),
                'repeat_min': _repeat,
                'grace_min': _grace,
                'ok_push': _okPush,
                'active': _active,
                'paused_until': _pausedUntil == null ? 0 : _pausedUntil!.millisecondsSinceEpoch ~/ 1000,
                'networks': _nets.toList(),
              },
      );
      Api.instance.state().then((_) {}, onError: (_) {}); // Übersicht und Wecker auffrischen
      if (mounted) Navigator.pop(context, r);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final name = widget.person['me'] == true ? tr('dich') : '${widget.person['name']}';
    final base = DateTime(2024, 1, 1);
    Widget row(String label, Widget trailing) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [Expanded(child: Text(label, style: const TextStyle(fontSize: 16))), trailing]),
        );
    return Scaffold(
      appBar: AppBar(title: Text(tr('Check-in für {name}', {'name': name}))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 120), children: [
        SoftCard(
          padding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
          child: Column(children: [
            row(tr('Aktiv'), Switch(value: _active, onChanged: (v) => setState(() => _active = v))),
            const Divider(),
            for (final t in _times) ...[
              Row(children: [
                Expanded(child: Text(t, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -.5))),
                IconButton(
                  tooltip: tr('Entfernen'),
                  onPressed: _times.length > 1 ? () => setState(() => _times.remove(t)) : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
              ]),
              const Divider(),
            ],
            if (_times.length < 6)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.add_rounded, color: p.brand),
                title: Text(tr('Zeit hinzufügen'), style: TextStyle(color: p.brand, fontWeight: FontWeight.w700)),
                onTap: _addTime,
              ),
          ]),
        ),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Tage'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  showCheckmark: false,
                  label: Text(DateFormat('E', I18n.locale).format(base.add(Duration(days: d - 1))).replaceAll('.', '')),
                  selected: _days.contains(d),
                  onSelected: (on) => setState(() {
                    on ? _days.add(d) : _days.remove(d);
                    if (_days.isEmpty) _days.add(d);
                  }),
                ),
            ]),
          ]),
        ),
        SoftCard(
          padding: const EdgeInsets.fromLTRB(18, 6, 10, 6),
          child: Column(children: [
            row(
              tr('Erinnerung wiederholen'),
              DropdownButton<int>(
                value: widget.repeats.contains(_repeat) ? _repeat : widget.repeats.first,
                underline: const SizedBox(),
                items: [for (final v in widget.repeats) DropdownMenuItem(value: v, child: Text(tr('alle {n} Min.', {'n': v})))],
                onChanged: (v) => setState(() => _repeat = v ?? _repeat),
              ),
            ),
            row(
              tr('Netzwerk informieren nach'),
              DropdownButton<int>(
                value: widget.graces.contains(_grace) ? _grace : widget.graces.first,
                underline: const SizedBox(),
                items: [for (final v in widget.graces) DropdownMenuItem(value: v, child: Text(tr('{n} Min.', {'n': v})))],
                onChanged: (v) => setState(() => _grace = v ?? _grace),
              ),
            ),
            row(tr('„Gut“ als Push an andere'), Switch(value: _okPush, onChanged: (v) => setState(() => _okPush = v))),
            row(
              tr('Pausieren (Urlaub, Spital …)'),
              TextButton(
                onPressed: _pausedUntil == null ? _pause : () => setState(() => _pausedUntil = null),
                child: Text(_pausedUntil == null
                    ? tr('bis …')
                    : tr('bis {date} ✕', {'date': DateFormat('d.M.').format(_pausedUntil!.subtract(const Duration(days: 1)))})),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
          child: Text(tr('Ohne Meldung: nach {n} Min. „noch nicht gemeldet“, nach {m} Min. Alarm.', {'n': _grace, 'm': _grace * 2}),
              style: TextStyle(color: p.muted, fontSize: 13.5)),
        ),
        if (_allNets.length > 1) ...[
          SectionTitle(tr('Wer wird informiert?')),
          SoftCard(
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in _allNets)
                FilterChip(
                  label: Text('${n['name']}'),
                  selected: _nets.contains('${n['id']}'),
                  onSelected: (on) => setState(() {
                    on ? _nets.add('${n['id']}') : _nets.remove('${n['id']}');
                    if (_nets.isEmpty) _nets.add('${n['id']}');
                  }),
                ),
            ]),
          ),
        ],
        if (!_isNew)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Center(
              child: TextButton.icon(
                onPressed: _busy ? null : () => _save(delete: true),
                icon: Icon(Icons.delete_outline_rounded, color: p.danger),
                label: Text(tr('Check-in entfernen'), style: TextStyle(color: p.danger)),
              ),
            ),
          ),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: BrandButton(label: tr('Speichern'), icon: Icons.check_rounded, busy: _busy, height: 58, onPressed: () => _save()),
      ),
    );
  }
}
