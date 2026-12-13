// Bildschirmfotos zu 0.32.0 – Teilen-Knopf (nicht Teil von CI):
//   flutter test tool/shots/v032_shots_test.dart   → build/shots/v032-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/child_home.dart';
import 'package:mom_watch/screens/traveler_home.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/trip_share.dart';

import 'daily_shots_test.dart' as daily;
import 'shots_test.dart' as base;

/// Wie der Text in WhatsApp/Signal ankommt (neutrale Sprechblase, kein Nachbau einer fremden App).
Widget preview(String title, List<String> texts) => Builder(builder: (context) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          for (final s in texts)
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                margin: const EdgeInsets.only(bottom: 14, left: 40),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: dark ? const Color(0xFF1F4D3A) : const Color(0xFFDDF5E6),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(s, style: const TextStyle(fontSize: 16, height: 1.35)),
              ),
            ),
        ]),
      );
    });

void main() {
  setUpAll(() async {
    await base.setUp();
  });

  testWidgets('v032', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 1180 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';

    // 1) Eigene Tour: „Teilen (WhatsApp, Signal …)“ unter Verlängern/Abbrechen
    for (final (tag, lang) in [('', 'de'), ('en-', 'en')]) {
      I18n.lang.value = lang;
      Api.mock = (m, p, b) => base.mock(m, p, b, busy: false, mine: true);
      Api.instance.last = AppState.fromJson(base.state(busy: false, mine: true));
      await base.shot(t, 'v032-${tag}1-eigene-tour', base.HomeShellForShots());
    }
    I18n.lang.value = 'de';
    Api.mock = (m, p, b) => base.mock(m, p, b, busy: false, mine: true);
    await base.shot(t, 'v032-2-eigene-tour-dunkel', base.HomeShellForShots(), b: Brightness.dark);

    // 2) Tour von jemand anderem: runder Teilen-Knopf neben Anrufen, Tour, Karte
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    Api.mock = (m, p, b) => base.mock(m, p, b, busy: true, mine: false);
    Api.instance.last = AppState.fromJson(base.state(busy: true, mine: false));
    await base.shot(t, 'v032-3-andere-tour', const TripConfirmScreen(checkinId: 'o2'));

    // 3) Einfache App (Mama): großer Knopf „Teilen“
    t.view.physicalSize = const Size(412 * 2.5, 1000 * 2.5);
    Api.instance.role = 'mama';
    Api.mock = (m, p, b) async => p == '/state'
        ? {...daily.mamaState(), 'checkin': {...base.trip('m2', 'Mama', 'spazieren', '', 20, 40), 'acks': [{'id': 'c', 'name': 'Christoph'}]}}
        : {};
    Api.instance.last = AppState.fromJson(daily.mamaState());
    await base.shot(t, 'v032-4-mama', TravelerHome(onUnpair: () {}));
    Api.instance.role = 'kind';

    // 4) So kommt der Text an
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    final st = AppState.fromJson(base.state(busy: true, mine: true));
    final mine = st.checkin!;
    final anna = st.open.firstWhere((c) => c.id == 'o2');
    final late = Checkin.fromJson({...base.trip('o3', 'Mama', 'spazieren', '', 90, -25, status: 'escalated'), 'link': null, 'loc_at': base.now - 1500})
      ..mapUrl = 'https://www.google.com/maps/search/?api=1&query=47.07,15.44';
    await base.shot(t, 'v032-5-text', preview('So kommt es an', [
      tripShareText(mine, own: true),
      tripShareText(anna, myId: 'me'),
      tripShareText(late, myId: 'me'),
    ]));
    I18n.lang.value = 'en';
    await base.shot(t, 'v032-en-5-text', preview('How it arrives', [
      tripShareText(mine, own: true),
      tripShareText(late, myId: 'me'),
    ]));
    I18n.lang.value = 'de';
  });
}
