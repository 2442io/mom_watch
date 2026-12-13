import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/route_export.dart';
import 'package:mom_watch/services/track.dart';

void main() {
  final c = Checkin.fromJson({
    'id': 'abcdef0123456789', 'activity': 'wandern', 'traveler': 'Anna <&>', 'status': 'done', 'title': 'Rax "Runde"',
    'started_at': DateTime(2026, 12, 13, 9).millisecondsSinceEpoch ~/ 1000, 'deadline': 0, 'extensions': 0, 'acks': [], 'escalate_at': 0,
    'has_track': true,
  });
  final t0 = DateTime(2026, 12, 13, 9);
  final pts = [for (var i = 0; i < 50; i++) TrackPoint(t0.add(Duration(minutes: i)), LatLng(47.7 + i * .001, 15.6 + i * .0005))];

  test('Verlauf: has_track kommt an', () => expect(c.hasTrack, isTrue));

  test('Google Maps: Fußweg mit Start, Ziel und höchstens 8 Zwischenpunkten', () {
    final u = RouteExport.googleMapsUrl(pts);
    expect(u.queryParameters['travelmode'], 'walking');
    expect(u.queryParameters['origin'], '47.700000,15.600000');
    expect(u.queryParameters['destination'], '47.749000,15.624500');
    final via = u.queryParameters['waypoints']!.split('|');
    expect(via.length, RouteExport.maxWaypoints);
    expect(via.toSet().length, via.length);
  });

  test('Google Maps: zwei Punkte ohne Zwischenpunkte', () {
    expect(RouteExport.googleMapsUrl(pts.take(2).toList()).queryParameters.containsKey('waypoints'), isFalse);
  });

  test('GPX: gültige Spur mit allen Punkten, Name sicher', () {
    final g = RouteExport.gpx(c, pts);
    expect(g, startsWith('<?xml'));
    expect('<trkpt '.allMatches(g).length, 50);
    expect(g, contains('Anna &lt;&amp;&gt;'));
    expect(g, contains('&quot;Runde&quot;'));
    expect(g, contains('<time>${t0.toUtc().toIso8601String()}</time>'));
    expect(RouteExport.fileName(c), '2026-12-13 Anna & Rax Runde.gpx');
  });
}
