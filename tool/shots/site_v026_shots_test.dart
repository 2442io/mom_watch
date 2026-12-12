// Bilder für den Abschnitt „Neu“ der Webseite zu 0.26.1 (nicht Teil von CI):
//   flutter test tool/shots/site_v026_shots_test.dart → build/shots/site-*.png
//   danach: python3 tool/shots/to_webp.py (420×909 WebP nach website/public/assets/)
// Kartenkacheln: echte OpenStreetMap-Kacheln (© OpenStreetMap-Mitwirkende) in tool/shots/tiles/14.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mom_watch/main.dart';
import 'package:mom_watch/screens/child_home.dart';
import 'package:mom_watch/screens/loud_alarm_screen.dart';
import 'package:mom_watch/screens/traveler_home.dart';
import 'package:mom_watch/screens/trip_map.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/loud_alarm.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/track.dart';

import 'daily_shots_test.dart' as daily;
import 'shots_test.dart' as base;

final _route = [
  for (final p in jsonDecode(File('tool/shots/tiles/route-hochschwab.json').readAsStringSync()) as List)
    LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble())
];

List<Map<String, dynamic>> _points(double part, int minutes) {
  final n = (_route.length * part).round().clamp(2, _route.length);
  final end = base.now - 120;
  return [
    for (var i = 0; i < n; i++)
      {'at': end - ((n - 1 - i) * minutes * 60 ~/ (n - 1)), 'lat': _route[i].latitude, 'lng': _route[i].longitude, 'acc': i == n - 1 ? 25.0 : 8.0}
  ];
}

Future<void> _mapShot(WidgetTester t, String name, Widget w) async {
  final key = GlobalKey();
  await t.pumpWidget(RepaintBoundary(
    key: key,
    child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(Brightness.light), home: w),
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

const _fertig = AlarmSetup(ringer: 0, alarmVolume: 15, alarmMax: 15, battery: true, dndAccess: true, channelBypassDnd: true, maker: 'samsung');

void main() {
  setUpAll(() async {
    await base.setUp();
    TripMap.debugTileDir = 'tool/shots/tiles';
  });

  testWidgets('site v026', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    for (final lang in ['de', 'en']) {
      I18n.lang.value = lang;
      final en = lang == 'en';

      // Karte mit Route
      final anna = {
        ...base.trip('o2', 'Anna', 'wandern', en ? 'Hochschwab via Häuselalm' : 'Hochschwab über die Häuselalm', 150, 95, nets: en ? 'Hiking friends' : 'Wanderfreunde'),
        'loc_at': base.now - 120,
        'loc_every': 0,
      };
      final pts = _points(.78, 140);
      Api.mock = (m, p, b) async => p.contains('/track') ? {'points': pts, 'open': true} : base.mock(m, p, b);
      Track.debugSet('o2', const []);
      await _mapShot(t, 'site-map-$lang', TripMapScreen(checkin: Checkin.fromJson(anna)));

      // Lauter Alarm trotz Lautlos
      AlarmSetup.debugOverride = _fertig;
      loudAlarmState.value = _fertig;
      Api.mock = (m, p, b) => base.mock(m, p, b, busy: false, mine: false);
      await base.shot(t, 'site-loud-$lang', const LoudAlarmScreen());

      // Meldung antippen → gleich „Gesehen“
      Api.mock = (m, p, b) => base.mock(m, p, b, busy: true, mine: false);
      Api.instance.last = AppState.fromJson(base.state(busy: true, mine: false));
      await base.shot(t, 'site-confirm-$lang', const TripConfirmScreen(checkinId: 'o2'));

      // Einfache App für Mama: groß, mit „Nochmal erinnern“
      Api.instance.role = 'mama';
      Api.mock = (m, p, b) async => p == '/state'
          ? {...daily.mamaState(), 'checkin': {...base.trip('m2', 'Mama', 'spazieren', '', 4, 56), 'nudge_at': base.now + 120}}
          : {};
      await base.shot(t, 'site-mama-$lang', TravelerHome(onUnpair: () {}));
      Api.instance.role = 'kind';
    }
    I18n.lang.value = 'de';
  });
}
