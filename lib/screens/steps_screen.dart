import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/battery_service.dart' show reportBattery;
import '../services/i18n.dart';
import '../services/models.dart';
import '../services/steps.dart';
import 'help_screen.dart';
import 'history_screen.dart' show isoWeek;
import 'motion.dart';
import 'palette.dart';
import 'ui.dart';

/// 4.210 (de) bzw. 4,210 (en)
String stepsFmt(int n) => NumberFormat.decimalPattern(I18n.locale).format(n);

/// Schritte pro Person und Netzwerk: Tag, Woche, Monat, Jahr – mit Balken und Rangliste.
class StepsScreen extends StatefulWidget {
  /// Für Bildschirmfotos: fester Inhalt statt Server.
  final StepStats? preview;
  const StepsScreen({super.key, this.preview});

  @override
  State<StepsScreen> createState() => _StepsScreenState();
}

class _StepsScreenState extends State<StepsScreen> {
  String _period = 'week';
  int _offset = 0;
  String _scope = '';
  String? _person; // Balken dieser Person; null = alle zusammen bzw. ich
  StepStats? _s;
  String? _error;
  bool _busy = false;
  StepStatus? _own;
  int _seq = 0; // nur die Antwort auf die letzte Anfrage zählt
  String _shown = ''; // Zeitraum/Netzwerk, zu dem [_s] gehört

  String get _want => '$_period|$_offset|$_scope';

  /// Die angezeigten Zahlen gehören (noch) zu einem anderen Zeitraum, z. B. kurz nach „Woche“ → „Monat“.
  bool get _stale => _s != null && widget.preview == null && _shown != _want;

  @override
  void initState() {
    super.initState();
    _s = widget.preview;
    if (widget.preview != null) {
      _period = widget.preview!.period;
      _offset = widget.preview!.offset;
    } else {
      _load(report: true);
    }
    Steps.status().then((s) {
      if (mounted) setState(() => _own = s);
    });
  }

