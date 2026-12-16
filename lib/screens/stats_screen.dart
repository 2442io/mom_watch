import 'package:flutter/material.dart';

import '../services/api.dart';
import 'motion.dart';
import '../services/i18n.dart';
import 'help_screen.dart';
import 'steps_screen.dart';

/// Statistik: wie oft, wie lange, wie pünktlich – für die eigenen Netzwerke.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  static final _periods = {7: tr('7 Tage'), 30: tr('30 Tage'), 90: tr('3 Monate'), 365: tr('12 Monate')};
  int _days = 30;
  String? _net;
  Map<String, dynamic>? _s;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await Api.instance.stats(days: _days, network: _net);
      if (mounted) setState(() {
        _s = s;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  String _n(dynamic v) => v == null ? '–' : '$v'.replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final t = (s?['totals'] as Map?) ?? {};
    final nets = (s?['networks'] as List?) ?? [];
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Statistik')), actions: [
        IconButton(
          tooltip: tr('Schritte'),
          icon: const Icon(Icons.directions_walk_rounded),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StepsScreen())),
        ),
        const HelpButton(),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _ChipRow(children: [
              for (final e in _periods.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _days == e.key,
                  onSelected: (_) {
                    setState(() => _days = e.key);
                    _load();
                  },
                ),
            ]),
            if (nets.length > 1) ...[
              const SizedBox(height: 8),
              _ChipRow(children: [
                ChoiceChip(
                    label: Text(tr('Alle')),
                    selected: _net == null,
                    onSelected: (_) {
                      setState(() => _net = null);
                      _load();
                    }),
                for (final n in nets)
                  ChoiceChip(
                    label: Text('${n['name']}'),
                    selected: _net == n['id'],
                    onSelected: (_) {
                      setState(() => _net = n['id'] as String);
                      _load();
                    },
                  ),
              ]),
            ],
            const SizedBox(height: 12),
            if (_error != null) Card(child: ListTile(leading: const Icon(Icons.error_outline_rounded), title: Text(_error!))),
            if (s == null && _error == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
            if (s != null && (t['trips'] ?? 0) == 0)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(tr('In diesem Zeitraum gab es noch keine Unterwegs-Meldungen. Sobald jemand unterwegs war, siehst du hier, wie oft, wie lange und wie pünktlich.')),
                ),
              ),
            if (s != null && (t['trips'] ?? 0) > 0) ...[
              _Kpi(label: tr('Unterwegs-Meldungen'), value: '${t['trips']}', sub: tr('{h} Std. unterwegs', {'h': _n(t['hours'])}), hero: true),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: _Kpi(
                        label: tr('Pünktlich zurück'),
                        value: t['on_time_pct'] == null ? '–' : '${t['on_time_pct']} %',
                        meter: t['on_time_pct'] == null ? null : (t['on_time_pct'] as num) / 100)),
                const SizedBox(width: 10),
                Expanded(
                    child: _Kpi(
                        label: tr('Ø bis „Gesehen“'),
                        value: t['ack_minutes'] == null ? '–' : '${_n(t['ack_minutes'])} Min.',
                        sub: (t['unacked'] ?? 0) > 0 ? '${t['unacked']}× nicht gesehen' : tr('immer gesehen'))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: _Kpi(
                        label: tr('Alarme'),
                        value: '${(t['alarms'] ?? 0) + (t['sos'] ?? 0)}',
                        sub: '${t['sos']}× Notruf · ${t['cancelled']}× abgebrochen')),
                const SizedBox(width: 10),
                Expanded(child: _Kpi(label: tr('Verlängert'), value: '${t['extended']}', sub: tr('{n} Verlängerungen', {'n': t['extensions']}))),
              ]),
              _title(tr('Meldungen pro Woche')),
              _Columns(
                  items: [for (final w in (s['weeks'] as List)) ('${w['label']}'.replaceFirst('KW ', ''), (w['trips'] as num).toInt(), '${w['label']}')],
                  color: scheme.primary),
              _title(tr('Wer war unterwegs')),
              _Meters(items: [
                for (final p in (s['people'] as List))
                  (
                    p['me'] == true ? tr('Du') : '${p['name']}',
                    (p['trips'] as num).toInt(),
                    '${_n(p['hours'])} Std. · ${p['on_time_pct'] == null ? tr('noch offen') : '${p['on_time_pct']} % pünktlich'}'
                        '${(p['alarms'] ?? 0) > 0 ? ' · ${p['alarms']}× Alarm' : ''}'
                  )
              ], color: scheme.primary),
              _title(tr('Aktivitäten')),
              _Meters(items: [
                for (final a in (s['activities'] as List)) ('${a['emoji']} ${a['label']}', (a['trips'] as num).toInt(), null)
              ], color: scheme.primary),
              _title(tr('Wochentage')),
              _Columns(
                  items: [for (final d in (s['weekdays'] as List)) ('${d[0]}', (d[1] as num).toInt(), '${d[0]}')],
                  color: scheme.primary,
                  height: 120),
            ],
            if (s?['system'] is Map) ...[
              _title(tr('Betrieb (nur Verwaltung)')),
              Builder(builder: (_) {
                final y = s!['system'] as Map;
                return Column(children: [
                  Row(children: [
                    Expanded(
                        child: _Kpi(
                            label: tr('Benachrichtigungen'),
                            value: '${y['sent']}',
                            sub: y['delivered_pct'] == null ? tr('noch keine') : '${y['delivered_pct']} % zugestellt')),
                    const SizedBox(width: 10),
                    Expanded(child: _Kpi(label: tr('Über Push'), value: '${y['via_push']}', sub: tr('{n} über ntfy', {'n': y['via_ntfy']}))),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                        child: _Kpi(
                            label: tr('Handys'),
                            value: '${y['devices']}',
                            sub: '${y['devices_active_7d']} aktiv · ${y['devices_push']} mit Push')),
                    const SizedBox(width: 10),
                    Expanded(child: _Kpi(label: tr('Personen'), value: '${y['members']}', sub: tr('in {n} Netzwerken', {'n': y['networks']}))),
                  ]),
                ]);
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        child: Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      );
}

