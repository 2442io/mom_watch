import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sturz- und Aufprall-Erkennung über den Beschleunigungssensor.
///
/// Muster: kurzer freier Fall (fast schwerelos) und gleich danach ein harter Aufprall – oder ein sehr harter
/// Aufprall allein (z. B. Rad, Auto). Danach muss das Handy einige Sekunden fast still liegen. Erst dann fragt
/// die App „Alles in Ordnung?“ und löst ohne Antwort nach 45 Sekunden den Notruf aus.
/// Läuft während einer eigenen Unterwegs-Meldung (dort hält der Standort-Dienst die App wach).
class FallDetector {
  FallDetector._();

  static const g = 9.81;
  static const freeFall = 0.45 * g; // darunter: fällt
  static const impact = 2.7 * g; // Aufprall nach freiem Fall
  static const hardImpact = 5.0 * g; // Aufprall ohne freien Fall (Zusammenstoß)
  static const fallWindow = Duration(milliseconds: 1200); // so kurz nach dem Fall muss der Aufprall kommen
  static const still = Duration(seconds: 6); // danach so lange fast still

  /// Eingestellt (Einstellungen › Sturzerkennung).
  static final enabled = ValueNotifier<bool>(false);

  /// Läuft gerade (eigene Meldung offen und eingeschaltet).
  static final running = ValueNotifier<bool>(false);

  /// Wird bei einem erkannten Sturz aufgerufen (zeigt die Frage und startet den Countdown).
  static void Function()? onFall;

  static StreamSubscription<AccelerometerEvent>? _sub;
  static const _key = 'fall_detect';

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    enabled.value = p.getBool(_key) ?? false;
  }

  static Future<void> setEnabled(bool v) async {
    enabled.value = v;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_key, v);
    if (!v) stop();
  }

  /// Passend zum Stand einschalten (eigene Meldung offen) oder aus.
  static void follow(bool tripOpen) {
    if (tripOpen && enabled.value && !kIsWeb) {
      start();
    } else {
      stop();
    }
  }

  static void start() {
    if (_sub != null) return;
    final d = FallLogic();
    try {
      _sub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen((e) {
        if (d.add(DateTime.now(), sqrt(e.x * e.x + e.y * e.y + e.z * e.z))) onFall?.call();
      }, onError: (e) => debugPrint('Sturzerkennung: $e'));
      running.value = true;
    } catch (e) {
      debugPrint('Sturzerkennung: $e');
    }
  }

  static void stop() {
    _sub?.cancel();
    _sub = null;
    running.value = false;
  }
}

/// Die reine Erkennung (ohne Sensor), damit sie testbar ist. [add] liefert true, wenn ein Sturz erkannt wurde.
class FallLogic {
  DateTime? _fallAt; // letzter freier Fall
  DateTime? _impactAt; // Aufprall, jetzt wird auf Stillstand gewartet
  DateTime? _cooldown;
  final _recent = <double>[];

  bool add(DateTime t, double a) {
    if (_cooldown != null && t.isBefore(_cooldown!)) return false;
    if (_impactAt == null) {
      if (a < FallDetector.freeFall) _fallAt = t;
      final afterFall = _fallAt != null && t.difference(_fallAt!) <= FallDetector.fallWindow;
      if ((afterFall && a > FallDetector.impact) || a > FallDetector.hardImpact) {
        _impactAt = t;
        _recent.clear();
      }
      return false;
    }
    // nach dem Aufprall: 1 Sekunde ausschwingen lassen, dann muss es still sein
    if (t.difference(_impactAt!) < const Duration(seconds: 1)) return false;
    _recent.add(a);
    if ((a - FallDetector.g).abs() > 2.5) {
      // Bewegung: Person ist offenbar wieder auf (oder das Handy wird benutzt)
      _impactAt = null;
      _fallAt = null;
      return false;
    }
    if (t.difference(_impactAt!) >= FallDetector.still + const Duration(seconds: 1)) {
      _impactAt = null;
      _fallAt = null;
      _cooldown = t.add(const Duration(minutes: 2));
      return true;
    }
    return false;
  }
}
