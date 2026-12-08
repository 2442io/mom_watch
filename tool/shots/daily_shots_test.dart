// Bildschirmfotos zum täglichen Check-in (nicht Teil von CI):
//   flutter test tool/shots/daily_shots_test.dart   → build/shots/daily-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/daily_board.dart';
import 'package:mom_watch/screens/daily_checkin_screen.dart';
import 'package:mom_watch/screens/daily_settings_screen.dart';
import 'package:mom_watch/screens/traveler_home.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/models.dart';

import 'shots_test.dart' as base;

final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
int at(int h, int m) => DateTime.now().copyWith(hour: h, minute: m, second: 0).millisecondsSinceEpoch ~/ 1000;

Map<String, dynamic> slot(String id, int due, String status, {String? note, int? answered, bool missed = false, String? handled}) =>
    {'id': id, 'due_at': due, 'status': status, 'note': note, 'answered_at': answered, 'missed': missed, 'handled_by': handled};

List week(List<List<String>> codes) {
  final today = DateTime.now();
  return [
    for (var i = 6; i >= 0; i--)
      {'day': today.subtract(Duration(days: i)).toIso8601String().substring(0, 10), 'codes': codes[6 - i]}
  ];
}

Map<String, dynamic> board() => {
      ...base.state(busy: false, mine: false),
      'daily': {
        'plan': {'times': ['07:30', '21:00']},
        'open': null, 'next': at(21, 0), 'upcoming': [at(21, 0)],
        'last': slot('c1', at(7, 30), 'ok', answered: at(7, 40)),
        'problems': ['Bitte ruft mich an', 'Mir geht\'s nicht gut', 'Medikamente', 'Brauche Einkauf', 'Bin traurig'],
      },
      'daily_board': [
        {
          'id': 'p', 'name': 'Peter', 'phone': '+43 660 1', 'kind': 'kind', 'me': false, 'paused': false, 'next': at(20, 0),
          'today': [slot('p1', at(8, 0), 'problem', note: 'Rücken, bitte ruft mich an', answered: at(8, 15))],
          'latest': slot('p1', at(8, 0), 'problem', note: 'Rücken, bitte ruft mich an', answered: at(8, 15)),
          'week': week([['ok'], ['ok'], ['ok'], ['ok'], ['ok'], ['problem'], ['problem', 'later']]),
        },
        {
          'id': 'm', 'name': 'Mama', 'phone': '+43 664 1', 'kind': 'mama', 'me': false, 'paused': false, 'next': at(20, 0),
          'today': [slot('m1', at(9, 0), 'ok', answered: at(9, 2))],
          'latest': slot('m1', at(9, 0), 'ok', answered: at(9, 2)),
          'week': week([['ok', 'ok'], ['ok', 'ok'], ['problem', 'ok'], ['ok', 'missed'], ['ok', 'ok'], ['ok', 'ok'], ['ok', 'later']]),
        },
        {
          'id': 'x', 'name': 'Martin', 'phone': '', 'kind': 'kind', 'me': false, 'paused': false, 'next': null,
          'today': [slot('x1', at(10, 0), 'open')],
          'latest': slot('x1', at(10, 0), 'open'),
          'week': week([['ok'], ['ok'], [], ['ok'], ['ok'], ['ok'], ['open']]),
        },
        {
          'id': 'me', 'name': 'Christoph', 'phone': '', 'kind': 'kind', 'me': true, 'paused': false, 'next': at(21, 0),
          'today': [slot('c1', at(7, 30), 'ok', answered: at(7, 40))],
          'latest': slot('c1', at(7, 30), 'ok', answered: at(7, 40)),
          'week': week([['ok'], ['ok'], ['ok'], ['ok'], ['ok'], ['ok'], ['ok']]),
        },
      ],
    };

