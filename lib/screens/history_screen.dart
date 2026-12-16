import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/i18n.dart';
import '../services/models.dart';
import 'help_screen.dart';
import 'steps_screen.dart' show TripMeters;
import 'palette.dart';
import 'trip_map.dart' show openTripMap;
import 'ui.dart';

/// Verlauf: Touren nach Woche, Monat oder Jahr zusammengefasst, ältere Zeiträume werden beim Scrollen nachgeladen.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _group = 'week';
  final List<HistoryPeriod> _periods = [];
  int _next = 0;
  bool _more = true;
  bool _busy = false;
  String? _error;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _switch(String g) {
    if (g == _group) return;
    setState(() {
      _group = g;
      _periods.clear();
      _next = 0;
      _more = true;
      _error = null;
    });
    _load();
  }

  Future<void> _load() async {
    if (_busy || !_more) return;
    final group = _group;
    setState(() => _busy = true);
    try {
      final page = await Api.instance.history(group: group, page: _next);
      if (!mounted || group != _group) return;
      setState(() {
        _periods.addAll(page.periods);
        _next = page.page + 1;
        _more = page.more;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // Seite füllt den Bildschirm nicht? Gleich weiter laden.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients && _scroll.position.maxScrollExtent < 200) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final shown = _periods.where((x) => x.count > 0).toList();
    final total = _periods.fold<int>(0, (a, x) => a + x.count);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Verlauf')), actions: const [HelpButton()]),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(() {
            _periods.clear();
            _next = 0;
            _more = true;
          });
          await _load();
        },
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'week', label: Text(tr('Woche')), icon: const Icon(Icons.view_week_rounded)),
                ButtonSegment(value: 'month', label: Text(tr('Monat')), icon: const Icon(Icons.calendar_view_month_rounded)),
                ButtonSegment(value: 'year', label: Text(tr('Jahr')), icon: const Icon(Icons.calendar_today_rounded)),
              ],
              selected: {_group},
              showSelectedIcon: false,
              onSelectionChanged: (v) => _switch(v.first),
            ),
            const SizedBox(height: 6),
            for (final (k, x) in shown.indexed) FadeSlideIn(index: k.clamp(0, 6), child: _PeriodCard(period: x, group: _group)),
            if (!_busy && !_more && total == 0)
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: EmptyState(emoji: '🗓️', title: tr('Noch keine Touren'), text: tr('Beendete Touren erscheinen hier, nach Woche, Monat oder Jahr.')),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: SoftCard(tint: p.warnSoft, child: Text(_error!)),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Center(
                child: _busy
                    ? const CircularProgressIndicator()
                    : _more
                        ? OutlinedButton.icon(icon: const Icon(Icons.expand_more_rounded), label: Text(tr('Ältere laden')), onPressed: _load)
                        : total > 0
                            ? Text(tr('Das ist alles.'), style: TextStyle(color: p.muted))
                            : const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kalenderwoche nach ISO 8601.
int isoWeek(DateTime d) {
  final day = DateTime.utc(d.year, d.month, d.day);
  final thursday = day.add(Duration(days: 4 - day.weekday));
  final jan1 = DateTime.utc(thursday.year, 1, 1);
  return 1 + thursday.difference(jan1).inDays ~/ 7;
}

/// Überschrift eines Zeitraums: „Diese Woche“, „KW 48 · 23.11.–29.11.“, „Dezember 2026“, „2026“.
String periodLabel(String group, DateTime from, DateTime to, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final last = to.subtract(const Duration(days: 1));
  switch (group) {
    case 'week':
      final range = '${DateFormat('d.M.').format(from)}–${DateFormat('d.M.').format(last)}';
      if (!n.isBefore(from) && n.isBefore(to)) return tr('Diese Woche · {r}', {'r': range});
      final prev = from.add(const Duration(days: 7));
      if (!n.isBefore(prev) && n.isBefore(prev.add(const Duration(days: 7)))) return tr('Letzte Woche · {r}', {'r': range});
      return tr('KW {w} · {r}', {'w': isoWeek(from), 'r': range});
    case 'month':
      return DateFormat('MMMM y', I18n.locale).format(from);
    default:
      return '${from.year}';
  }
}

class _PeriodCard extends StatefulWidget {
  final HistoryPeriod period;
  final String group;
  const _PeriodCard({required this.period, required this.group});

  @override
  State<_PeriodCard> createState() => _PeriodCardState();
}

class _PeriodCardState extends State<_PeriodCard> {
  static const _preview = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final x = widget.period;
    final p = Pal.of(context);
    final items = _all ? x.items : x.items.take(_preview).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(periodLabel(widget.group, x.from, x.to)),
      SoftCard(
        padding: const EdgeInsets.fromLTRB(0, 12, 0, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, runSpacing: 6, children: [
              Pill(x.count == 1 ? tr('1 Tour') : tr('{n} Touren', {'n': x.count}), color: p.ok, icon: Icons.check_circle_rounded),
              if (x.sos > 0) Pill(tr('{n} × SOS', {'n': x.sos}), color: p.danger, icon: Icons.warning_amber_rounded),
              if (x.cancel > 0) Pill(tr('{n} abgebrochen', {'n': x.cancel}), color: p.muted, icon: Icons.cancel_outlined),
            ]),
          ),
          const SizedBox(height: 4),
          for (final (k, c) in items.indexed) ...[
            if (k > 0) const Divider(indent: 72, endIndent: 18),
            HistoryTile(checkin: c),
          ],
          if (x.items.length > _preview)
            TextButton(
              onPressed: () => setState(() => _all = !_all),
              child: Text(_all ? tr('Weniger zeigen') : tr('Alle {n} zeigen', {'n': x.items.length})),
            ),
        ]),
      ),
    ]);
  }
}

