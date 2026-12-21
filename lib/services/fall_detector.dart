import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sturz- und Aufprall-Erkennung über den Beschleunigungssensor.
///
/// Zwei Muster:
///  * Sturz: Das Handy fällt spürbar (mindestens [dropSpeed] Tempo nach unten, etwa 20 cm freier Fall) und
///    schlägt gleich danach auf. Einstecken oder Ablegen kommt nicht auf dieses Tempo.
///  * Zusammenstoß: sehr harter Schlag ohne Fall, aber nur wenn das GPS kurz davor Fahrt gemeldet hat.
/// Danach muss das Handy still liegen. Bewegt es sich oder fährt man weiter, war es kein Sturz.
/// Erst dann fragt die App „Alles in Ordnung?“ und löst ohne Antwort nach 45 Sekunden den Notruf aus.
/// Läuft während einer eigenen Unterwegs-Meldung (dort hält der Standort-Dienst die App wach).
class FallDetector {
  FallDetector._();

  static const g = 9.81;
  static const falling = 0.8 * g; // darunter: bewegt sich nach unten
  static const dropSpeed = 2.0; // m/s, so schnell muss es beim Fallen werden
  static const impact = 3.5 * g; // Aufprall nach dem Fall (viele Sensoren messen je Achse nur bis 4 g)
  static const hardImpact = 5.0 * g; // Aufprall ohne Fall (Zusammenstoß)
  static const fallWindow = Duration(milliseconds: 600); // so kurz nach dem Fall muss der Aufprall kommen
  static const settle = Duration(seconds: 2); // ausschwingen lassen
  static const stillTolerance = 1.5; // m/s², mehr Abweichung von g gilt als Bewegung
  static const still = Duration(seconds: 10); // danach so lange still
  static const driving = 4.0; // m/s (rund 15 km/h): war in Fahrt
  static const drivingOn = 3.0; // m/s: fährt nach dem Aufprall weiter
  static const drivingWindow = Duration(seconds: 30); // so lange gilt das letzte GPS-Tempo
  // In Fahrt länger warten: GPS-Punkte kommen nur alle 15 Sekunden, so zeigt sich, ob es weitergeht.
  static const stillDriving = Duration(seconds: 25);

  /// Eingestellt (Einstellungen › Sturzerkennung).
  static final enabled = ValueNotifier<bool>(false);

  /// Läuft gerade (eigene Meldung offen und eingeschaltet).
  static final running = ValueNotifier<bool>(false);

  /// Wird bei einem erkannten Sturz aufgerufen (zeigt die Frage und startet den Countdown).
  static void Function()? onFall;

  static StreamSubscription<AccelerometerEvent>? _sub;
  static FallLogic? _logic;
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
    final d = _logic = FallLogic();
    try {
      _sub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen((e) {
        if (d.add(e.timestamp, sqrt(e.x * e.x + e.y * e.y + e.z * e.z))) onFall?.call();
      }, onError: (e) => debugPrint('Sturzerkennung: $e'));
      running.value = true;
    } catch (e) {
      debugPrint('Sturzerkennung: $e');
    }
  }

  /// GPS-Tempo (m/s) vom Live-Standort.
  static void speed(double mps) => _logic?.speed(mps);

  static void stop() {
    _sub?.cancel();
    _sub = null;
    _logic = null;
    running.value = false;
  }
}

/// Die reine Erkennung (ohne Sensor), damit sie testbar ist. [add] liefert true, wenn ein Sturz erkannt wurde.
class FallLogic {
  DateTime? _now; // Zeit des letzten Messwerts
  double _drop = 0; // Tempo nach unten im laufenden Fall (m/s)
  DateTime? _fallAt; // Ende des letzten echten Falls
  DateTime? _impactAt; // Aufprall, jetzt wird auf Stillstand gewartet
  Duration _still = FallDetector.still;
  DateTime? _drivingAt; // zuletzt in Fahrt laut GPS
  DateTime? _cooldown;

  /// Neues GPS-Tempo in m/s. Zeitbasis ist der letzte Messwert, die Sensor-Uhr kann von der GPS-Uhr abweichen.
  void speed(double mps) {
    final t = _now;
    if (t == null) return;
    if (mps >= FallDetector.driving) _drivingAt = t;
    final hit = _impactAt;
    // nach dem Ausschwingen immer noch in Fahrt: kein Unfall (davor könnte der Punkt noch von vorher sein)
    if (hit != null && mps >= FallDetector.drivingOn && t.difference(hit) > FallDetector.settle) _reset();
  }

  bool add(DateTime t, double a) {
    final dt = _now == null ? 0.0 : t.difference(_now!).inMicroseconds / 1e6;
    _now = t;
    if (_cooldown != null && t.isBefore(_cooldown!)) return false;
    final hit = _impactAt;
    if (hit == null) {
      _waitForImpact(t, a, dt);
      return false;
    }
    final since = t.difference(hit);
    if (since < FallDetector.settle) return false;
    if ((a - FallDetector.g).abs() > FallDetector.stillTolerance) {
      _reset(); // Person ist offenbar wieder auf (oder das Handy wird benutzt)
      return false;
    }
    if (since < FallDetector.settle + _still) return false;
    _reset();
    _cooldown = t.add(const Duration(minutes: 2));
    return true;
  }

  void _waitForImpact(DateTime t, double a, double dt) {
    if (a < FallDetector.falling) {
      // Lücken im Datenstrom nicht als Fall zählen
      if (dt > 0 && dt <= 0.1) _drop += (FallDetector.g - a) * dt;
      if (_drop >= FallDetector.dropSpeed) _fallAt = t;
      return;
    }
    _drop = 0;
    final fell = _fallAt != null && t.difference(_fallAt!) <= FallDetector.fallWindow;
    final drove = _drivingAt != null && t.difference(_drivingAt!) <= FallDetector.drivingWindow;
    if ((fell && a > FallDetector.impact) || (drove && a > FallDetector.hardImpact)) {
      _impactAt = t;
      _still = drove ? FallDetector.stillDriving : FallDetector.still;
    }
  }

  void _reset() {
    _impactAt = null;
    _fallAt = null;
    _drop = 0;
  }
}
