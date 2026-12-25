import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/motion.dart';
import 'package:mom_watch/services/fall_detector.dart';
import 'package:mom_watch/services/location_service.dart';
import 'package:mom_watch/services/visible_timer.dart';

void main() {
  /// Eine Stunde mit gleichbleibendem Tempo (m/s) durchspielen: Abstände zwischen den gesendeten Punkten in Sekunden.
  List<int> hour(double speed, {int every = 0, bool fall = false}) {
    final step = LocPlan.interval(every, fall: fall, zones: false).inSeconds;
    final sent = <int>[0];
    for (var t = step; t <= 3600; t += step) {
      final since = t - sent.last;
      if (LocPlan.due(every, since: Duration(seconds: since), moved: speed * since, accuracy: 10)) sent.add(t);
    }
    return [for (var i = 1; i < sent.length; i++) sent[i] - sent[i - 1]];
  }

  group('Standort-Takt', () {
    test('zu Fuß etwa jede Minute, mit Rad oder Auto jede Messung', () {
      expect(hour(1.3), everyElement(50));
      expect(hour(5), everyElement(25));
      expect(hour(20), everyElement(25));
    });

    test('alle N Minuten: GPS misst auch nur so oft', () {
      for (final n in [5, 15, 30]) {
        expect(LocPlan.interval(n, fall: false, zones: false), Duration(minutes: n));
        expect(hour(1.3, every: n), everyElement(n * 60));
      }
    });

    test('Sturzerkennung und sichere Orte messen öfter, gesendet wird trotzdem nur alle N Minuten', () {
      expect(LocPlan.interval(30, fall: true, zones: false), LocPlan.live);
      expect(LocPlan.interval(30, fall: false, zones: true), const Duration(minutes: 2));
      expect(hour(1.3, every: 15, fall: true), everyElement(greaterThanOrEqualTo(14 * 60 + 40)));
      expect(hour(1.3, every: 15, fall: true), everyElement(lessThanOrEqualTo(15 * 60)));
    });

    test('In Fahrt ist das letzte Tempo nie zu alt für die Sturzerkennung', () {
      expect(LocPlan.live + const Duration(seconds: 5), lessThan(FallDetector.drivingWindow));
    });

    test('GPS-Rauschen am selben Fleck wird nicht gesendet, nur bestätigt', () {
      bool due(int s, {int quiet = 0}) => LocPlan.due(0, since: Duration(seconds: s), moved: 30, accuracy: 40, quiet: quiet);
      expect(due(60), isFalse);
      expect(due(120), isTrue);
      expect(due(120, quiet: 2), isFalse);
      expect(due(300, quiet: 2), isTrue);
    });

    test('nach langem Stehen gleich wieder losgehen', () {
      expect(LocPlan.due(0, since: const Duration(seconds: 60), moved: 30, accuracy: 10, quiet: 9), isTrue);
    });
  });

  group('Bildschirm aus', () {
    void go(WidgetTester t, List<AppLifecycleState> s) => s.forEach(t.binding.handleAppLifecycleStateChanged);
    const off = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
    const on = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];

    testWidgets('VisibleTimer ruht, holt beim Zurückkommen nach', (t) async {
      var ticks = 0, hidden = 0;
      final timer = VisibleTimer(const Duration(seconds: 1), () => ticks++, onHidden: () => hidden++);
      await t.pump(const Duration(seconds: 3));
      expect((ticks, hidden), (3, 0));
      go(t, off);
      await t.pump(const Duration(minutes: 5));
      expect((ticks, hidden), (3, 5));
      go(t, on);
      expect(ticks, 4);
      await t.pump(const Duration(seconds: 2));
      expect((ticks, hidden), (6, 5));
      timer.cancel();
      await t.pump(const Duration(minutes: 1));
      expect((ticks, hidden), (6, 5));
    });

    testWidgets('CalmLoop läuft rund und steht, wenn die App nicht zu sehen ist', (t) async {
      final l = CalmLoop(const Duration(seconds: 6))..follow(run: true);
      await t.pump(const Duration(seconds: 3));
      expect(l.value, closeTo(.5, .02));
      go(t, off);
      final v = l.value;
      await t.pump(const Duration(minutes: 1));
      expect(l.value, v);
      go(t, on);
      l.follow(run: false, rest: .3);
      expect(l.value, .3);
      l.dispose();
    });
  });
}