  /// [report]: vorher die eigenen Schritte melden, damit „heute“ zur Übersicht passt (sonst bis zu 30 Min. alt).
  Future<void> _load({bool report = false}) async {
    if (widget.preview != null) return;
    final seq = ++_seq;
    final want = _want;
    setState(() => _busy = true);
    try {
      if (report) {
        try {
          await reportBattery(force: true).timeout(const Duration(seconds: 6));
        } catch (_) {}
      }
      final s = await Api.instance.stepStats(period: _period, offset: _offset, scope: _scope);
      // Eine ältere Anfrage (anderer Zeitraum), die später ankommt, darf die neue nicht überschreiben.
      if (!mounted || seq != _seq) return;
      setState(() {
        _s = s;
        _shown = want;
        _error = null;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = '$e');
    } finally {
      if (mounted && seq == _seq) setState(() => _busy = false);
    }
  }

  void _set({String? period, int? offset, String? scope}) {
    setState(() {
      if (period != null && period != _period) {
        _period = period;
        _offset = 0;
      }
      if (offset != null) _offset = offset.clamp(0, 400);
      if (scope != null) {
        _scope = scope;
        _person = null;
      }
    });
    _load();
  }

  /// „Diese Woche“, „KW 49 · 30.11.–6.12.“, „Dezember 2026“, „Heute“ …
  String _label(StepStats s) {
    final d = DateFormat('d.M.', I18n.locale);
    switch (s.period) {
      case 'day':
        if (s.offset == 0) return tr('Heute');
        if (s.offset == 1) return tr('Gestern');
        return DateFormat('EEEE, d.M.y', I18n.locale).format(s.from);
      case 'week':
        final r = '${d.format(s.from)}–${d.format(s.to.subtract(const Duration(days: 1)))}';
        if (s.offset == 0) return tr('Diese Woche · {r}', {'r': r});
        if (s.offset == 1) return tr('Letzte Woche · {r}', {'r': r});
        return tr('KW {w} · {r}', {'w': isoWeek(s.from), 'r': r});
      case 'month':
        return DateFormat('MMMM y', I18n.locale).format(s.from);
      default:
        return '${s.from.year}';
    }
  }

  String _bucketLabel(String period, DateTime b, int i, int n) {
    switch (period) {
      case 'week':
        return DateFormat('E', I18n.locale).format(b).substring(0, 2);
      case 'month':
        return b.day == 1 || b.day % 5 == 0 ? '${b.day}' : '';
      case 'year':
        return DateFormat('MMM', I18n.locale).format(b).substring(0, 1);
      default:
        return '';
    }
  }

  String _bucketLong(String period, DateTime b) => period == 'year'
      ? DateFormat('MMMM', I18n.locale).format(b)
      : DateFormat('E d.M.', I18n.locale).format(b);

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final s = _s;
    final me = s?.people.where((x) => x.me).firstOrNull;
    final sel = _person == null ? null : s?.people.where((x) => x.id == _person).firstOrNull;
    final series = sel?.series ?? s?.sum ?? const <int>[];
    final counting = s?.people.where((x) => x.counts).toList() ?? const <StepPerson>[];
    final quiet = s?.people.where((x) => !x.counts).toList() ?? const <StepPerson>[];
    final maxTotal = counting.fold<int>(1, (m, x) => x.total > m ? x.total : m);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Schritte')), actions: const [HelpButton()]),
      body: RefreshIndicator(
        onRefresh: () => _load(report: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'day', label: Text(tr('Tag'))),
                ButtonSegment(value: 'week', label: Text(tr('Woche'))),
                ButtonSegment(value: 'month', label: Text(tr('Monat'))),
                ButtonSegment(value: 'year', label: Text(tr('Jahr'))),
              ],
              selected: {_period},
              showSelectedIcon: false,
              onSelectionChanged: (v) => _set(period: v.first),
            ),
            if ((s?.networks.length ?? 0) > 1) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(children: [
                  ChoiceChip(label: Text(tr('Alle Netzwerke')), selected: _scope == '', onSelected: (_) => _set(scope: '')),
                  for (final n in s!.networks) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(label: Text(n.$2), selected: _scope == n.$1, onSelected: (_) => _set(scope: n.$1)),
                  ],
                ]),
              ),
            ],
            const SizedBox(height: 8),
            Row(children: [
              IconButton(
                tooltip: tr('Davor'),
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: _busy ? null : () => _set(offset: _offset + 1),
              ),
              Expanded(
                child: Text(s == null ? '' : _label(s),
                    textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ),
              IconButton(
                tooltip: tr('Danach'),
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: _busy || _offset == 0 ? null : () => _set(offset: _offset - 1),
              ),
            ]),
            if (_own != null && _own!.available && !_own!.ready)
              SoftCard(
                tint: p.warnSoft,
                child: Row(children: [
                  Icon(Icons.directions_walk_rounded, color: p.warn),
                  const SizedBox(width: 12),
                  Expanded(child: Text(_own!.enabled
                      ? tr('Dieses Handy zählt noch keine Schritte. Dafür braucht Mom Watch die Freigabe „Körperliche Aktivität“.')
                      : tr('Schritte zählen ist auf diesem Handy ausgeschaltet (Einstellungen › Schritte).'))),
                  if (_own!.enabled)
                    TextButton(
                      onPressed: () async {
                        await Steps.request();
                        final st = await Steps.status();
                        if (mounted) setState(() => _own = st);
                      },
                      child: Text(tr('Erlauben')),
                    ),
                ]),
              ),
            if (_error != null) SoftCard(tint: p.warnSoft, child: Text(_error!)),
            if (s == null && _error == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
            if (s != null) ...[
              // Bis die Zahlen zum neuen Zeitraum da sind: alte blass, keine Balken (sonst landen z. B. die
              // 7 Wochen-Balken kurz auf dem 1.–7. des Monats und verschwinden dann wieder).
              AnimatedOpacity(
                opacity: _stale ? .45 : 1,
                duration: Motion.pop,
                child: _Hero(stats: s, me: me, label: _label(s)),
              ),
              if (s.period != 'day' && counting.isNotEmpty) ...[
                SectionTitle(sel == null ? (counting.length > 1 ? tr('Alle zusammen') : tr('Verlauf')) : (sel.me ? tr('Du') : sel.name),
                    trailing: sel == null
                        ? null
                        : TextButton(onPressed: () => setState(() => _person = null), child: Text(tr('Alle zusammen')))),
                SoftCard(
                  child: _stale
                      ? const SizedBox(height: 150.0 + 32 + 22, child: Center(child: CircularProgressIndicator()))
                      : _Bars(
                    key: ValueKey('$_shown|$_person'),
                    values: series,
                    labels: [for (final (i, b) in s.buckets.indexed) _bucketLabel(s.period, b, i, s.buckets.length)],
                    longLabels: [for (final b in s.buckets) _bucketLong(s.period, b)],
                    color: p.brand,
                    highlight: s.offset == 0 ? _todayIndex(s) : null,
                  ),
                ),
              ],
              SectionTitle(s.period == 'day' ? tr('Wer ist wie viel gegangen') : tr('Rangliste')),
              if (counting.isEmpty)
                EmptyState(
                  emoji: '👣',
                  title: tr('Noch keine Schritte'),
                  text: tr('Schritte zählt die Android-App nur auf Touren („Ich bin unterwegs“). Sobald jemand damit unterwegs ist, erscheint es hier.'),
                )
              else
                SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(children: [
                    for (final (k, x) in counting.indexed) ...[
                      if (k > 0) const Divider(indent: 16, endIndent: 16),
                      _PersonRow(
                        rank: k + 1,
                        person: x,
                        period: s.period,
                        max: maxTotal,
                        selected: _person == x.id,
                        onTap: s.period == 'day' ? null : () => setState(() => _person = _person == x.id ? null : x.id),
                      ),
                    ],
                  ]),
                ),
              if (quiet.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 12, 6, 0),
                  child: Text(
                    tr('Ohne Schritte: {names}. Am iPhone, im Browser und ohne Freigabe „Körperliche Aktivität“ zählt Mom Watch keine Schritte.',
                        {'names': quiet.map((x) => x.me ? tr('du') : x.name).join(', ')}),
                    style: TextStyle(color: p.muted, fontSize: 13.5),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  int? _todayIndex(StepStats s) {
    final n = DateTime.now();
    for (final (i, b) in s.buckets.indexed) {
      if (s.period == 'year' ? (b.year == n.year && b.month == n.month) : (b.year == n.year && b.month == n.month && b.day == n.day)) return i;
    }
    return null;
  }
}

/// Große Zahl: eigene Schritte im Zeitraum (oder Summe aller, wenn ich nicht zähle).
class _Hero extends StatelessWidget {
  final StepStats stats;
  final StepPerson? me;
  final String label;
  const _Hero({required this.stats, required this.me, required this.label});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final mine = me != null && me!.counts;
    final total = mine ? me!.total : stats.total;
    final lines = <String>[];
    if (mine && stats.period == 'day') {
      final a = me!.avg7;
      if (a != null && a > 0) {
        final diff = ((total - a) * 100 / a).round();
        lines.add(tr('Ø der 7 Tage davor: {n}', {'n': stepsFmt(a)}) + (diff == 0 ? '' : ' (${diff > 0 ? '+' : ''}$diff %)'));
      }
    } else if (mine && me!.days > 0) {
      lines.add(tr('Ø {n} pro Tag', {'n': stepsFmt(me!.avg)}));
      if (me!.bestDay != null) {
        lines.add(tr('Bester Tag: {d} mit {n}', {'d': DateFormat('E d.M.', I18n.locale).format(me!.bestDay!), 'n': stepsFmt(me!.best)}));
      }
    }
    if (!mine && stats.people.length > 1) lines.add(tr('alle zusammen'));
    // ungefähre Strecke: 0,7 m pro Schritt
    final km = total * 0.7 / 1000;
    return SoftCard(
      gradient: LinearGradient(colors: [p.brand, p.brand2], begin: Alignment.topLeft, end: Alignment.bottomRight),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(mine ? tr('Deine Schritte') : tr('Schritte'), style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white70)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: RollingText(stepsFmt(total),
                    style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w800, color: Colors.white, fontFeatures: [FontFeature.tabularFigures()])),
              ),
              Text(tr('ca. {km} km', {'km': NumberFormat('0.0', I18n.locale).format(km)}), style: const TextStyle(color: Colors.white70)),
              for (final l in lines) Padding(padding: const EdgeInsets.only(top: 2), child: Text(l, style: const TextStyle(color: Colors.white))),
            ]),
          ),
          const Text('👣', style: TextStyle(fontSize: 46)),
        ]),
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  final int rank;
  final StepPerson person;
  final String period;
  final int max;
  final bool selected;
  final VoidCallback? onTap;
  const _PersonRow({required this.rank, required this.person, required this.period, required this.max, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final x = person;
    final sub = period == 'day'
        ? (x.avg7 != null && x.avg7! > 0 ? tr('Ø der 7 Tage davor: {n}', {'n': stepsFmt(x.avg7!)}) : '')
        : x.days == 0
            ? tr('keine Schritte in diesem Zeitraum')
            : tr('Ø {n} pro Tag', {'n': stepsFmt(x.avg)}) +
                (x.bestDay != null ? ' · ${tr('Bestwert {n}', {'n': stepsFmt(x.best)})}' : '');
    return InkWell(
      onTap: onTap,
      child: Container(
        color: selected ? p.okSoft : null,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(children: [
          SizedBox(
            width: 30,
            child: Text(rank <= 3 && x.total > 0 ? ['🥇', '🥈', '🥉'][rank - 1] : '$rank.', style: const TextStyle(fontSize: 18)),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(x.me ? tr('Du') : x.name,
                      overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ),
                Text(stepsFmt(x.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: Container(
                  height: 8,
                  color: p.line,
                  alignment: Alignment.centerLeft,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: x.total / max),
                    duration: Motion.move,
                    curve: Motion.inOut,
                    builder: (_, v, _) => FractionallySizedBox(widthFactor: v.clamp(0, 1), child: Container(color: x.me ? p.brand : p.ok)),
                  ),
                ),
              ),
              if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub, style: TextStyle(color: p.muted, fontSize: 13))),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Säulen für Tage bzw. Monate; Antippen zeigt den Wert.
class _Bars extends StatefulWidget {
  final List<int> values;
  final List<String> labels, longLabels;
  final Color color;
  final int? highlight;
  const _Bars({super.key, required this.values, required this.labels, required this.longLabels, required this.color, this.highlight});

  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends State<_Bars> {
  int? _sel;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final v = widget.values;
    final max = v.fold<int>(1, (m, e) => e > m ? e : m);
    final nonZero = v.where((e) => e > 0).toList();
    final avg = nonZero.isEmpty ? 0 : nonZero.reduce((a, b) => a + b) ~/ nonZero.length;
    const h = 150.0;
    final thin = v.length > 14;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 22,
        child: Text(
          _sel == null
              ? (avg > 0 ? tr('Ø {n} · antippen für Details', {'n': stepsFmt(avg)}) : '')
              : '${widget.longLabels[_sel!]}: ${stepsFmt(v[_sel!])}',
          style: TextStyle(fontWeight: FontWeight.w600, color: _sel == null ? p.muted : null),
        ),
      ),
      SizedBox(
        height: h + 32,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < v.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _sel = _sel == i ? null : i),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: v[i] / max),
                    duration: Motion.move,
                    curve: Motion.inOut,
                    builder: (_, f, _) => Container(
                      margin: EdgeInsets.symmetric(horizontal: thin ? 1 : 4),
                      height: h * f + (v[i] > 0 ? 3 : 0),
                      decoration: BoxDecoration(
                        color: (_sel == null || _sel == i ? widget.color : widget.color.withValues(alpha: .4))
                            .withValues(alpha: widget.highlight == i || _sel == i ? 1 : .78),
                        borderRadius: BorderRadius.vertical(top: Radius.circular(thin ? 2 : 6)),
                      ),
                    ),
                  ),
                  Container(height: 1, color: p.line),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 18,
                    child: Text(widget.labels[i],
                        textScaler: TextScaler.noScaling,
                        overflow: TextOverflow.visible,
                        softWrap: false,
                        style: TextStyle(
                            fontSize: 11,
                            color: widget.highlight == i ? p.brand : p.muted,
                            fontWeight: widget.highlight == i ? FontWeight.w800 : FontWeight.w500)),
                  ),
                ]),
              ),
            ),
        ]),
      ),
    ]);
  }
}

