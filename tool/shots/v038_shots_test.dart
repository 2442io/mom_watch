// Bildschirmfotos zu 0.38.0 (nicht Teil von CI): „Ich bin unterwegs“ kompakter.
//   flutter test tool/shots/v038_shots_test.dart   → build/shots/v038-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/trip_new_screen.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/models.dart';

import 'shots_test.dart' as base;

Map<String, dynamic> _m(String id, String name, {bool me = false, String kind = 'kid'}) =>
    {'id': id, 'name': name, 'kind': kind, 'me': me, 'role': 'member'};

Future<Map<String, dynamic>> mock(String m, String p, Map<String, dynamic>? b) async {
  if (p == '/networks') {
    return {
      'networks': [
        {'id': 'n1', 'name': 'Familie', 'role': 'founder', 'members': [_m('c', 'Christoph', me: true), _m('b', 'Brigitte'), _m('d', 'Dominik'), _m('m', 'Mama', kind: 'mama')]},
        {'id': 'n2', 'name': 'Wanderfreunde', 'role': 'member', 'members': [_m('c', 'Christoph', me: true), _m('t', 'Thomas'), _m('s', 'Sabine')]},
        {'id': 'n3', 'name': 'Arbeit', 'role': 'member', 'members': [_m('c', 'Christoph', me: true), _m('k', 'Karin')]},
        {'id': 'n4', 'name': 'Laufrunde', 'role': 'member', 'members': [_m('c', 'Christoph', me: true), _m('l', 'Lukas')]},
      ]
    };
  }
  return base.mock(m, p, b, busy: false, mine: false);
}

void main() {
  setUpAll(() async {
    await base.setUp();
  });

  testWidgets('v038', (t) async {
    Api.instance.token = 'x';
    Api.instance.role = 'kind';
    Api.mock = mock;
    Api.instance.last = AppState.fromJson({
      'me': {'id': 'c', 'name': 'Christoph', 'role': 'kind'},
      'my_activities': [
        {'label': 'Auszeit', 'emoji': '🧘'},
        {'label': 'Dawin abholen', 'emoji': '😌'},
        {'label': 'Arbeitsweg', 'emoji': '📍'},
      ],
    });
    final nets = [
      Network('n1', 'Familie', 'founder', 4),
      Network('n2', 'Wanderfreunde', 'member', 3),
      Network('n3', 'Arbeit', 'member', 2),
      Network('n4', 'Laufrunde', 'member', 2),
    ];
    final name = const String.fromEnvironment('SHOT', defaultValue: 'nachher');
    t.view.devicePixelRatio = 2.5;

    // Ganzer Screen (so hoch, wie er ist) und was man ohne Scrollen sieht
    t.view.physicalSize = const Size(412 * 2.5, 2400 * 2.5);
    await base.shot(t, 'v038-$name-ganz', TripNewScreen(networks: nets));
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    await base.shot(t, 'v038-$name-handy', TripNewScreen(networks: nets));
    if (name == 'nachher') {
      await base.shot(t, 'v038-$name-dunkel', TripNewScreen(networks: nets), b: Brightness.dark);
      I18n.lang.value = 'en';
      await base.shot(t, 'v038-$name-en', TripNewScreen(networks: nets));
      I18n.lang.value = 'de';
    }
  });
}
