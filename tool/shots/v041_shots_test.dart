// Bildschirmfotos zu 0.41.0 (nicht Teil von CI): Fehler-Log und Karte ohne Weg.
//   flutter test tool/shots/v041_shots_test.dart   → build/shots/v041-*.png
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mom_watch/screens/log_screen.dart';
import 'package:mom_watch/screens/trip_map.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/app_log.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/track.dart';

import 'shots_test.dart' as base;

final _somewhere = () {
  final r = jsonDecode(File('tool/shots/tiles/route-hochschwab.json').readAsStringSync()) as List;
  final p = r[r.length ~/ 2] as List;
  return LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble());
}();

void main() {
  setUpAll(() async {
    await base.setUp();
    TripMap.debugTileDir = 'tool/shots/tiles';
  });

  testWidgets('v041', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 915 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = (m, p, b) async => p.contains('/track') ? {'points': [], 'keep_days': 90} : base.mock(m, p, b);

    final start = DateTime(2026, 12, 27, 14, 8);
    LogEntry e(int min, int sec, LogLevel l, String a, String x) => LogEntry(start.add(Duration(minutes: min, seconds: sec)), l, a, x);
    AppLog.entries.value = [
      e(-1, 2, LogLevel.info, 'App', 'Gestartet: 0.41.0 (v240), android'),
      e(0, 1, LogLevel.info, 'Tour', 'Eigene Tour offen: auto, Standort live'),
      e(0, 2, LogLevel.info, 'GPS', 'Ortung gestartet, Messung alle 25 s'),
      e(0, 6, LogLevel.info, 'GPS', 'Standort gesendet, ±14 m'),
      e(0, 40, LogLevel.info, 'App', 'Im Hintergrund'),
      e(4, 11, LogLevel.warn, 'Netz', 'Server nicht erreichbar: TimeoutException nach 20 s'),
      e(4, 11, LogLevel.warn, 'GPS', 'Standort nicht gesendet: Keine Verbindung zum Server.'),
      e(4, 52, LogLevel.info, 'Netz', 'Server wieder erreichbar'),
      e(4, 52, LogLevel.info, 'GPS', 'Standort gesendet, ±9 m, 1840 m weiter'),
      e(60, 3, LogLevel.info, 'GPS', 'Ortung beendet: 131 Punkte gemessen, 118 gesendet'),
    ];
    final c = Checkin.fromJson({
      'id': '0123456789abcdef', 'activity': 'auto', 'traveler': 'col', 'traveler_id': 'm1', 'status': 'done',
      'started_at': start.millisecondsSinceEpoch ~/ 1000, 'deadline': start.millisecondsSinceEpoch ~/ 1000 + 3600,
      'ended_at': start.millisecondsSinceEpoch ~/ 1000 + 3600,
    });
    Track.debugSet(c.id, [TrackPoint(start, _somewhere)]);
    // Kacheln laden echte Dateien: einmal vorab zeigen und warten
    await t.pumpWidget(MaterialApp(home: TripMapScreen(checkin: c, myId: 'm1')));
    for (var i = 0; i < 20; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 100));
    }
    for (final (n, b) in [('hell', Brightness.light), ('dunkel', Brightness.dark)]) {
      await base.shot(t, 'v041-1-kein-weg-$n', TripMapScreen(checkin: c, myId: 'm1'), b: b);
      await base.shot(t, 'v041-2-log-alles-$n', LogScreen(from: start.subtract(const Duration(minutes: 5)), to: start.add(const Duration(minutes: 65))), b: b);
      await base.shot(t, 'v041-3-log-probleme-$n', const LogScreen(), b: b);
    }
    I18n.lang.value = 'en';
    await base.shot(t, 'v041-4-no-route-en', TripMapScreen(checkin: c, myId: 'm1'));
    I18n.lang.value = 'de';
  });
}