/// Kleine Karte für die Übersicht: eigene Schritte heute (nur Android mit Schrittzähler) → Schritte-Statistik.
class StepsTodayCard extends StatefulWidget {
  const StepsTodayCard({super.key});

  /// Für Bildschirmfotos.
  static int? debugToday;

  @override
  State<StepsTodayCard> createState() => _StepsTodayCardState();
}

class _StepsTodayCardState extends State<StepsTodayCard> {
  int? _today;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    if (StepsTodayCard.debugToday != null) {
      setState(() {
        _today = StepsTodayCard.debugToday;
        _show = true;
      });
      return;
    }
    final st = await Steps.status();
    if (!st.available) return; // kein Schrittzähler (oder kein Android): Schritte nur über Statistik
    // frisch vom Sensor lesen (das Buch allein kann bis zu 15 Min. alt sein)
    final b = st.ready ? (await Steps.sample() ?? await Steps.lastBook()) : null;
    if (mounted) setState(() {
      _show = true;
      _today = b?.today(DateTime.now());
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final t = _today;
    final p = Pal.of(context);
    return SoftCard(
      onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const StepsScreen()));
        _read();
      },
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.okSoft, borderRadius: BorderRadius.circular(14)),
          child: const Text('👣', style: TextStyle(fontSize: 22)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t == null ? tr('Schritte') : tr('{n} Schritte heute', {'n': stepsFmt(t)}),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text(tr('Woche, Monat, Jahr und dein Netzwerk ansehen'), style: TextStyle(color: p.muted, fontSize: 13.5)),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, color: p.muted),
      ]),
    );
  }
}

