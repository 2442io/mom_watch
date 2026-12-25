import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'i18n.dart';
import 'location_service.dart';
import 'notification_service.dart';

/// Ein sicherer Ort (z. B. Zuhause, Elternhaus). Bleibt nur auf diesem Handy.
class SafeZone {
  final String name;
  final double lat, lng;
  final int radius; // Meter
  const SafeZone(this.name, this.lat, this.lng, this.radius);

  Map<String, dynamic> toJson() => {'name': name, 'lat': lat, 'lng': lng, 'r': radius};
  static SafeZone? fromJson(dynamic j) => j is Map && j['lat'] is num && j['lng'] is num
      ? SafeZone('${j['name'] ?? ''}', (j['lat'] as num).toDouble(), (j['lng'] as num).toDouble(), (j['r'] as num?)?.toInt() ?? 150)
      : null;

  double distanceTo(double lat2, double lng2) => Geolocator.distanceBetween(lat, lng, lat2, lng2);
}

/// Sichere Orte: Kommt man während einer eigenen Unterwegs-Meldung an einem sicheren Ort an,
/// erinnert die App („Bist du angekommen?“) oder beendet die Meldung von selbst (einstellbar).
/// Ausgelöst wird nur, wenn man während der Tour schon einmal weg vom Ort war – wer zu Hause losgeht,
/// wird nicht sofort wieder „angekommen“ gemeldet.
class SafeZones {
  SafeZones._();
  static final zones = ValueNotifier<List<SafeZone>>(const []);
  static final auto = ValueNotifier<bool>(false); // true = automatisch beenden, false = nur erinnern

  static const _key = 'safe_zones', _autoKey = 'safe_zones_auto';
  static const _away = 100; // so weit außerhalb (zusätzlich zum Radius) zählt als „weg gewesen“

  static String? _trip; // Meldung, für die gerade beobachtet wird
  static final _left = <String>{}; // Orte, von denen man in dieser Tour schon weg war
  static bool _fired = false;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      zones.value = [for (final j in jsonDecode(p.getString(_key) ?? '[]') as List) ?SafeZone.fromJson(j)];
    } catch (_) {
      zones.value = const [];
    }
    auto.value = p.getBool(_autoKey) ?? false;
    LiveLocation.onPosition = check;
    LiveLocation.watchesPlaces = () => zones.value.isNotEmpty;
  }

  static Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([for (final z in zones.value) z.toJson()]));
    await p.setBool(_autoKey, auto.value);
  }

  static Future<void> setAuto(bool v) async {
    auto.value = v;
    await _save();
  }

  /// Aktuellen Standort als sicheren Ort speichern. Null: Standort nicht verfügbar.
  static Future<SafeZone?> addHere(String name, int radius) async {
    final p = await LocationService.current();
    if (p == null) return null;
    final z = SafeZone(name.trim().isEmpty ? tr('Zuhause') : name.trim(), p.latitude, p.longitude, radius);
    zones.value = [...zones.value, z];
    await _save();
    return z;
  }

  static Future<void> remove(SafeZone z) async {
    zones.value = zones.value.where((x) => x != z).toList();
    await _save();
  }

  /// Wird bei jedem neuen Standort der laufenden Meldung aufgerufen.
  static Future<void> check(String tripId, Position pos) async {
    if (zones.value.isEmpty) return;
    if (_trip != tripId) {
      _trip = tripId;
      _left.clear();
      _fired = false;
    }
    if (_fired) return;
    final acc = pos.accuracy.isFinite ? pos.accuracy : 50;
    for (final z in zones.value) {
      final d = z.distanceTo(pos.latitude, pos.longitude);
      if (d > z.radius + _away + acc) {
        _left.add(z.name);
      } else if (d <= z.radius && acc < 150 && _left.contains(z.name)) {
        _fired = true;
        await arrived(tripId, z);
        return;
      }
    }
  }

  @visibleForTesting
  static void reset() {
    _trip = null;
    _left.clear();
    _fired = false;
  }

  /// Angekommen: erinnern oder (wenn eingestellt) die Meldung beenden.
  static Future<void> Function(String tripId, SafeZone z) arrived = _arrived;

  static Future<void> _arrived(String tripId, SafeZone z) async {
    final mine = Api.instance.last?.checkin;
    if (mine == null || mine.id != tripId) return;
    if (auto.value) {
      try {
        await Api.instance.finish(tripId, label: mine.finishLabel);
        await cancelLocalReminders(tripId);
      } catch (_) {
        // ohne Netz liegt es im Postausgang
      }
      await showLocal(
          id: 4300,
          title: tr('📍 Bei {place} angekommen', {'place': z.name}),
          body: tr('Deine Meldung wurde automatisch beendet. Dein Netzwerk weiß Bescheid.'),
          alarm: false);
    } else {
      await showLocal(
          id: 4300,
          title: tr('📍 Bei {place} angekommen?', {'place': z.name}),
          body: tr('Dann tippe „{b}“, sonst bekommt dein Netzwerk am Ende einen Alarm.', {'b': mine.finishLabel}),
          alarm: false);
    }
  }
}
