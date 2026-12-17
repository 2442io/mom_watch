// Bildschirmfotos zu 0.37.0 (nicht Teil von CI): Einstellungen neu geordnet, „System“ heißt jetzt „Admin“.
//   flutter test tool/shots/v037_shots_test.dart   → build/shots/v037-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/admin_screen.dart';
import 'package:mom_watch/screens/settings_screen.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/models.dart';

import 'shots_test.dart' as base;

final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

Map<String, dynamic> admin() => {
      'me': 'me',
      'status': [
        {'label': 'Datenbank', 'ok': true, 'hint': 'MySQL verbunden'},
        {'label': 'Timer (Cron)', 'ok': true, 'hint': 'zuletzt vor 2 Min.'},
        {'label': 'Push an die Android-App', 'ok': true, 'hint': 'Firebase-Projekt momcare-ea02b'},
        {'label': 'Impressum', 'ok': false, 'hint': 'Für die öffentliche Webseite fehlt das Impressum.'},
      ],
      'admins': [
        {'id': 'me', 'name': 'Christoph', 'email': 'christoph@example.org', 'admin': true, 'sso': false},
        {'id': 'b', 'name': 'Brigitte', 'email': 'brigitte@example.org', 'admin': false, 'sso': false},
        {'id': 'd', 'name': 'Dominik', 'email': 'dominik@example.org', 'admin': false, 'sso': false},
      ],
      'fcm_project': 'momcare-ea02b',
      'fcm_client': '1:1234:android:abcd',
      'cron_cli': 'php /home/mom/weiche/cron.php prod',
      'cron_url': null,
      'version': '0.37.0 (v210)',
      'server_url': 'https://mom.2442.io',
      'github': {'token': true, 'repo': '2442io/mom_watch', 'status': 'Neueste App ist schon da.', 'ok': true, 'checked': now - 1800,
        'app': {'release': '0.37.0', 'build': 210}},
      'site': {'impressum': ''},
      'site_fields': [],
      'questions_open': 2,
      'ops': {'sent': 214, 'delivered_pct': 98, 'failed': 4, 'via_push': 171, 'via_ntfy': 39, 'devices': 7, 'devices_active_7d': 6,
        'devices_push': 5, 'members': 9, 'networks': 3, 'days': 30},
      'log': [
        {'type': 'trip_start', 'name': 'Mama', 'ok': true, 'detail': 'fcm', 'at': now - 600},
        {'type': 'daily', 'name': 'Dominik', 'ok': true, 'detail': 'ntfy', 'at': now - 3600},
      ],
    };

Future<Map<String, dynamic>> mock(String m, String p, Map<String, dynamic>? b) async {
  if (p.startsWith('/admin')) return admin();
  if (p == '/help') return {'admin': true, 'inbox': [], 'mine': []};
  return base.mock(m, p, b, busy: false, mine: false);
}

void main() {
  setUpAll(() async {
    await base.setUp();
  });

  testWidgets('v037', (t) async {
    Api.instance.token = 'x';
    Api.instance.role = 'kind';
    Api.mock = mock;
    Api.instance.last = AppState.fromJson(base.state(busy: false, mine: false));
    // ganze Seite auf einem Bild (lang)
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(412 * 2, 2300 * 2);
    final tag = const String.fromEnvironment('TAG', defaultValue: 'nachher');
    await base.shot(t, 'v037-$tag-1-einstellungen', SettingsScreen(onUnpair: () {}));
    await base.shot(t, 'v037-$tag-2-einstellungen-dunkel', SettingsScreen(onUnpair: () {}), b: Brightness.dark);
    await base.shot(t, 'v037-$tag-3-admin', const AdminScreen());
    I18n.lang.value = 'en';
    await base.shot(t, 'v037-$tag-4-settings-en', SettingsScreen(onUnpair: () {}));
    I18n.lang.value = 'de';
    // ohne Verwaltungsrechte
    Api.instance.last = AppState.fromJson({...base.state(busy: false, mine: false), 'me': {'id': 'me', 'name': 'Anna', 'role': 'kind', 'phone': '+43 660 1', 'is_admin': false}});
    await base.shot(t, 'v037-$tag-5-einstellungen-ohne-admin', SettingsScreen(onUnpair: () {}));
  });
}
