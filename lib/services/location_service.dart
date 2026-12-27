import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'app_log.dart';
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

  static DateTime _heardAt = DateTime.now(); // letzter Punkt aus dem Strom (oder dessen Start)
  static bool _broken = false; // Strom liefert sicher nichts mehr: bei sichtbarer App neu öffnen
  static bool _warned = false; // „keine Punkte“ schon im Log
  static String? _denied; // für diese Tour steht „nicht erlaubt“ schon im Log
  static int _got = 0; // Punkte aus dem Strom in dieser Tour
  static int _delivered = 0; // davon beim Server angekommen

  /// Passend zum Stand: [checkinId] = eigene offene Meldung oder null; [every] = Standort-Modus.
  static Future<void> follow(String? checkinId, Future<void> Function(String id, Position pos) send, {int every = 0}) async {
    _send = send;
    if (every < 0) checkinId = null; // „nicht teilen“: gar nicht messen
    final interval = LocPlan.interval(every, fall: FallDetector.enabled.value, zones: watchesPlaces?.call() ?? false);
    if (checkinId == _id && every == _every) {
      if (checkinId == null || _sub == null) return; // nichts zu tun oder startet gerade
      // Sturzerkennung oder sichere Orte umgestellt, oder der Strom ist tot: neu öffnen. Nur bei sichtbarer App,
      // denn aus dem Hintergrund darf Android den Standort-Dienst nicht wieder starten.
      if (!AppVisible.now.value) return;
      final silent = DateTime.now().difference(_heardAt) > interval + LocPlan.silence;
      if (interval == _interval && !_broken && !silent) return;
      AppLog.info('GPS', 'Ortung wird neu geöffnet (${interval != _interval ? 'Einstellung geändert' : _broken ? 'war unterbrochen' : 'lange kein Punkt'})');
      final old = _sub;
      _sub = null; // ab hier gilt „startet gerade“
      await old?.cancel();
      if (checkinId == _id && _sub == null) _listen(interval);
      return;
    }
    final stopped = stop();
    _every = every;
    // gleich merken, noch vor jedem Warten: ein zweiter Aufruf startet dann nicht noch einmal
    if (!kIsWeb) _id = checkinId;
    await stopped;
    if (checkinId == null || _id != checkinId || _every != every) return;
    if (!await LocationService.ensurePermission()) {
      if (_denied != checkinId) AppLog.warn('GPS', 'Ortung nicht möglich: Standort am Handy aus oder nicht erlaubt');
      _denied = checkinId;
      if (_id == checkinId) _id = null; // beim nächsten Stand erneut versuchen
      return;
    }
    if (_id != checkinId || _every != every) return; // inzwischen beendet oder umgestellt
    _warned = false;
    _sentAt = DateTime.fromMillisecondsSinceEpoch(0);
    _listen(interval);
    // Steht man still, kommt kein neuer Punkt: dann den letzten Punkt mit neuer Messung bestätigen.
    _beat = Timer.periodic(const Duration(seconds: 30), (_) => _onBeat());
    mode.value = every;
    // gleich zu Beginn einmal frisch messen
    final now = await LocationService.current();
    if (_id != checkinId) return;
    if (now == null) {
      AppLog.warn('GPS', 'Erste Messung ohne Ergebnis');
      return;
    }
    if (_last == null || now.timestamp.isAfter(_last!.timestamp)) _last = now;
    _maybeSend(force: true);
  }

  static void _listen(Duration interval) {
    _interval = interval;
    _heardAt = DateTime.now();
    // Im Hintergrund begonnen (geplante Tour): Android liefert dann meist nichts. Beim nächsten Öffnen neu starten.
    _broken = !AppVisible.now.value;
    AppLog.add('GPS', 'Ortung gestartet, Messung alle ${interval.inSeconds} s${_broken ? ', aber im Hintergrund (Android erlaubt das oft nicht)' : ''}',
        level: _broken ? LogLevel.warn : LogLevel.info);
    final settings = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
            intervalDuration: interval,
            foregroundNotificationConfig: ForegroundNotificationConfig(
              notificationTitle: tr('Mom Watch: du bist unterwegs'),
              notificationText: _every > 0
                  ? tr('Dein Netzwerk sieht deinen Standort alle {n} Minuten, bis du die Meldung beendest.', {'n': _every})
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
          if (_got++ == 0) AppLog.info('GPS', 'Erster Punkt, ±${p.accuracy.round()} m');
          if (_warned) AppLog.info('GPS', 'Wieder Punkte, ±${p.accuracy.round()} m');
          _warned = _broken = false;
          _heardAt = DateTime.now();
          _last = p;
          FallDetector.speed(p.speed);
          final id = _id;
          if (id != null) onPosition?.call(id, p);
          _maybeSend(force: false);
        },
        onError: (Object e) {
          _broken = true;
          AppLog.warn('GPS', 'Ortung unterbrochen: $e');
        },
        onDone: () {
          _broken = true;
          AppLog.warn('GPS', 'Ortung vom System beendet');
        },
      );
    } catch (e) {
      _broken = true;
      AppLog.warn('GPS', 'Ortung nicht gestartet: $e');
    }
  }

  static void _onBeat() {
    final silent = DateTime.now().difference(_heardAt);
    if (!_warned && silent > (_interval ?? LocPlan.live) + LocPlan.silence) {
      _warned = true;
      AppLog.warn('GPS', 'Seit ${silent.inMinutes} Min. kein neuer Punkt (Stillstand, kein Empfang oder von Android angehalten)');
    }
    _maybeSend(force: false, beat: true);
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
      final m = _distance(p);
      final still = !LocPlan.moved(m, p.accuracy);
      await send(id, p);
      if (id != _id) return; // Tour inzwischen beendet
      _delivered++;
      AppLog.info('GPS', 'Standort gesendet, ±${p.accuracy.round()} m${m.isFinite ? ', ${m.round()} m weiter' : ''}');
      _quiet = still ? _quiet + 1 : 0;
      _sent = p;
      _sentAt = at;
    } catch (e) {
      AppLog.warn('GPS', 'Standort nicht gesendet: $e');
    } finally {
      _busy = false;
    }
  }

  /// Meter seit dem zuletzt gesendeten Punkt.
  static double _distance(Position p) =>
      _sent == null ? double.infinity : Geolocator.distanceBetween(_sent!.latitude, _sent!.longitude, p.latitude, p.longitude);

  @visibleForTesting
  static void debugAgeLastSend() => _sentAt = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<void> stop() async {
    if (_sub != null) {
      AppLog.add('GPS', 'Ortung beendet: $_got Punkte gemessen, $_delivered gesendet', level: _delivered < 2 ? LogLevel.warn : LogLevel.info);
    }
    _id = null;
    _got = _delivered = 0;
    _broken = false;
    _interval = null;
    _quiet = 0;
    mode.value = null;
    _beat?.cancel();
    _beat = null;
    _last = null;
    _sent = null;
    final sub = _sub;
    _sub = null; // vor dem Warten, sonst überschreibt es eine inzwischen neu begonnene Ortung
    await sub?.cancel();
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

  /// So lange über den Messabstand hinaus darf es still sein (Stehenbleiben liefert keine Punkte).
  static const silence = Duration(minutes: 5);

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
