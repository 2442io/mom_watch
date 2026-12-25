import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'fall_detector.dart';
import 'i18n.dart';
import 'visible_timer.dart';

class LocationService {
  static Future<bool> ensurePermission() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      return p == LocationPermission.always ||
          p == LocationPermission.whileInUse;
    } catch (e) {
      debugPrint('Standort-Berechtigung: $e');
      return false;
    }
  }

  static Future<Position?> current() async {
    if (!await ensurePermission()) return null;
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } catch (e) {
      debugPrint('Standort: $e');
      if (kIsWeb) return null;
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }
}

/// Live-Standort während einer eigenen Unterwegs-Meldung.
///
/// Früher wurde der Standort nur beim Melden (und bei Mama alle 3 Minuten bei offener App)
/// geschickt – das Netzwerk sah deshalb oft einen alten Punkt. Jetzt läuft, solange die
/// Meldung offen ist, ein Standort-Strom (auf Android mit Hinweis in der Statusleiste, damit
/// er auch bei geschlossener App weiterläuft). Wie oft gemessen und gesendet wird, steht in [LocPlan].
class LiveLocation {
  static String? _id;
  static StreamSubscription<Position>? _sub;
  static Timer? _beat;
  static Position? _last; // zuletzt gemessen
  static Position? _sent; // zuletzt geschickt
  static DateTime _sentAt = DateTime.fromMillisecondsSinceEpoch(0);
  static bool _busy = false;
  static int _quiet = 0; // so oft hintereinander am selben Fleck bestätigt
  static Duration? _interval; // Messabstand des laufenden Stroms
  static Future<void> Function(String id, Position pos)? _send;

  /// Standort-Modus der laufenden Meldung: 0 live, N alle N Minuten, -1 aus.
  static final mode = ValueNotifier<int?>(null); // null = es läuft nichts
  static int _every = 0;

  /// Ruft jeder neue Standort auf (auch wenn nichts gesendet wird), z. B. für sichere Orte.
  static void Function(String id, Position pos)? onPosition;

  /// Gibt es sichere Orte, deren Ankunft erkannt werden soll? (gesetzt von SafeZones)
  static bool Function()? watchesPlaces;

  /// Passend zum Stand: [checkinId] = eigene offene Meldung oder null; [every] = Standort-Modus.
  static Future<void> follow(String? checkinId, Future<void> Function(String id, Position pos) send, {int every = 0}) async {
    _send = send;
    if (every < 0) checkinId = null; // „nicht teilen“: gar nicht messen
    final interval = LocPlan.interval(every, fall: FallDetector.enabled.value, zones: watchesPlaces?.call() ?? false);
    if (checkinId == _id && every == _every) {
      // Sturzerkennung oder sichere Orte umgestellt: Strom neu starten. Nur bei sichtbarer App, denn
      // aus dem Hintergrund darf Android den Standort-Dienst nicht wieder starten.
      if (checkinId == null || _sub == null || interval == _interval || !AppVisible.now.value) return;
    }
    await stop();
    _every = every;
    if (checkinId == null || kIsWeb) return;
    if (!await LocationService.ensurePermission()) return;
    _id = checkinId;
    _interval = interval;
    _sentAt = DateTime.fromMillisecondsSinceEpoch(0);
    final settings = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
            intervalDuration: interval,
            foregroundNotificationConfig: ForegroundNotificationConfig(
              notificationTitle: tr('Mom Watch: du bist unterwegs'),
              notificationText: every > 0
                  ? tr('Dein Netzwerk sieht deinen Standort alle {n} Minuten, bis du die Meldung beendest.', {'n': every})
                  : tr('Dein Netzwerk sieht deinen aktuellen Standort, bis du die Meldung beendest.'),
              notificationIcon: const AndroidResource(name: 'ic_launcher', defType: 'mipmap'),
              enableWakeLock: true,
              setOngoing: true,
            ),
          )
        : const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10);
    try {
      _sub = Geolocator.getPositionStream(locationSettings: settings).listen(
        (p) {
          _last = p;
          FallDetector.speed(p.speed);
          final id = _id;
          if (id != null) onPosition?.call(id, p);
          _maybeSend(force: false);
        },
        onError: (e) => debugPrint('Live-Standort: $e'),
      );
    } catch (e) {
      debugPrint('Live-Standort: $e');
    }
    // Steht man still, kommt kein neuer Punkt: dann den letzten Punkt mit neuer Messung bestätigen.
    _beat = Timer.periodic(const Duration(seconds: 30), (_) => _maybeSend(force: false, beat: true));
    mode.value = every;
    // gleich zu Beginn einmal frisch messen
    final now = await LocationService.current();
    if (now != null) {
      _last ??= now;
      if (now.timestamp.isAfter(_last!.timestamp)) _last = now;
      _maybeSend(force: true);
    }
  }

  /// App kommt wieder nach vorne: sofort aktuellen Punkt schicken.
  static Future<void> nudge() async {
    // gerade erst gesendet (Handy nur kurz weggelegt): nicht schon wieder messen
    if (_id == null || DateTime.now().difference(_sentAt) < const Duration(seconds: 20)) return;
    final p = await LocationService.current();
    if (p != null) {
      _last = p;
      _maybeSend(force: true);
    }
  }

  static Future<void> _maybeSend({required bool force, bool beat = false}) async {
    final id = _id, send = _send;
    var p = _last;
    if (id == null || send == null || _busy) return;
    final since = DateTime.now().difference(_sentAt);
    if (beat) {
      if (since < LocPlan.confirm(_every, _quiet)) return;
      // stillstehend: neuer Fix (oder der letzte, mit seiner echten Zeit)
      if (p == null || DateTime.now().difference(p.timestamp) > const Duration(minutes: 1)) {
        p = await LocationService.current() ?? p;
        if (p != null) _last = p;
      }
    } else if (!force) {
      if (p == null || !LocPlan.due(_every, since: since, moved: _distance(p), accuracy: p.accuracy, quiet: _quiet)) return;
    }
    if (p == null || id != _id || _busy) return;
    _busy = true;
    final at = DateTime.now(); // Beginn zählt, sonst verschiebt die Sendezeit den Takt
    try {
      final still = !LocPlan.moved(_distance(p), p.accuracy);
      await send(id, p);
      if (id != _id) return; // Tour inzwischen beendet
      _quiet = still ? _quiet + 1 : 0;
      _sent = p;
      _sentAt = at;
    } catch (e) {
      debugPrint('Standort senden: $e');
    } finally {
      _busy = false;
    }
  }

  /// Meter seit dem zuletzt gesendeten Punkt.
  static double _distance(Position p) =>
      _sent == null ? double.infinity : Geolocator.distanceBetween(_sent!.latitude, _sent!.longitude, p.latitude, p.longitude);

  static Future<void> stop() async {
    _id = null;
    _interval = null;
    _quiet = 0;
    mode.value = null;
    _beat?.cancel();
    _beat = null;
    await _sub?.cancel();
    _sub = null;
    _last = null;
    _sent = null;
  }
}

