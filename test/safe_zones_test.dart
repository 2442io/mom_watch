import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mom_watch/services/safe_zones.dart';

Position _p(double lat, double lng, {double acc = 10}) => Position(
    latitude: lat, longitude: lng, timestamp: DateTime.now(), accuracy: acc, altitude: 0, altitudeAccuracy: 0,
    heading: 0, headingAccuracy: 0, speed: 0, speedAccuracy: 0);

void main() {
  test('Sicherer Ort: erst weg, dann zurück → einmal ausgelöst', () async {
    final hits = <String>[];
    SafeZones.arrived = (id, z) async => hits.add('$id:${z.name}');
    SafeZones.zones.value = const [SafeZone('Zuhause', 47.0, 15.0, 150)];
    SafeZones.reset();

    await SafeZones.check('t1', _p(47.0, 15.0)); // Start zu Hause: nichts
    expect(hits, isEmpty);
    await SafeZones.check('t1', _p(47.01, 15.0)); // ~1,1 km weg
    await SafeZones.check('t1', _p(47.0005, 15.0)); // ~55 m: angekommen
    expect(hits, ['t1:Zuhause']);
    await SafeZones.check('t1', _p(47.0, 15.0)); // nur einmal pro Tour
    expect(hits.length, 1);

    // neue Tour startet am Ort: wieder erst nach dem Weggehen
    await SafeZones.check('t2', _p(47.0, 15.0));
    expect(hits.length, 1);
  });

  test('Sicherer Ort: ungenauer Standort löst nicht aus', () async {
    final hits = <String>[];
    SafeZones.arrived = (id, z) async => hits.add(id);
    SafeZones.zones.value = const [SafeZone('Zuhause', 47.0, 15.0, 150)];
    SafeZones.reset();
    await SafeZones.check('t', _p(47.02, 15.0));
    await SafeZones.check('t', _p(47.0, 15.0, acc: 400));
    expect(hits, isEmpty);
  });
}
