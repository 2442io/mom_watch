// Bildschirmfotos zu 0.36.0 – Akku und Schritte pro Tour, Schritt-Statistik (nicht Teil von CI):
//   flutter test tool/shots/v036_shots_test.dart   → build/shots/v036-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/history_screen.dart';
import 'package:mom_watch/screens/steps_screen.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/steps.dart';

import 'shots_test.dart' as base;
import 'v024_shots_test.dart' as v024;

String _d(DateTime d) => StepBook.dayKey(d);

/// Gleichmäßig „zufällige“ Schritte je Person und Tag (wiederholbar).
int _steps(int seed, DateTime d, int avg) {
  final x = (d.day * 37 + d.month * 11 + seed * 53) % 100;
  final weekend = d.weekday >= 6 ? 1.35 : 1.0;
  return (avg * (0.45 + x / 90) * weekend).round();
}

StepStats _stats(String period, {DateTime? today}) {
  final now = today ?? DateTime.now();
  final t = DateTime(now.year, now.month, now.day);
  late DateTime from, to;
  switch (period) {
    case 'day':
      from = t;
      to = t.add(const Duration(days: 1));
    case 'week':
      from = t.subtract(Duration(days: t.weekday - 1));
      to = from.add(const Duration(days: 7));
    case 'month':
      from = DateTime(t.year, t.month, 1);
      to = DateTime(t.year, t.month + 1, 1);
    default:
      from = DateTime(t.year, 1, 1);
      to = DateTime(t.year + 1, 1, 1);
  }
  final days = [for (var d = from; d.isBefore(to); d = DateTime(d.year, d.month, d.day + 1)) d];
  final buckets = period == 'year' ? [for (var m = 1; m <= 12; m++) DateTime(t.year, m, 1)] : days;
  Map<String, dynamic> person(String id, String name, int seed, int avg, {bool me = false}) {
    final series = List.filled(buckets.length, 0);
    var total = 0, n = 0, best = 0;
    DateTime? bestDay;
    for (final d in days) {
      if (d.isAfter(t)) continue;
      final v = d == t ? (_steps(seed, d, avg) * .7).round() : _steps(seed, d, avg);
      final i = period == 'year' ? d.month - 1 : buckets.indexOf(d);
      series[i] += v;
      total += v;
      n++;
      if (v > best) {
        best = v;
        bestDay = d;
      }
    }
    return {
      'id': id, 'name': name, 'me': me, 'series': series, 'total': total, 'days': n, 'avg': n == 0 ? 0 : total ~/ n,
      'best': best, 'best_day': bestDay == null ? null : _d(bestDay), 'avg7': period == 'day' ? avg : null, 'counts': true,
    };
  }

  return StepStats.fromJson({
    'period': period, 'offset': 0, 'from': _d(from), 'to': _d(to),
    'networks': [{'id': 'n1', 'name': 'Familie'}, {'id': 'n2', 'name': 'Wanderfreunde'}],
    'buckets': [for (final b in buckets) period == 'year' ? '${b.year}-${b.month.toString().padLeft(2, '0')}' : _d(b)],
    'people': [
      person('a', 'Anna', 3, 9800),
      person('me', 'Christoph', 1, 8200, me: true),
      person('m', 'Mama', 2, 4300),
      {'id': 'b', 'name': 'Bruder', 'series': List.filled(buckets.length, 0), 'total': 0, 'days': 0, 'avg': 0, 'best': 0, 'counts': false},
    ]..sort((x, y) => (y['total'] as int).compareTo(x['total'] as int)),
  });
}

void main() {
  setUpAll(base.setUp);

  testWidgets('v036', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Steps.debugStatus = const StepStatus(available: true, granted: true);

    await base.shot(t, 'v036-1-schritte-woche', StepsScreen(preview: _stats('week')));
    await base.shot(t, 'v036-2-schritte-monat', StepsScreen(preview: _stats('month')));
    await base.shot(t, 'v036-3-schritte-jahr-dunkel', StepsScreen(preview: _stats('year')), b: Brightness.dark);
    await base.shot(t, 'v036-4-schritte-tag', StepsScreen(preview: _stats('day')));

    // Verlauf: Touren mit Akku-Verbrauch und Schritten
    final meters = {
      'a': {'battery_start': 94, 'battery_end': 81, 'steps': 11840},
      'b': {'battery_start': 78, 'battery_end': 74, 'steps': 2310},
      'c': {'battery_start': 41, 'battery_end': 88, 'battery_charged': true, 'steps': 6020},
      'd': {'battery_start': 85, 'battery_end': 62, 'steps': 18760},
    };
    Api.mock = (m, p, b) async {
      final r = await v024.mock(m, p, b);
      if (p.startsWith('/history')) {
        for (final per in (r['periods'] as List).cast<Map<String, dynamic>>()) {
          per['items'] = [
            for (final it in (per['items'] as List).cast<Map<String, dynamic>>()) {...it, ...?meters[it['id']]},
          ];
        }
      }
      return r;
    };
    await base.shot(t, 'v036-5-verlauf', const HistoryScreen());

    // Übersicht: laufende Tour mit Akku und Schritten, Karte „Schritte heute“
    StepsTodayCard.debugToday = 6240;
    t.view.physicalSize = const Size(412 * 2.5, 1500 * 2.5);
    Api.mock = (m, p, b) async {
      if (p == '/state') {
        final s = base.state();
        final open = (s['open'] as List).cast<Map<String, dynamic>>();
        open[0].addAll({'battery_start': 76, 'battery_end': 71, 'steps': 2140});
        open[1].addAll({'battery_start': 92, 'battery_end': 18, 'steps': 840});
        return s;
      }
      return base.mock(m, p, b);
    };
    Api.instance.last = null;
    await base.shot(t, 'v036-6-uebersicht', base.HomeShellForShots());

    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    I18n.lang.value = 'en';
    await base.shot(t, 'v036-7-steps-week-en', StepsScreen(preview: _stats('week')));
    I18n.lang.value = 'de';
    Steps.debugStatus = null;
    StepsTodayCard.debugToday = null;
  });
}
