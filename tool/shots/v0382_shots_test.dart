// Bildschirmfotos zu 0.38.2 (nicht Teil von CI): Verlauf in der Übersicht mit „Weg“ (Antippen → Karte).
//   flutter test tool/shots/v0382_shots_test.dart   → build/shots/v0382-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/steps_screen.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/steps.dart';

import 'shots_test.dart' as base;

void main() {
  setUpAll(base.setUp);

  Map<String, dynamic> withRecent({required bool track}) {
    final s = base.state(busy: false, mine: false);
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    Map<String, dynamic> r(String id, String who, String act, int agoH, int minutes, {Map<String, dynamic>? meters, bool t = true}) => {
          ...base.trip(id, who, act, '', 60 * agoH, -60 * agoH + minutes, status: 'done'),
          'link': null,
          'ended_at': now - 60 * 60 * agoH + minutes * 60,
          ...?meters,
          if (track && t) 'has_track': true,
        };
    s['recent'] = [
      r('h1', 'col', 'gassi', 1, 39, meters: {'battery_start': 80, 'battery_end': 75, 'steps': 2004}),
      r('h2', 'col', 'einkaufen', 7, 32, meters: {'battery_start': 64, 'battery_end': 62, 'steps': 511}),
      r('h3', 'Mama', 'spazieren', 22, 29, t: false),
      r('h4', 'Brigitte', 'gassi', 96, 29),
    ];
    return s;
  }

  testWidgets('v0382', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 1700 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Steps.debugStatus = const StepStatus(available: true, granted: true);
    StepsTodayCard.debugToday = 5567;
    for (final (name, track, b) in [
      ('v0382-1-vorher', false, Brightness.dark),
      ('v0382-2-nachher', true, Brightness.dark),
      ('v0382-3-nachher-hell', true, Brightness.light),
    ]) {
      Api.mock = (m, p, body) async => p == '/state' ? withRecent(track: track) : base.mock(m, p, body);
      Api.instance.last = null;
      await base.shot(t, name, base.HomeShellForShots(), b: b);
    }
    Steps.debugStatus = null;
    StepsTodayCard.debugToday = null;
  });
}
