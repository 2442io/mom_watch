// Bildschirmfotos zu 0.25.0 (nicht Teil von CI):
//   flutter test tool/shots/v025_shots_test.dart   → build/shots/v025-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/loud_alarm_screen.dart';
import 'package:mom_watch/screens/settings_screen.dart';
import 'package:mom_watch/screens/traveler_home.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/loud_alarm.dart';

import 'shots_test.dart' as base;

const offen = AlarmSetup(ringer: 0, alarmVolume: 4, alarmMax: 15, battery: false, dndAccess: false, maker: 'samsung');
const fertig = AlarmSetup(ringer: 0, alarmVolume: 15, alarmMax: 15, battery: true, dndAccess: true, channelBypassDnd: true, maker: 'samsung');

void main() {
  setUpAll(() async {
    await base.setUp();
  });

  testWidgets('v025', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = (m, p, b) => base.mock(m, p, b, busy: false, mine: false);

    AlarmSetup.debugOverride = offen;
    t.view.physicalSize = const Size(412 * 2.5, 1500 * 2.5); // ganze Seite
    await base.shot(t, 'v025-1-lauter-alarm-offen', const LoudAlarmScreen());
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    await base.shot(t, 'v025-3-uebersicht-hinweis', base.HomeShellForShots());

    Api.instance.role = 'mama';
    Api.mock = (m, p, b) async => p == '/state'
        ? {
            ...base.state(busy: false, mine: false),
            'me': {'id': 'mama', 'name': 'Mama', 'role': 'mama', 'phone': ''},
            'family': [{'name': 'Christoph', 'phone': '+43 660 1'}],
          }
        : base.mock(m, p, b);
    await base.shot(t, 'v025-4-mama-hinweis', TravelerHome(onUnpair: () {}));
    Api.instance.role = 'kind';
    Api.mock = (m, p, b) => base.mock(m, p, b, busy: false, mine: false);

    AlarmSetup.debugOverride = fertig;
    loudAlarmState.value = fertig;
    await base.shot(t, 'v025-2-lauter-alarm-fertig', const LoudAlarmScreen());
    await base.shot(t, 'v025-5-einstellungen', SettingsScreen(onUnpair: () {}));

    AlarmSetup.debugOverride = offen;
    await base.shot(t, 'v025-6-lauter-alarm-dunkel', const LoudAlarmScreen(), b: Brightness.dark);
    // „Nochmal erinnern“ auf der eigenen Tour (noch niemand hat bestätigt)
    AlarmSetup.debugOverride = fertig;
    loudAlarmState.value = fertig;
    Api.mock = (m, p, b) => base.mock(m, p, b, busy: false, mine: true);
    t.view.physicalSize = const Size(412 * 2.5, 1250 * 2.5);
    await base.shot(t, 'v025-8-nochmal-erinnern', base.HomeShellForShots());
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    Api.instance.role = 'mama';
    Api.mock = (m, p, b) async => p == '/state'
        ? {
            ...base.state(busy: false, mine: false),
            'me': {'id': 'mama', 'name': 'Mama', 'role': 'mama', 'phone': ''},
            'family': [{'name': 'Christoph', 'phone': '+43 660 1'}],
            'checkin': {...base.trip('m2', 'Mama', 'spazieren', '', 4, 56), 'nudge_at': base.now + 120},
          }
        : base.mock(m, p, b);
    await base.shot(t, 'v025-9-mama-erinnern', TravelerHome(onUnpair: () {}));
    Api.instance.role = 'kind';
    AlarmSetup.debugOverride = offen;
    I18n.lang.value = 'en';
    await base.shot(t, 'v025-7-loud-alarm-en', const LoudAlarmScreen());
    I18n.lang.value = 'de';
  });
}
