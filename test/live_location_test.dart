import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/app_log.dart';
import 'package:mom_watch/services/location_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// GPS ohne Handy: zählt, wie oft der Strom geöffnet wurde und ob er noch läuft.
class FakeGps extends GeolocatorPlatform {
  final open = <StreamController<Position>>[];
  Completer<Position>? fix; // gesetzt: getCurrentPosition wartet darauf
  bool get running => open.isNotEmpty && open.last.hasListener;
  int get listeners => open.where((c) => c.hasListener).length;

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => LocationPermission.whileInUse;
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings, String? requestId}) =>
      fix?.future ?? Future.value(pos(0));
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    final c = StreamController<Position>();
    open.add(c);
    return c.stream;
  }
}

Position pos(int i) => Position(
    latitude: 48.2 + i / 100, longitude: 16.4, timestamp: DateTime.now().add(Duration(seconds: i)), accuracy: 10,
    altitude: 0, altitudeAccuracy: 0, heading: 0, headingAccuracy: 0, speed: 15, speedAccuracy: 0);

const _trip = '0123456789abcdef';
Map<String, dynamic> _state({required bool trip}) {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return {
    'role': 'kind',
    'me': {'id': 'm1', 'name': 'Christoph'},
    if (trip)
      'checkin': {'id': _trip, 'activity': 'auto', 'status': 'active', 'started_at': now, 'deadline': now + 3600, 'loc_every': 0},
  };
}

http.Response _json(Object o, [int status = 200]) =>
    http.Response(jsonEncode(o), status, headers: {'content-type': 'application/json; charset=utf-8'});

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeGps gps;
  late int sent; // Punkte, die beim Server angekommen sind

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'server': 'https://mom.example.invalid', 'token': 'abc', 'role': 'kind',
      // Stand von VOR der Tour
      'state_cache': jsonEncode(_state(trip: false)), 'state_cache_at': DateTime.now().millisecondsSinceEpoch,
    });
    GeolocatorPlatform.instance = gps = FakeGps();
    sent = 0;
    Api.instance.last = null;
    await Api.instance.load();
  });
  tearDown(LiveLocation.stop);

  Future<void> withServer(Future<http.Response> Function(http.Request) handler, Future<void> Function() body) =>
      http.runWithClient(body, () => MockClient((r) async {
            if (r.url.path.contains('/e2e/')) return _json({'error': 'gibt es nicht'}, 404);
            if (r.url.path.endsWith('/location')) sent++;
            return handler(r);
          }));

  Future<void> start() => Api.instance.startTrip(activity: 'auto', until: DateTime.now().add(const Duration(hours: 1)));

  test('Funkloch direkt nach dem Losfahren: GPS läuft weiter', () async {
    var offline = false;
    await withServer((r) async {
      if (offline) throw http.ClientException('kein Netz');
      return _json(_state(trip: true));
    }, () async {
      gps.fix = Completer(); // noch kein Satellit gefunden
      final started = start();
      await settle();
      gps.fix!.complete(pos(0));
      gps.fix = Completer();
      await started;
      await settle();
      expect(gps.running, isTrue);
      offline = true;
      await Api.instance.state(); // zeigt den gespeicherten Stand
      await settle();
      expect(gps.running, isTrue, reason: 'der gespeicherte Stand darf die Ortung nicht beenden');
      offline = false;
      gps.open.last.add(pos(1));
      await settle();
      expect(sent, greaterThan(0));
    });
  });

  test('Verspätete Antwort von vor dem Start beendet die Ortung nicht', () async {
    final old = Completer<http.Response>();
    await withServer((r) async => r.url.path.endsWith('/state') ? old.future : _json(_state(trip: true)), () async {
      final poll = Api.instance.state();
      await settle();
      await start();
      await settle();
      expect(gps.running, isTrue);
      old.complete(_json(_state(trip: false)));
      final s = await poll;
      await settle();
      expect(s.checkin?.id, _trip);
      expect(gps.running, isTrue);
    });
  });

  test('Abgebrochener Strom wird bei sichtbarer App neu geöffnet und liefert weiter', () async {
    await withServer((r) async => _json(_state(trip: true)), () async {
      await start();
      await settle();
      gps.open.last.addError(const LocationServiceDisabledException());
      await settle();
      final before = sent;
      await Api.instance.state();
      await settle();
      expect(gps.open.length, 2);
      expect(gps.listeners, 1, reason: 'der alte Strom ist geschlossen');
      LiveLocation.debugAgeLastSend();
      gps.open.last.add(pos(1));
      await settle();
      expect(sent, greaterThan(before));
    });
  });

  test('Zwei Stände kurz hintereinander starten nur eine Ortung', () async {
    Future<void> send(String id, Position p) async {}
    await Future.wait([LiveLocation.follow(_trip, send), LiveLocation.follow(_trip, send)]);
    expect(gps.open.length, 1);
    await LiveLocation.stop();
    expect(gps.running, isFalse);
  });

  test('Beendet der Server die Tour, endet die Ortung, und das Log sagt wie viele Punkte es waren', () async {
    var trip = true;
    await withServer((r) async => _json(_state(trip: trip)), () async {
      await start();
      await settle();
      expect(sent, 1); // erste Messung
      trip = false;
      await Api.instance.state();
      await settle();
      expect(gps.running, isFalse);
      expect(AppLog.entries.value.map((e) => e.text), contains('Ortung beendet: 0 Punkte gemessen, 1 gesendet'));
    });
  });
}