/// Wie oft unterwegs gemessen und gesendet wird (reine Regeln, getestet in test/loc_plan_test.dart).
/// GPS und Mobilfunk sind unterwegs die größten Verbraucher: Jedes Senden hält das Funkmodul
/// noch einige Sekunden wach, jede Messung den GPS-Empfänger.
class LocPlan {
  LocPlan._();

  /// Live und mit Sturzerkennung (die braucht laufend das Tempo). Unter 30 Sekunden, damit in Fahrt
  /// immer ein Tempo da ist, das nicht älter als [FallDetector.drivingWindow] ist.
  static const live = Duration(seconds: 25);

  /// Mit sicheren Orten reicht das, um die Ankunft zu bemerken.
  static const places = Duration(minutes: 2);

  static const _walk = Duration(seconds: 45); // zu Fuß: etwa jede Minute senden
  static const _fastMeters = 50; // so weit seit dem letzten Punkt: gleich senden (Rad, Auto)
  static const _slack = Duration(seconds: 20); // Messungen kommen nie auf die Sekunde genau

  /// Abstand der GPS-Messungen. [every]: 0 live, sonst alle N Minuten.
  static Duration interval(int every, {required bool fall, required bool zones}) {
    if (every <= 0 || fall) return live;
    return zones ? places : Duration(minutes: every);
  }

  /// Wirklich bewegt oder nur GPS-Rauschen (drinnen springt der Punkt gern 20 bis 40 Meter)?
  static bool moved(double meters, double accuracy) =>
      meters >= (accuracy.isFinite ? accuracy.clamp(15, 50) : 50);

  /// Spätestens nach dieser Zeit wird auch am selben Fleck bestätigt. [quiet]: so oft schon bestätigt.
  static Duration confirm(int every, int quiet) =>
      every > 0 ? Duration(minutes: every) - _slack : Duration(minutes: quiet < 2 ? 2 : 5);

  /// Neuer Punkt da: jetzt senden?
  static bool due(int every, {required Duration since, required double moved, required double accuracy, int quiet = 0}) {
    if (since >= confirm(every, quiet)) return true;
    if (every > 0 || !LocPlan.moved(moved, accuracy)) return false;
    return since >= (moved >= _fastMeters ? live - const Duration(seconds: 5) : _walk);
  }
}