/// Akku und Schritte einer Tour als kleine Pillen (Verlauf, laufende Tour). Leer, wenn nichts bekannt ist.
class TripMeters extends StatelessWidget {
  final Checkin checkin;
  const TripMeters({super.key, required this.checkin});

  static bool has(Checkin c) => (c.batteryStart != null && c.batteryEnd != null) || c.steps != null;

  @override
  Widget build(BuildContext context) {
    final c = checkin;
    if (!has(c)) return const SizedBox.shrink();
    final p = Pal.of(context);
    final used = c.batteryUsed;
    return Wrap(spacing: 6, runSpacing: 4, children: [
      if (c.batteryStart != null && c.batteryEnd != null)
        _mini(
          p,
          Icons.battery_5_bar_rounded,
          c.batteryCharged
              ? tr('Akku {a} → {b} % (geladen)', {'a': c.batteryStart, 'b': c.batteryEnd})
              : tr('Akku −{n} %', {'n': used ?? 0}),
        ),
      if (c.steps != null) _mini(p, Icons.directions_walk_rounded, tr('{n} Schritte', {'n': stepsFmt(c.steps!)})),
    ]);
  }

  Widget _mini(Pal p, IconData icon, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: p.line.withValues(alpha: .6), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: p.muted),
          const SizedBox(width: 3),
          Text(text, style: TextStyle(fontSize: 12.5, color: p.ink, fontWeight: FontWeight.w600)),
        ]),
      );
}

