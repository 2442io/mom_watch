import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/steps.dart';

void main() {
  final t0 = DateTime(2026, 12, 16, 9);

  test('Erste Messung merkt nur den Ausgangswert', () {
    final b = StepBook();
    expect(b.apply(52000, t0), 0);
    expect(b.life, 0);
    expect(b.today(t0), 0);
  });

  test('Schritte pro Tag und Gesamtsumme', () {
    final b = StepBook()..apply(52000, t0);
    expect(b.apply(53500, t0.add(const Duration(minutes: 15))), 1500);
    expect(b.apply(54000, t0.add(const Duration(hours: 2))), 500);
    expect(b.today(t0), 2000);
    expect(b.life, 2000);
    // nächster Tag
    final t1 = DateTime(2026, 12, 17, 8);
    b.apply(54300, t1);
    expect(b.today(t1), 300);
    expect(b.recent(t1), {'2026-12-17': 300, '2026-12-16': 2000});
  });

  test('Neustart des Handys: Zähler beginnt bei 0, Summe läuft weiter', () {
    final b = StepBook()..apply(80000, t0);
    b.apply(81000, t0.add(const Duration(minutes: 10)));
    expect(b.apply(400, t0.add(const Duration(minutes: 40))), 400); // nach Neustart
    expect(b.life, 1400);
    expect(b.today(t0), 1400);
  });

  test('Ohne eigene Tour wird nichts gezählt, nur der Ausgangswert gemerkt', () {
    final b = StepBook()..apply(10000, t0);
    expect(b.apply(15000, t0.add(const Duration(hours: 1)), count: false), 0); // Einkaufen ohne Tour
    expect(b.life, 0);
    expect(b.today(t0), 0);
    // Tour startet: Ausgangswert 15000, nur was danach kommt, zählt
    expect(b.apply(17500, t0.add(const Duration(hours: 2))), 2500);
    // Tour vorbei: wieder nichts
    expect(b.apply(20000, t0.add(const Duration(hours: 3)), count: false), 0);
    expect(b.life, 2500);
    expect(b.today(t0), 2500);
  });

  test('Messfehler (riesiger Sprung) zählt nicht', () {
    final b = StepBook()..apply(1000, t0);
    expect(b.apply(1000 + StepBook.maxDelta + 1, t0.add(const Duration(minutes: 5))), 0);
    expect(b.life, 0);
  });

  test('Alte Tage werden vergessen, Buch übersteht Speichern', () {
    final b = StepBook()..apply(0, DateTime(2026, 12, 1));
    b.apply(100, DateTime(2026, 12, 1, 10));
    b.apply(300, DateTime(2026, 12, 16, 10));
    expect(b.days.containsKey('2026-12-01'), isFalse);
    final c = StepBook.fromJson(b.toJson());
    expect(c.life, 300);
    expect(c.lastRaw, 300);
    expect(c.days, b.days);
    expect(StepBook.fromJson('kaputt').life, 0);
  });

  test('Tour: Akku-Verbrauch nur ohne Laden', () {
    Checkin c({int? a, int? b, bool charged = false}) => Checkin.fromJson({
          'id': 'x', 'started_at': 0, 'deadline': 60, 'status': 'done',
          'battery_start': a, 'battery_end': b, 'battery_charged': charged, 'steps': 4210,
        });
    expect(c(a: 90, b: 81).batteryUsed, 9);
    expect(c(a: 60, b: 80, charged: true).batteryUsed, isNull);
    expect(c().batteryUsed, isNull);
    expect(c().steps, 4210);
  });

  test('Statistik aus der Schnittstelle', () {
    final s = StepStats.fromJson({
      'period': 'week', 'offset': 0, 'from': '2026-12-14', 'to': '2026-12-21',
      'buckets': ['2026-12-14', '2026-12-15', '2026-12-16', '2026-12-17', '2026-12-18', '2026-12-19', '2026-12-20'],
      'networks': [{'id': 'n1', 'name': 'Familie'}],
      'people': [
        {'id': 'a', 'name': 'Anna', 'me': false, 'series': [1, 2, 3, 0, 0, 0, 0], 'total': 6, 'days': 3, 'avg': 2, 'best': 3, 'best_day': '2026-12-16', 'counts': true},
        {'id': 'b', 'name': 'Ich', 'me': true, 'series': [10, 0, 0, 0, 0, 0, 0], 'total': 10, 'days': 1, 'avg': 10, 'best': 10, 'best_day': '2026-12-14', 'counts': true},
        {'id': 'c', 'name': 'Bruder', 'series': [0, 0, 0, 0, 0, 0, 0], 'total': 0, 'counts': false},
      ],
    });
    expect(s.buckets.length, 7);
    expect(s.sum.take(3), [11, 2, 3]);
    expect(s.total, 16);
    expect(s.people[0].bestDay, DateTime(2026, 12, 16));
    expect(s.people[2].counts, isFalse);
    expect(s.networks.single.$2, 'Familie');
  });
}
