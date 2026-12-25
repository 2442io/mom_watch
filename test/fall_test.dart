import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/fall_detector.dart';

void main() {
  const g = 9.81;
  final t0 = DateTime(2026, 12, 9, 10);

  /// Folge von (Millisekunden, Beschleunigung) einspielen; true, wenn irgendwo ausgelöst.
  /// [gps]: (Millisekunden, Tempo in m/s), wird vor dem ersten Messwert ab dieser Zeit gemeldet.
  bool run(List<(int, double)> s, {List<(int, double)> gps = const []}) {
    final l = FallLogic();
    final wait = [...gps];
    var hit = false;
    for (final (ms, a) in s) {
      while (wait.isNotEmpty && wait.first.$1 <= ms) {
        l.speed(wait.removeAt(0).$2);
      }
      if (l.add(t0.add(Duration(milliseconds: ms)), a)) hit = true;
    }
    return hit;
  }

  /// Gleichbleibender Wert, wie der Sensor alle 20 ms.
  List<(int, double)> hold(int from, int ms, [double a = g]) => [for (var t = from; t < from + ms; t += 20) (t, a)];

  group('löst aus', () {
    test('Sturz: freier Fall, Aufprall, dann still', () {
      expect(run([...hold(0, 1000), ...hold(1000, 300, 1.5), (1300, 40.0), ...hold(1320, 15000)]), isTrue);
    });

    test('Sturz mit dem Handy in der Tasche: kippt halb schwerelos, Aufprall, dann still', () {
      expect(run([...hold(0, 1000), ...hold(1000, 500, 4.5), (1500, 40.0), ...hold(1520, 15000)]), isTrue);
    });

    test('Zusammenstoß in Fahrt, danach steht man', () {
      final s = [...hold(0, 10000), (10000, 60.0), ...hold(10020, 40000)];
      expect(run(s, gps: [(5000, 8.0)]), isTrue);
    });
  });

  group('löst nicht aus', () {
    test('Einstecken: kurzer Ruck nach unten, leichter Stoß, dann still', () {
      expect(run([...hold(0, 1000), ...hold(1000, 120, 3.0), (1120, 32.0), ...hold(1140, 30000)]), isFalse);
      expect(run([...hold(0, 1000), ...hold(1000, 200, 5.0), (1200, 40.0), ...hold(1220, 30000)]), isFalse);
    });

    test('Ablegen im stehenden Auto: harter Klack ohne Fall, dann still', () {
      expect(run([...hold(0, 1000), (1000, 60.0), (1020, 45.0), ...hold(1040, 40000)]), isFalse);
    });

    test('Auf die Ablage fallen lassen (10 cm), dann still', () {
      expect(run([...hold(0, 1000), ...hold(1000, 140, 0.3), (1140, 60.0), ...hold(1160, 30000)]), isFalse);
    });

    test('Ablegen während der Fahrt: man fährt weiter', () {
      final s = [...hold(0, 10000), (10000, 60.0), ...hold(10020, 40000)];
      expect(run(s, gps: [(5000, 14.0), (20000, 13.0), (35000, 15.0)]), isFalse);
    });

    test('Ablegen lange nach der Fahrt', () {
      final s = [...hold(0, 60000), (60000, 60.0), ...hold(60020, 40000)];
      expect(run(s, gps: [(5000, 14.0)]), isFalse);
    });

    test('Handy fällt, wird aber gleich aufgehoben', () {
      final s = [...hold(0, 500), ...hold(500, 300, 1.0), (800, 40.0), ...hold(820, 3000), (3820, 18.0), ...hold(3840, 20000)];
      expect(run(s), isFalse);
    });

    test('Gehen, Laufen, Hüpfen', () {
      expect(run([for (var t = 0; t < 20000; t += 20) (t, t % 500 < 250 ? 14.0 : 6.0)]), isFalse);
      expect(run([for (var t = 0; t < 20000; t += 20) (t, t % 350 < 150 ? 0.5 : 36.0), ...hold(20000, 20000)]), isFalse);
    });

    test('Lücke im Datenstrom zählt nicht als Fall', () {
      expect(run([...hold(0, 1000), (1000, 3.0), (2000, 3.0), (2020, 40.0), ...hold(2040, 30000)]), isFalse);
    });
  });

  test('Sensorpakete: gleiche Auswertung wie einzelne Werte, Fall über die Paketgrenze', () {
    final s = [...hold(0, 1000), ...hold(1000, 300, 1.5), (1300, 40.0), ...hold(1320, 15000)];
    final l = FallLogic();
    var hits = 0;
    for (var i = 0; i < s.length; i += 55) {
      final part = s.skip(i).take(55).toList();
      if (l.addAll([for (final (ms, _) in part) ms * 1000], [for (final (_, a) in part) a])) hits++;
    }
    expect(hits, 1);
  });

  test('Nach einem Schlag in Fahrt wird das Tempo nachgemessen, nach einem Sturz zu Fuß nicht', () {
    final car = FallLogic()..add(t0, g);
    car.speed(14);
    car.add(t0.add(const Duration(seconds: 5)), 60);
    expect(car.checksDriving, isTrue);
    car.add(t0.add(const Duration(seconds: 13)), g);
    car.speed(13);
    expect(car.checksDriving, isFalse);

    final walk = FallLogic();
    for (final (ms, a) in [...hold(0, 300, 1.0), (300, 40.0)]) {
      walk.add(t0.add(Duration(milliseconds: ms)), a);
    }
    expect(walk.checksDriving, isFalse);
  });
}