class HistoryTile extends StatelessWidget {
  final Checkin checkin;
  const HistoryTile({super.key, required this.checkin});

  @override
  Widget build(BuildContext context) {
    final c = checkin;
    final p = Pal.of(context);
    final a = c.act;
    final d = DateFormat('E d.M.', I18n.locale);
    final t = DateFormat.Hm(I18n.locale);
    final bad = c.sosReason != null;
    return ListTile(
      leading: Container(
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bad ? p.dangerSoft : p.okSoft, borderRadius: BorderRadius.circular(14)),
        child: Text(a.emoji, style: const TextStyle(fontSize: 20)),
      ),
      title: Text('${c.traveler} · ${c.title.isNotEmpty ? c.title : a.label}', maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${d.format(c.startedAt)}, ${t.format(c.startedAt)}'
            '${c.endedAt != null ? '–${t.format(c.endedAt!)}' : ''}'
            '${bad ? ' · SOS' : ''}'
            '${c.endKind == 'cancel' ? tr(' · abgebrochen') : ''}', style: TextStyle(color: p.muted, fontSize: 13.5)),
        // Akku-Verbrauch und Schritte der Tour (nur mit der Android-App)
        if (TripMeters.has(c)) Padding(padding: const EdgeInsets.only(top: 4), child: TripMeters(checkin: c)),
      ]),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (c.hasTrack)
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: p.okSoft, borderRadius: BorderRadius.circular(99)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.route_rounded, size: 16, color: p.brand),
              const SizedBox(width: 4),
              Text(tr('Weg'), style: TextStyle(color: p.brand, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ]),
          ),
        Icon(c.endKind == 'cancel' ? Icons.cancel_outlined : (bad ? Icons.warning_amber_rounded : Icons.check_circle_rounded),
            color: c.endKind == 'cancel' ? p.muted : (bad ? p.danger : p.ok), size: 22),
      ]),
      // Touren mit gespeicherter Route: antippen zeigt den Weg auf der Karte (nachgehen, Google Maps, GPX)
      onTap: c.hasTrack ? () => openTripMap(context, c) : null,
    );
  }
}
