// Bildschirmfotos zu 0.23.0 (nicht Teil von CI):
//   flutter test tool/shots/v023_shots_test.dart   → build/shots/v023-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/fall_screen.dart';
import 'package:mom_watch/screens/help_screen.dart';
import 'package:mom_watch/screens/qr.dart';
import 'package:mom_watch/screens/safe_zones_screen.dart';
import 'package:mom_watch/screens/trip_new_screen.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/outbox.dart';
import 'package:mom_watch/services/safe_zones.dart';

import 'shots_test.dart' as base;

final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// Eigene Tour „Arbeitsweg“ (wie auf Christophs Bild), täglicher Check-in erst am Abend.
Map<String, dynamic> mineOnly() {
  final s = base.state(busy: false, mine: false);
  return {
    ...s,
    'checkin': {
      ...base.trip('m1', 'Christoph', 'sonstiges', '', 20, 25, nets: 'Familie'),
      'activity_label': 'Arbeitsweg', 'emoji': '🚗', 'title': 'Arbeitsweg', 'loc_every': 15,
      'acks': [{'id': 'b', 'name': 'Brigitte'}], 'companions': [{'id': 'b', 'name': 'Brigitte'}],
    },
    'daily': {
      'plan': {'times': ['20:00']}, 'open': null,
      'next': DateTime.now().add(const Duration(hours: 5)).millisecondsSinceEpoch ~/ 1000, 'upcoming': [],
    },
    'daily_board': [
      {'id': 'me', 'name': 'Christoph', 'phone': '', 'kind': 'kind', 'me': true, 'paused': false, 'today': [], 'latest': null, 'week': []},
    ],
  };
}

Future<Map<String, dynamic>> mock(String m, String path, Map<String, dynamic>? b) async {
  if (path == '/state') return mineOnly();
  if (path == '/networks') {
    return {
      'networks': [
        {
          'id': 'n1', 'name': 'Familie', 'role': 'founder', 'can_manage': true, 'open_invites': 0,
          'members': [
            {'id': 'me', 'name': 'Christoph', 'role': 'founder', 'kind': 'kid', 'me': true},
            {'id': 'b', 'name': 'Brigitte', 'role': 'member', 'kind': 'kid'},
            {'id': 'a', 'name': 'Anna', 'role': 'member', 'kind': 'kid'},
            {'id': 'm', 'name': 'Mama', 'role': 'member', 'kind': 'mama'},
          ],
        },
      ],
    };
  }
  if (path == '/help') {
    return {
      'admin': true,
      'inbox': [
        {'id': 'h0', 'question': 'Kann ich eine Tour für morgen vormerken?', 'from': 'Anna', 'at': now - 900, 'answer': null},
        {'id': 'h1', 'question': 'Ist da jemand?', 'from': 'Brigitte', 'at': now - 86400, 'answer': 'Ja, ich 🙂', 'by': 'Christoph'},
        {'id': 'h2', 'question': 'Test miau', 'from': 'Christoph', 'at': now - 90000, 'answer': 'wuff', 'by': 'Christoph'},
      ],
      'mine': [],
    };
  }
  return base.mock(m, path, b);
}

void main() {
  base.main(); // Schriften laden (setUpAll) – die Fotos von dort entstehen dabei mit

  testWidgets('v023', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = mock;
    await base.shot(t, 'v023-1-uebersicht-eigene-tour', base.HomeShellForShots(), b: Brightness.dark);

    // Verlängern mit eigener Zeit
    await base.shot(t, 'v023-2-verlaengern', Builder(builder: (c) {
      WidgetsBinding.instance.addPostFrameCallback((_) => askReason(c, extend: true, deadline: DateTime.now().add(const Duration(minutes: 25))));
      return const Scaffold();
    }), b: Brightness.dark);

    // Unterwegs melden: wer ist dabei, Standort
    await base.shot(t, 'v023-3-unterwegs-melden', TripNewScreen(networks: [Network('n1', 'Familie', 'founder', 4)]));

    // Ohne Netz
    await Outbox.add('finish', {'id': 'm1'}, 'Bin angekommen');
    await Outbox.add('chat', {'chat': 'n-n1', 'text': 'Bin gleich da'}, 'Nachricht: „Bin gleich da“');
    await base.shot(t, 'v023-4-ohne-netz', base.HomeShellForShots(), b: Brightness.dark);
    Outbox.items.value = const [];
    Outbox.online.value = true;

    // QR-Einladung
    await base.shot(t, 'v023-5-qr-einladung', Builder(builder: (c) {
      WidgetsBinding.instance.addPostFrameCallback((_) => showInviteQr(c, link: 'https://mom.2442.io/einladung/AbCdEfGhIjKlMnOpQrStUvWx', network: 'Familie', shareText: ''));
      return const Scaffold();
    }));

    await base.shot(t, 'v023-6-hilfe', const HelpScreen(), b: Brightness.dark);

    SafeZones.zones.value = const [SafeZone('Zuhause', 47, 15, 150), SafeZone('Elternhaus', 47.1, 15.2, 300)];
    await base.shot(t, 'v023-7-sichere-orte', const SafeZonesScreen());

    FallAlarm.deadline.value = DateTime.now().add(const Duration(seconds: 38));
    await base.shot(t, 'v023-8-sturz', const FallScreen());
    FallAlarm.deadline.value = null;
  });
}
