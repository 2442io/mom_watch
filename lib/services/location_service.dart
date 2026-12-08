import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'i18n.dart';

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
/// er auch bei geschlossener App weiterläuft). Gesendet wird bei Bewegung höchstens alle
/// 30 Sekunden und sonst spätestens alle 2 Minuten.
class LiveLocation {
  static String? _id;
  static StreamSubscription<Position>? _sub;
  static Timer? _beat;
  static Position? _last; // zuletzt gemessen
  static Position? _sent; // zuletzt geschickt
  static DateTime _sentAt = DateTime.fromMillisecondsSinceEpoch(0);
  static bool _busy = false;
  static Future<void> Function(String id, Position pos)? _send;

  static const _minGap = Duration(seconds: 30);
  static const _maxGap = Duration(minutes: 2);

  /// Passend zum Stand: [checkinId] = eigene offene Meldung oder null.
  static Future<void> follow(String? checkinId, Future<void> Function(String id, Position pos) send) async {
    _send = send;
    if (checkinId == _id) return;
    await stop();
    if (checkinId == null || kIsWeb) return;
    if (!await LocationService.ensurePermission()) return;
    _id = checkinId;
    _sentAt = DateTime.fromMillisecondsSinceEpoch(0);
    final settings = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
            intervalDuration: const Duration(seconds: 15),
            foregroundNotificationConfig: ForegroundNotificationConfig(
              notificationTitle: tr('Mom Watch: du bist unterwegs'),
              notificationText: tr('Dein Netzwerk sieht deinen aktuellen Standort, bis du zurück bist.'),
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
          _maybeSend(force: false);
        },
        onError: (e) => debugPrint('Live-Standort: $e'),
      );
    } catch (e) {
      debugPrint('Live-Standort: $e');
    }
    // Steht man still, kommt kein neuer Punkt: dann den letzten Punkt mit neuer Messung bestätigen.
    _beat = Timer.periodic(const Duration(seconds: 30), (_) => _maybeSend(force: false, beat: true));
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
    if (_id == null) return;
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
      if (since < _maxGap) return;
      // stillstehend: neuer Fix (oder der letzte, mit seiner echten Zeit)
      p = await LocationService.current() ?? p;
      if (p != null) _last = p;
    } else if (!force) {
      if (p == null || since < _minGap) return;
      final moved = _sent == null ? 9999 : Geolocator.distanceBetween(_sent!.latitude, _sent!.longitude, p.latitude, p.longitude);
      if (moved < 15 && since < _maxGap) return;
    }
    if (p == null || id != _id) return;
    _busy = true;
    try {
      await send(id, p);
      _sent = p;
      _sentAt = DateTime.now();
    } catch (e) {
      debugPrint('Standort senden: $e');
    } finally {
      _busy = false;
    }
  }

  static Future<void> stop() async {
    _id = null;
    _beat?.cancel();
    _beat = null;
    await _sub?.cancel();
    _sub = null;
    _last = null;
    _sent = null;
  }
}
