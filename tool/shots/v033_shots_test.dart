// Bildschirmfotos zu 0.33.0 – Weg im Verlauf, Folgen, Mein Standort (nicht Teil von CI):
//   flutter test tool/shots/v033_shots_test.dart   → build/shots/v033-*.png
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mom_watch/main.dart';
import 'package:mom_watch/screens/history_screen.dart';
import 'package:mom_watch/screens/trip_map.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/track.dart';

import 'shots_test.dart' as base;
import 'v024_shots_test.dart' as v024;

final _route = [
  for (final p in jsonDecode(File('tool/shots/tiles/route-hochschwab.json').readAsStringSync()) as List)
    LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble())
];

List<Map<String, dynamic>> _points(double part, int minutes, int endAt) {
  final n = (_route.length * part).round().clamp(2, _route.length);
  return [
    for (var i = 0; i < n; i++)
      {'at': endAt - ((n - 1 - i) * minutes * 60 ~/ (n - 1)), 'lat': _route[i].latitude, 'lng': _route[i].longitude, 'acc': i == n - 1 ? 25.0 : 8.0}
  ];
}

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

  testWidgets('v033', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';

    // Verlauf: Touren mit gespeichertem Weg haben „Weg“
    final sat = DateTime.now().subtract(Duration(days: DateTime.now().weekday + 1)); // letzter Samstag
    final hike = {
      ...v024.done('g', 'Anna', 'wandern', 'Hochschwab über die Häuselalm', DateTime(sat.year, sat.month, sat.day, 8, 10), min: 290),
      'loc_every': 0, 'has_track': true,
    };
    Future<Map<String, dynamic>> hist(String m, String p, Map<String, dynamic>? b) async {
      if (p.startsWith('/history')) {
        final r = await v024.mock(m, p, b);
        final periods = (r['periods'] as List).cast<Map<String, dynamic>>();
        for (final per in periods) {
          per['items'] = [
            for (final it in (per['items'] as List).cast<Map<String, dynamic>>())
              if (it['id'] == 'g') hike else {...it, 'has_track': it['id'] == 'a' || it['id'] == 'd'},
          ];
        }
        // die Wanderung in die letzte Woche
        (periods[1]['items'] as List).insert(0, hike);
        periods[1]['count'] = (periods[1]['items'] as List).length;
        periods[2]['items'] = [];
        periods[2]['count'] = 0;
        return r;
      }
      if (p.contains('/track')) {
        final endAt = (hike['ended_at'] as int) - 15 * 60;
        return {'points': _points(1, 250, endAt), 'open': false, 'keep_days': 30};
      }
      return v024.mock(m, p, b);
    }

    Api.mock = hist;
    await _shot(t, 'v033-1-verlauf-weg', const HistoryScreen());

    // Weg im Verlauf: ganze Route, ich als blauer Punkt beim Parkplatz
    final c = Checkin.fromJson(hike);
    TripMapScreen.debugMe = const LatLng(47.6352, 15.1652);
    Track.debugSet(c.id, const []);
    await _shot(t, 'v033-2-weg-nachgehen', TripMapScreen(checkin: c));
    Track.debugSet(c.id, const []);
    await _shot(t, 'v033-3-weg-dunkel', TripMapScreen(checkin: c), b: Brightness.dark);

    // Live-Karte: Folgen an, ich in der Nähe
    final live = {
      ...base.trip('o2', 'Anna', 'wandern', 'Hochschwab über die Häuselalm', 150, 95, nets: 'Wanderfreunde'),
      'loc_at': base.now - 60, 'loc_every': 0,
    };
    Api.mock = (m, p, b) async {
      if (p.contains('/track')) return {'points': _points(.62, 140, base.now - 60), 'open': true, 'keep_days': 30};
      return base.mock(m, p, b);
    };
    final cl = Checkin.fromJson(live);
    TripMapScreen.debugMe = const LatLng(47.6300, 15.1570);
    TripMapScreen.debugFollow = true;
    Track.debugSet(cl.id, const []);
    await _shot(t, 'v033-4-live-folgen', TripMapScreen(checkin: cl));
    TripMapScreen.debugFollow = false;

    I18n.lang.value = 'en';
    Api.mock = hist;
    TripMapScreen.debugMe = const LatLng(47.6352, 15.1652);
    Track.debugSet(c.id, const []);
    await _shot(t, 'v033-5-route-en', TripMapScreen(checkin: Checkin.fromJson(hike)));
    I18n.lang.value = 'de';
    TripMapScreen.debugMe = null;
  });
}
