import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'api.dart';
import 'app_log.dart';
import 'e2e.dart';

/// Ein Punkt der Route einer Unterwegs-Meldung.
class TrackPoint {
  final DateTime at;
  final LatLng pos;
  final double? acc; // Genauigkeit in Metern
  const TrackPoint(this.at, this.pos, [this.acc]);
}

/// Route einer Tour für die Karte in der App. Lädt nur neue Punkte nach (since), entschlüsselt sie bei
/// Ende-zu-Ende auf diesem Handy und merkt sie sich, solange die App läuft.
class Track {
  Track._();

  static final _cache = <String, List<TrackPoint>>{};
  static final _since = <String, int>{};
  static final _locked = <String, int>{};

  /// So viele Punkte der Route kann dieses Handy nicht entschlüsseln (z. B. nach einer Neuinstallation).
  static int locked(String id) => _locked[id] ?? 0;

  /// So viele Tage nach dem Ende hebt der Server die Route auf (kommt mit jeder Antwort).
  static int keepDays = 90;

  /// Bisher bekannte Punkte (ohne Laden).
  static List<TrackPoint> cached(String id) => List.unmodifiable(_cache[id] ?? const []);

  static Future<List<TrackPoint>> load(String id) async {
    final list = _cache.putIfAbsent(id, () => []);
    final since = _since[id] ?? 0;
    final r = await Api.instance.track(id, since: since);
    final pts = (r['points'] as List?) ?? const [];
    final keep = r['keep_days'];
    if (keep is num && keep > 0) keepDays = keep.toInt();
    var last = since, locked = 0;
    for (final raw in pts) {
      if (raw is! Map) continue;
      final at = (raw['at'] as num?)?.toInt() ?? 0;
      if (at > last) last = at;
      // zwei Ladevorgänge gleichzeitig (kleine und große Karte): keinen Punkt doppelt
      if (list.any((x) => x.at.millisecondsSinceEpoch == at * 1000)) continue;
      Map? p = raw;
      final sealed = raw['secret'] is String;
      if (sealed) {
        try {
          p = await E2e.openJson(raw['secret'] as String);
        } catch (e) {
          debugPrint('Route entschlüsseln: $e');
          p = null;
        }
      }
      final lat = p?['lat'], lng = p?['lng'], acc = p?['acc'];
      if (lat is! num || lng is! num) {
        if (sealed) locked++;
        continue;
      }
      list.add(TrackPoint(DateTime.fromMillisecondsSinceEpoch(at * 1000), LatLng(lat.toDouble(), lng.toDouble()), acc is num ? acc.toDouble() : null));
    }
    if (locked > 0) {
      _locked[id] = (_locked[id] ?? 0) + locked;
      AppLog.warn('Route', '$locked von ${pts.length} Punkten auf diesem Handy nicht lesbar');
    }
    list.sort((a, b) => a.at.compareTo(b.at));
    _since[id] = last;
    return List.unmodifiable(list);
  }

  /// Nur für Bildschirmfotos/Tests.
  static void debugSet(String id, List<TrackPoint> pts) {
    _cache[id] = [...pts];
    _since[id] = pts.isEmpty ? 0 : pts.last.at.millisecondsSinceEpoch ~/ 1000;
  }

  /// Länge der Route in Kilometern.
  static double km(List<TrackPoint> pts) {
    var m = 0.0;
    for (var i = 1; i < pts.length; i++) {
      m += _dist(pts[i - 1].pos, pts[i].pos);
    }
    return m / 1000;
  }

  static double _dist(LatLng a, LatLng b) {
    const r = 6371000.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180, dLng = (b.longitude - a.longitude) * math.pi / 180;
    final h = math.pow(math.sin(dLat / 2), 2) + math.cos(a.latitude * math.pi / 180) * math.cos(b.latitude * math.pi / 180) * math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.sqrt(h));
  }
}