/// Einstellungen: Schritte zählen an/aus, Freigabe „Körperliche Aktivität“ (nur Android mit Schrittzähler).
class StepsSettingsTile extends StatefulWidget {
  /// ohne eigene Karte (in einer Gruppe der Einstellungen)
  final bool plain;
  const StepsSettingsTile({super.key, this.plain = false});

  @override
  State<StepsSettingsTile> createState() => _StepsSettingsTileState();
}

class _StepsSettingsTileState extends State<StepsSettingsTile> {
  StepStatus? _st;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final s = await Steps.status();
    if (mounted) setState(() => _st = s);
  }

  @override
  Widget build(BuildContext context) {
    final s = _st;
    if (s == null || !s.available) return const SizedBox.shrink();
    final sub = !s.enabled
        ? tr('Aus. Touren zeigen dann keine Schritte, die Statistik bekommt nichts von diesem Handy.')
        : s.granted
            ? tr('Zählt nur, während du unterwegs bist (eigene Tour), sonst nie. Dein Netzwerk sieht Schritte pro Tour und pro Tag.')
            : tr('Braucht die Freigabe „Körperliche Aktivität“. Tippen zum Erlauben.');
    final tile = SwitchListTile(
        secondary: const Icon(Icons.directions_walk_rounded),
        title: Text(tr('Schritte zählen')),
        subtitle: Text(sub),
        value: s.enabled && s.granted,
        onChanged: (on) async {
          await Steps.setEnabled(on);
          if (on) await Steps.request();
          await _read();
        },
      );
    return widget.plain ? Column(children: [Divider(height: 1, indent: 56, endIndent: 16, color: Pal.of(context).line), tile]) : Card(child: tile);
  }
}
