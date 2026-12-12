// Bildschirmfotos zu 0.26.0 – Karte mit Route (nicht Teil von CI):
//   flutter test tool/shots/v026_shots_test.dart   → build/shots/v026-*.png
// Kartenkacheln: echte OpenStreetMap-Kacheln (© OpenStreetMap-Mitwirkende) in tool/shots/tiles/14,
// Route: Weg aus der Karte zum Hochschwab (tool/shots/tiles/route-hochschwab.json).
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mom_watch/main.dart';
import 'package:mom_watch/screens/trip_map.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/track.dart';

import 'shots_test.dart' as base;

final _route = [
  for (final p in jsonDecode(File('tool/shots/tiles/route-hochschwab.json').readAsStringSync()) as List)
    LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble())
];

/// Bisher gegangen: [part] des Wegs in [minutes] Minuten, letzter Punkt vor 2 Minuten.
List<Map<String, dynamic>> _points(double part, int minutes) {
  final n = (_route.length * part).round().clamp(2, _route.length);
  final end = base.now - 120;
  return [
    for (var i = 0; i < n; i++)
      {'at': end - ((n - 1 - i) * minutes * 60 ~/ (n - 1)), 'lat': _route[i].latitude, 'lng': _route[i].longitude, 'acc': i == n - 1 ? 25.0 : 8.0}
  ];
}

Map<String, dynamic> _anna({String status = 'active'}) => {
      ...base.trip('o2', 'Anna', 'wandern', 'Hochschwab über die Häuselalm', 150, 95, nets: 'Wanderfreunde', status: status),
      'loc_at': base.now - 120,
      'loc_every': 0,
    };

Future<void> _shot(WidgetTester t, String name, Widget w, {Brightness b = Brightness.light}) async {
  final key = GlobalKey();
  await t.pumpWidget(RepaintBoundary(
    key: key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: b == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      home: w,
    ),
  ));
  // Kacheln werden echt von der Platte gelesen: dazwischen echte Zeit vergehen lassen
  for (var i = 0; i < 30; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.runAsync(() async {
    final ro = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await ro.toImage(pixelRatio: 2.5);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory('build/shots').createSync(recursive: true);
    File('build/shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(() async {
    await base.setUp();
    TripMap.debugTileDir = 'tool/shots/tiles';
  });

  testWidgets('v026', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';

    var anna = _anna();
    var pts = _points(.78, 140);
    Future<Map<String, dynamic>> mock(String m, String p, Map<String, dynamic>? b, {bool mine = false}) async {
      if (p.startsWith('/checkins/') && p.contains('/track')) return {'points': pts, 'open': true};
      if (p == '/state') {
        final s = base.state(busy: true, mine: mine);
        return {
          ...s,
          'invites': [],
          'open': [anna, (s['open'] as List).first],
          if (mine) 'checkin': {...Map<String, dynamic>.from(s['checkin'] as Map), 'loc_at': base.now - 60, 'loc_every': 0, 'acks': [{'id': 'b', 'name': 'Anna'}]},
        };
      }
      return base.mock(m, p, b);
    }

    Api.mock = (m, p, b) => mock(m, p, b);
    Api.instance.last = null;
    t.view.physicalSize = const Size(412 * 2.5, 1420 * 2.5);
    await _shot(t, 'v026-1-uebersicht-karte', base.HomeShellForShots());
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);

    final c = Checkin.fromJson(anna);
    Track.debugSet(c.id, const []); // Karte lädt selbst über den Mock
    await _shot(t, 'v026-2-karte-gross', TripMapScreen(checkin: c));
    Track.debugSet(c.id, const []);
    await _shot(t, 'v026-3-karte-dunkel', TripMapScreen(checkin: c), b: Brightness.dark);

    // Eigene Tour: so sieht mein Netzwerk meinen Weg
    Api.mock = (m, p, b) => mock(m, p, b, mine: true);
    Api.instance.last = null;
    Track.debugSet('m1', const []);
    t.view.physicalSize = const Size(412 * 2.5, 1560 * 2.5);
    await _shot(t, 'v026-4-eigene-tour', base.HomeShellForShots());
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);

    // Alarm: keine Rückmeldung – Route rot, „Hinfahren“ rot
    anna = _anna(status: 'escalated');
    pts = _points(.9, 170);
    final ca = Checkin.fromJson(anna);
    Track.debugSet(ca.id, const []);
    Api.mock = (m, p, b) => mock(m, p, b);
    await _shot(t, 'v026-5-alarm-karte', TripMapScreen(checkin: ca));

    I18n.lang.value = 'en';
    anna = _anna();
    pts = _points(.78, 140);
    Track.debugSet(c.id, const []);
    await _shot(t, 'v026-6-map-en', TripMapScreen(checkin: Checkin.fromJson(anna)));
    I18n.lang.value = 'de';
  });
}