class _Kpi extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  final double? meter;
  final bool hero;
  const _Kpi({required this.label, required this.value, this.sub, this.meter, this.hero = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        RollingText(value,
            style: TextStyle(
                fontSize: hero ? 44 : 26, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
        if (sub != null) Text(sub!, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
        if (meter != null) ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: meter!.clamp(0, 1)),
              duration: Motion.move,
              curve: Motion.inOut,
              builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 8),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Säulen (eine Reihe, eine Farbe): Wert an der höchsten Säule, Rest per Antippen.
class _Columns extends StatefulWidget {
  final List<(String, int, String)> items;
  final Color color;
  final double height;
  const _Columns({required this.items, required this.color, this.height = 170});

  @override
  State<_Columns> createState() => _ColumnsState();
}

class _ColumnsState extends State<_Columns> {
  int? _sel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final max = widget.items.fold<int>(1, (m, e) => e.$2 > m ? e.$2 : m);
    return Column(children: [
      SizedBox(
        height: 22,
        child: AnimatedSwitcher(
          duration: Motion.pop,
          child: Text(
            _sel == null ? '' : '${widget.items[_sel!].$3}: ${widget.items[_sel!].$2}',
            key: ValueKey(_sel),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ),
      SizedBox(
        height: widget.height,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < widget.items.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _sel = _sel == i ? null : i),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (widget.items[i].$2 == max && max > 0)
                    Text('${widget.items[i].$2}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: widget.items[i].$2 / max),
                    duration: Motion.move,
                    curve: Motion.inOut,
                    builder: (_, v, _) => Container(
                      width: 22,
                      height: (widget.height - 40) * v + (widget.items[i].$2 > 0 ? 3 : 0),
                      decoration: BoxDecoration(
                        color: _sel == null || _sel == i ? widget.color : widget.color.withValues(alpha: .45),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ),
                  ),
                  Container(height: 1, color: scheme.outlineVariant),
                  const SizedBox(height: 4),
                  Text(widget.items[i].$1, style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                ]),
              ),
            ),
        ]),
      ),
    ]);
  }
}

/// Meter-Liste: Name, Balken, Zahl – darunter optional eine Zeile Details.
class _Meters extends StatelessWidget {
  final List<(String, int, String?)> items;
  final Color color;
  const _Meters({required this.items, required this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final max = items.fold<int>(1, (m, e) => e.$2 > m ? e.$2 : m);
    return Column(children: [
      for (final e in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SizedBox(
                  width: 110,
                  child: Text(e.$1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    height: 10,
                    color: scheme.surfaceContainerHighest,
                    alignment: Alignment.centerLeft,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: e.$2 / max),
                      duration: Motion.move,
                      curve: Motion.inOut,
                      builder: (_, v, _) => FractionallySizedBox(
                          widthFactor: v, child: Container(color: color)),
                    ),
                  ),
                ),
              ),
              SizedBox(
                  width: 36,
                  child: Text('${e.$2}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
            if (e.$3 != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(e.$3!, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
              ),
          ]),
        ),
    ]);
  }
}

/// Auswahl-Chips in einer Zeile, seitlich wischbar statt umzubrechen.
class _ChipRow extends StatelessWidget {
  final List<Widget> children;
  const _ChipRow({required this.children});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            children[i],
          ],
        ]),
      );
}