Map<String, dynamic> mamaState() => {
      'now': now,
      'me': {'id': 'm', 'name': 'Mama', 'role': 'mama', 'phone': '', 'is_admin': false},
      'family': [{'name': 'Christoph', 'phone': '+43 660 2', 'role': 'kind'}],
      'push': true, 'networks': [{'id': 'n1', 'name': 'Familie', 'role': 'member', 'size': 4}],
      'daily': {
        'plan': {'times': ['09:00', '20:00']}, 'open': null, 'next': at(20, 0), 'upcoming': [],
        'last': slot('m1', at(9, 0), 'ok', answered: at(9, 2)), 'problems': [],
      },
      'activities': [
        for (final a in [['garten', 'Garten', '🌷'], ['einkaufen', 'Einkaufen', '🛒'], ['spazieren', 'Spazieren', '🚶‍♀️'], ['arzt', 'Arzt', '🩺']])
          {'key': a[0], 'label': a[1], 'emoji': a[2]}
      ],
    };

final people = {
  'people': [
    {'id': 'me', 'name': 'Christoph', 'kind': 'kind', 'me': true, 'plan': {'times': ['07:30', '21:00'], 'days': '1234567', 'active': true}, 'networks': []},
    {
      'id': 'm', 'name': 'Mama', 'kind': 'mama', 'me': false,
      'plan': {'times': ['09:00', '20:00'], 'days': '1234567', 'repeat_min': 3, 'grace_min': 30, 'ok_push': false, 'active': true, 'networks': []},
      'networks': [{'id': 'n1', 'name': 'Familie'}],
    },
    {'id': 'p', 'name': 'Peter', 'kind': 'kind', 'me': false, 'plan': null, 'networks': []},
  ],
  'repeats': [1, 2, 3, 5, 10], 'graces': [10, 15, 20, 30, 45, 60, 90, 120],
};

void main() {
  base.main(); // Schriften laden (setUpAll) – die Fotos von dort entstehen dabei mit

  testWidgets('daily', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = (m, p, b) async => p == '/state' ? board() : (p == '/daily/plans' ? people : {});
    Api.instance.last = AppState.fromJson({...mamaState(), 'me': {'id': 'm', 'name': 'Mama', 'role': 'mama'}});
    final due = DailySlot('s', DateTime.now().copyWith(hour: 9, minute: 0), 'open', null, null, false, null);
    await base.shot(t, 'daily-1-erinnerung', DailyCheckinScreen(slot: due));
    await base.shot(t, 'daily-2-gelb', Scaffold(
      body: Align(alignment: Alignment.bottomCenter, child: Material(
        elevation: 4,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: const Padding(padding: EdgeInsets.only(top: 24), child: DailyProblemSheet(problems: [])),
      )),
    ));
    await base.shot(t, 'daily-3-rot', const DailyAlarmCountdown());
    Api.instance.last = null;
    await base.shot(t, 'daily-4-uebersicht', base.HomeShellForShots());
    homeTab.value = 1;
    await base.shot(t, 'daily-5-reiter', base.HomeShellForShots());
    homeTab.value = 0;
    Api.mock = (m, p, b) async => p == '/state' ? {...board(), 'daily': null, 'daily_board': []} : {};
    appState.value = null;
    await base.shot(t, 'daily-9-uebersicht-leer', base.HomeShellForShots());
    homeTab.value = 1;
    await base.shot(t, 'daily-10-reiter-leer', base.HomeShellForShots());
    homeTab.value = 0;
    Api.mock = (m, p, b) async => p == '/state' ? board() : (p == '/daily/plans' ? people : {});
    await base.shot(t, 'daily-6-einstellungen', DailyPlanEditor(person: (people['people'] as List)[1] as Map<String, dynamic>, repeats: const [1, 2, 3, 5, 10], graces: const [10, 15, 20, 30, 45, 60, 90, 120]));
    await base.shot(t, 'daily-7-wer', const DailySettingsScreen());
    Api.mock = (m, p, b) async => p == '/state' ? mamaState() : {};
    Api.instance.role = 'mama';
    await base.shot(t, 'daily-8-mama', TravelerHome(onUnpair: () {}));
    I18n.lang.value = 'en';
    Api.instance.last = AppState.fromJson(mamaState());
    await base.shot(t, 'daily-en-1-erinnerung', DailyCheckinScreen(slot: due));
    I18n.lang.value = 'de';
  });
}
