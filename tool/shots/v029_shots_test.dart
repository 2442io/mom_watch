// Bildschirmfotos zu 0.29.0 (nicht Teil von CI): mehr Aktivitäten (Gassi, Friseur, Kirche …).
//   flutter test tool/shots/v029_shots_test.dart   → build/shots/v029-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/traveler_home.dart';
import 'package:mom_watch/screens/trip_new_screen.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/outbox.dart';

import 'daily_shots_test.dart' as daily;
import 'shots_test.dart' as base;

Map<String, dynamic> gassi() => {
      ...base.state(busy: false, mine: false),
      'checkin': {...base.trip('m1', 'Christoph', 'gassi', 'Runde mit Bello', 10, 35), 'acks': [{'id': 'm', 'name': 'Mama'}]},
    };

void main() {
  setUpAll(() async {
    await base.setUp();
  });

  testWidgets('v029', (t) async {
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = base.mock;
    Api.instance.last = AppState.fromJson({'me': {'id': 'c', 'name': 'Christoph', 'role': 'kind'}, 'my_activities': [{'label': 'Auszeit', 'emoji': '🧘'}]});
    final nets = [Network('n1', 'Familie', 'founder', 5)];

    // Ganze Auswahl (hohes Bild, damit alle Kacheln drauf sind)
    t.view.physicalSize = const Size(412 * 2.5, 1180 * 2.5);
    await base.shot(t, 'v029-1-aktivitaeten', TripNewScreen(networks: nets));
    I18n.lang.value = 'en';
    await base.shot(t, 'v029-2-activities-en-dunkel', TripNewScreen(networks: nets), b: Brightness.dark);
    I18n.lang.value = 'de';

    // Mama: große Kacheln, nur Alltag
    Api.instance.role = 'mama';
    Outbox.online.value = true;
    Api.mock = (m, p, b) async => p == '/state' ? daily.mamaState() : (p == '/help' ? {'admin': false, 'inbox': [], 'mine': []} : {});
    Api.instance.last = AppState.fromJson(daily.mamaState());
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    await base.shot(t, 'v029-3-mama', TravelerHome(onUnpair: () {}));
    t.view.physicalSize = const Size(412 * 2.5, 1900 * 2.5);
    await base.shot(t, 'v029-4-mama-alle', TravelerHome(onUnpair: () {}));
    Api.instance.role = 'kind';

    // Unterwegs mit dem Hund: Pfoten neben den Fußspuren
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    Api.mock = (m, p, b) async => p == '/state' ? gassi() : base.mock(m, p, b);
    Api.instance.last = AppState.fromJson(gassi());
    await base.shot(t, 'v029-5-gassi-unterwegs', base.HomeShellForShots());
  });
}
