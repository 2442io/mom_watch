import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'i18n.dart';
import 'models.dart';
import 'track.dart';

/// Weg einer Tour weitergeben: als Google-Maps-Fußweg (ungefähr) oder als GPX-Datei (genau).
class RouteExport {
  RouteExport._();

  /// Google Maps erlaubt im Link nur wenige Zwischenpunkte.
  static const maxWaypoints = 8;

  /// Fußweg-Route in Google Maps: Start, bis zu [maxWaypoints] Zwischenpunkte gleichmäßig nach Strecke, Ziel.
  /// Google legt die Route auf Wege, sie ist also nur ungefähr der gegangene Weg.
  static Uri googleMapsUrl(List<TrackPoint> pts) {
    String f(TrackPoint p) => '${p.pos.latitude.toStringAsFixed(6)},${p.pos.longitude.toStringAsFixed(6)}';
    final via = <String>[];
    if (pts.length > 2) {
      final acc = <double>[0];
      for (var i = 1; i < pts.length; i++) {
        acc.add(acc[i - 1] + Track.km([pts[i - 1], pts[i]]));
      }
      final total = acc.last;
      if (total > .05) {
        var j = 1;
        for (var k = 1; k <= maxWaypoints; k++) {
          final want = total * k / (maxWaypoints + 1);
          while (j < pts.length - 1 && acc[j] < want) {
            j++;
          }
          if (j < pts.length - 1) {
            final v = f(pts[j]);
            if (!via.contains(v)) via.add(v);
          }
        }
      }
    }
    final q = StringBuffer('https://www.google.com/maps/dir/?api=1&travelmode=walking&origin=${f(pts.first)}&destination=${f(pts.last)}');
    if (via.isNotEmpty) q.write('&waypoints=${Uri.encodeComponent(via.join('|'))}');
    return Uri.parse(q.toString());
  }

  static String _esc(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s).replaceAll('"', '&quot;');

  /// Name für Datei und Spur: „2026-12-13 Anna Hochschwab“
  static String name(Checkin c) =>
      '${DateFormat('yyyy-MM-dd').format(c.startedAt)} ${c.traveler} ${c.title.isNotEmpty ? c.title : c.act.label}'.trim();

  /// GPX 1.1 mit Zeitstempeln (öffnet sich in Komoot, OsmAnd, Google My Maps, Garmin …).
  static String gpx(Checkin c, List<TrackPoint> pts) {
    final n = _esc(name(c));
    final b = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<gpx version="1.1" creator="Mom Watch" xmlns="http://www.topografix.com/GPX/1/1">')
      ..writeln('<metadata><name>$n</name>${pts.isEmpty ? '' : '<time>${pts.first.at.toUtc().toIso8601String()}</time>'}</metadata>')
      ..writeln('<trk><name>$n</name><trkseg>');
    for (final p in pts) {
      b.writeln('<trkpt lat="${p.pos.latitude.toStringAsFixed(6)}" lon="${p.pos.longitude.toStringAsFixed(6)}"><time>${p.at.toUtc().toIso8601String()}</time></trkpt>');
    }
    b
      ..writeln('</trkseg></trk>')
      ..writeln('</gpx>');
    return b.toString();
  }

  /// Dateiname ohne Zeichen, die Android/Windows nicht mögen.
  static String fileName(Checkin c) => '${name(c).replaceAll(RegExp(r'[\\/:*?"<>|]+'), '').trim()}.gpx';

  /// Teilen-Menü mit der GPX-Datei (speichern, an Komoot/OsmAnd, per WhatsApp schicken …).
  static Future<void> shareGpx(Checkin c, List<TrackPoint> pts) async {
    final f = fileName(c);
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(utf8.encode(gpx(c, pts)), mimeType: 'application/gpx+xml', name: f)],
      fileNameOverrides: [f],
      subject: tr('Weg von {name}', {'name': c.traveler}),
    ));
  }
}
