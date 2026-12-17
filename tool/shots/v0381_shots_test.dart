// Bildschirmfotos zu 0.38.1 (nicht Teil von CI): Lauter Alarm, Zeilen antippbar.
//   flutter test tool/shots/v0381_shots_test.dart   → build/shots/v0381-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/loud_alarm_screen.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/loud_alarm.dart';

import 'shots_test.dart' as base;

const fertig = AlarmSetup(ringer: 0, alarmVolume: 13, alarmMax: 15, battery: true, dndAccess: true, channelBypassDnd: true, maker: 'samsung');
const halb = AlarmSetup(ringer: 0, alarmVolume: 13, alarmMax: 15, battery: false, dndAccess: false, maker: 'samsung');

void main() {
  setUpAll(() async {
    await base.setUp();
  });

  testWidgets('v0381', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 1500 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = (m, p, b) => base.mock(m, p, b, busy: false, mine: false);

    AlarmSetup.debugOverride = fertig;
    loudAlarmState.value = fertig;
    await base.shot(t, 'v0381-1-lauter-alarm-antippbar', const LoudAlarmScreen(), b: Brightness.dark);
    await base.shot(t, 'v0381-2-lauter-alarm-hell', const LoudAlarmScreen());
    AlarmSetup.debugOverride = halb;
    await base.shot(t, 'v0381-3-teilweise-offen', const LoudAlarmScreen());
    AlarmSetup.debugOverride = fertig;
    I18n.lang.value = 'en';
    await base.shot(t, 'v0381-4-loud-alarm-en', const LoudAlarmScreen(), b: Brightness.dark);
    I18n.lang.value = 'de';
  });
}
