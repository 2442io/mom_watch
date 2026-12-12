// Bildschirmfotos zu 0.25.1 (nicht Teil von CI): einfache App (Mama) vorher/nachher, Bestätigen aus der Meldung.
//   flutter test tool/shots/v0251_shots_test.dart   → build/shots/v0251-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/child_home.dart';
import 'package:mom_watch/screens/daily_checkin_screen.dart';
import 'package:mom_watch/screens/emergency_screen.dart';
import 'package:mom_watch/screens/help_screen.dart';
import 'package:mom_watch/screens/settings_screen.dart';
import 'package:mom_watch/screens/traveler_home.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/models.dart';

import 'daily_shots_test.dart' as daily;
import 'shots_test.dart' as base;

Future<void> mamaScreens(WidgetTester t, String tag) async {
  Api.instance.role = 'mama';
  Api.mock = (m, p, b) async => p == '/state' ? daily.mamaState() : (p == '/help' ? {'admin': false, 'inbox': [], 'mine': []} : {});
  Api.instance.last = AppState.fromJson(daily.mamaState());
  await base.shot(t, 'v0251-$tag-1-start', TravelerHome(onUnpair: () {}));
  Api.mock = (m, p, b) async => p == '/state'
      ? {...daily.mamaState(), 'checkin': {...base.trip('m2', 'Mama', 'spazieren', '', 20, 40), 'acks': [{'id': 'c', 'name': 'Christoph'}]}}
      : {};
  await base.shot(t, 'v0251-$tag-2-unterwegs', TravelerHome(onUnpair: () {}));
  Api.mock = (m, p, b) async => p == '/state' ? daily.mamaState() : (p == '/help' ? {'admin': false, 'inbox': [], 'mine': []} : {});
  await base.shot(t, 'v0251-$tag-3-einstellungen', SettingsScreen(onUnpair: () {}));
  await base.shot(t, 'v0251-$tag-4-hilfe', const HelpScreen());
  await base.shot(t, 'v0251-$tag-5-notruf',
      EmergencyScreen(family: [FamilyContact.fromJson({'name': 'Christoph', 'phone': '+43 660 2', 'role': 'kind'})], onSos: (_) async {}));
  final due = DailySlot('s', DateTime.now().copyWith(hour: 9, minute: 0), 'open', null, null, false, null);
  await base.shot(t, 'v0251-$tag-6-checkin', DailyCheckinScreen(slot: due));
  Api.instance.role = 'kind';
}

void main() {
  setUpAll(() async {
    await base.setUp();
  });

  testWidgets('v0251', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';

    base.noSenior = true;
    await mamaScreens(t, 'vorher');
    base.noSenior = false;
    await mamaScreens(t, 'nachher');

    // Meldung „Anna ist unterwegs“ angetippt → gleich die Seite zum Bestätigen
    Api.mock = (m, p, b) => base.mock(m, p, b, busy: true, mine: false);
    Api.instance.last = AppState.fromJson(base.state(busy: true, mine: false));
    await base.shot(t, 'v0251-7-bestaetigen', const TripConfirmScreen(checkinId: 'o2'));
    await base.shot(t, 'v0251-8-bestaetigen-dunkel', const TripConfirmScreen(checkinId: 'o2'), b: Brightness.dark);
    // nach „Gesehen“
    Map<String, dynamic> acked() {
      final st = base.state(busy: true, mine: false);
      for (final o in st['open'] as List) {
        if (o['id'] == 'o2') o['acks'] = [{'id': 'me', 'name': 'Christoph'}];
      }
      return st;
    }
    Api.mock = (m, p, b) async => p == '/state' ? acked() : {};
    Api.instance.last = AppState.fromJson(acked());
    await base.shot(t, 'v0251-9-danke', const TripConfirmScreen(checkinId: 'o2'));
  });
}
