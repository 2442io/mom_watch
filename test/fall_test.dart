import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/fall_detector.dart';

void main() {
  const g = 9.81;
  final t0 = DateTime(2026, 12, 9, 10);

  /// Folge von (Millisekunden, Beschleunigung) einspielen; true, wenn irgendwo ausgelöst.
  bool run(FallLogic l, List<(int, double)> s) => s.map((x) => l.add(t0.add(Duration(milliseconds: x.$1)), x.$2)).any((v) => v);

  List<(int, double)> stillFor(int from, int ms, [double a = g]) => [for (var t = from; t < from + ms; t += 50) (t, a)];

  test('Sturz: freier Fall, Aufprall, dann still → erkannt', () {
    final s = [...stillFor(0, 1000), for (var t = 1000; t < 1300; t += 20) (t, 1.5), (1350, 35.0), ...stillFor(1400, 8000)];
    expect(run(FallLogic(), s), isTrue);
  });

  test('Handy fällt, wird aber gleich aufgehoben → kein Alarm', () {
    final s = [...stillFor(0, 500), for (var t = 500; t < 800; t += 20) (t, 1.0), (850, 35.0), ...stillFor(900, 2000), (3000, 18.0), ...stillFor(3050, 8000, 14)];
    expect(run(FallLogic(), s), isFalse);
  });

  test('Gehen und Hüpfen → kein Alarm', () {
    final s = [for (var t = 0; t < 20000; t += 50) (t, t % 500 < 250 ? 14.0 : 6.0)];
    expect(run(FallLogic(), s), isFalse);
  });

  test('Sehr harter Aufprall ohne Fall (Zusammenstoß), dann still → erkannt', () {
    final s = [...stillFor(0, 1000), (1000, 60.0), ...stillFor(1050, 8000)];
    expect(run(FallLogic(), s), isTrue);
  });
}
