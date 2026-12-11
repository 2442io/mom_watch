// Bildschirmfotos zu 0.24.0 (nicht Teil von CI):
//   flutter test tool/shots/v024_shots_test.dart   → build/shots/v024-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/history_screen.dart';
import 'package:mom_watch/screens/scenes.dart';
import 'package:mom_watch/screens/season.dart';
import 'package:mom_watch/screens/traveler_home.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/update_notice.dart';
import 'package:mom_watch/services/weather.dart';

import 'shots_test.dart' as base;

final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

Map<String, dynamic> done(String id, String who, String act, String title, DateTime at, {int min = 90, String end = 'back', String? sos}) => {
      ...base.trip(id, who, act, title, 0, 0, status: 'done'),
      'started_at': at.millisecondsSinceEpoch ~/ 1000,
      'ended_at': at.add(Duration(minutes: min)).millisecondsSinceEpoch ~/ 1000,
      'deadline': at.add(Duration(minutes: min)).millisecondsSinceEpoch ~/ 1000,
      'end_kind': end,
      'sos_reason': sos,
    };

Map<String, dynamic> period(DateTime from, DateTime to, List<Map<String, dynamic>> items) => {
      'from': from.millisecondsSinceEpoch ~/ 1000, 'to': to.millisecondsSinceEpoch ~/ 1000, 'count': items.length,
      'sos': items.where((i) => i['sos_reason'] != null).length, 'cancel': items.where((i) => i['end_kind'] == 'cancel').length,
      'items': items,
    };

Future<Map<String, dynamic>> mock(String m, String path, Map<String, dynamic>? b) async {
  if (path == '/state') {
    return {
      ...base.state(busy: false, mine: false),
      'app': {'build': 99, 'release': '0.24.0', 'url': 'https://x/mom-watch.apk'},
    };
  }
  if (path.startsWith('/history')) {
    final wk = DateTime.now().subtract(Duration(days: DateTime.now().weekday - 1));
    final mon = DateTime(wk.year, wk.month, wk.day);
    DateTime d(int back, int day, int h) => mon.subtract(Duration(days: 7 * back)).add(Duration(days: day, hours: h));
    return {
      'group': 'week', 'page': 0, 'more': true,
      'periods': [
        period(mon, mon.add(const Duration(days: 7)), [
          done('a', 'Mama', 'spazieren', '', d(0, 2, 15), min: 50),
          done('b', 'Christoph', 'sonstiges', 'Arbeitsweg', d(0, 1, 7), min: 35),
          done('c', 'Mama', 'einkaufen', '', d(0, 0, 10), min: 70),
        ]),
        period(mon.subtract(const Duration(days: 7)), mon, [
          done('d', 'Anna', 'rad', 'Runde um den Neusiedler See', d(1, 5, 9), min: 240),
          done('e', 'Mama', 'spazieren', '', d(1, 3, 14), sos: 'Hilfe-Knopf', min: 40),
          done('f', 'Bruder', 'reise', 'Wien – Graz', d(1, 0, 17), end: 'cancel'),
        ]),
        period(mon.subtract(const Duration(days: 14)), mon.subtract(const Duration(days: 7)), [
          done('g', 'Christoph', 'wandern', 'Hochschwab über die Häuselalm', d(2, 5, 7), min: 420),
        ]),
        period(mon.subtract(const Duration(days: 21)), mon.subtract(const Duration(days: 14)), []),
      ],
    };
  }
  return base.mock(m, path, b);
}

Widget card(Season s, String scene, {WeatherKind? w, String label = ''}) => Container(
      height: 170,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: seasonGradient(s, w),
        borderRadius: BorderRadius.circular(26),
      ),
      clipBehavior: Clip.antiAlias,
      child: Builder(builder: (_) {
        seasonOverride = s;
        return Stack(children: [
          Positioned.fill(child: SeasonLayer(weather: w, now: DateTime(2026, 1, 1, 12), house: scene == 'home')),
          if (scene != 'home') Positioned(right: -8, bottom: -8, child: StatusScene(kind: scene, size: 130, now: DateTime(2026, 1, 1, 12), sky: clearSky(w), solid: true)),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
          ),
        ]);
      }),
    );

void main() {
  base.main();

  testWidgets('v024', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = mock;

    seasonOverride = Season.christmas;
    weatherNow.value = parseWeather({
      'current': {'temperature_2m': 0.4, 'weather_code': 3},
      'hourly': {'temperature_2m': [0.4, -1.0, -2.0], 'precipitation': [0, .6, .4], 'weather_code': [3, 66, 71]},
    });
    await base.shot(t, 'v024-1-uebersicht-advent-glaette', base.HomeShellForShots());

    await base.shot(t, 'v024-2-update-fenster', Builder(builder: (c) {
      WidgetsBinding.instance.addPostFrameCallback((_) => showModalBottomSheet<bool>(
          context: c, showDragHandle: true, builder: (_) => UpdateSheet(update: AppUpdate(99, '0.24.0', 'x', null))));
      return const Scaffold();
    }));

    await base.shot(t, 'v024-3-verlauf-wochen', const HistoryScreen());
    await base.shot(t, 'v024-4-verlauf-dunkel', const HistoryScreen(), b: Brightness.dark);

    // Jahreszeiten und Feste nebeneinander (Bild läuft sonst animiert)
    await base.shot(t, 'v024-5-jahreszeiten', Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          card(Season.spring, 'garten', label: 'Frühling'),
          card(Season.summer, 'rad', label: 'Sommer'),
          card(Season.autumn, 'spazieren', label: 'Herbst'),
          card(Season.winter, 'home', label: 'Winter'),
        ]),
      ),
    ));
    await base.shot(t, 'v024-6-feste', Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          card(Season.christmas, 'home', label: 'Weihnachten'),
          card(Season.newYear, 'home', label: 'Neujahr'),
          card(Season.easter, 'garten', label: 'Ostern'),
        ]),
      ),
    ));
    await base.shot(t, 'v024-8-wetter', Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          card(Season.autumn, 'wandern', w: WeatherKind.rain, label: 'Regen'),
          card(Season.summer, 'einkaufen', w: WeatherKind.storm, label: 'Gewitter'),
          card(Season.spring, 'spazieren', w: WeatherKind.snow, label: 'Schnee'),
          card(Season.summer, 'wandern', w: WeatherKind.heavyRain, label: 'Starkregen'),
        ]),
      ),
    ));

    Widget grid(List<Widget> cards) => Scaffold(body: SafeArea(child: ListView(padding: const EdgeInsets.all(14), children: cards)));
    await base.shot(t, 'v024-9-weihnachten-wetter-1', grid([
      card(Season.christmas, 'home', w: WeatherKind.clear, label: 'Klar'),
      card(Season.christmas, 'home', w: WeatherKind.cloudy, label: 'Bewölkt'),
      card(Season.christmas, 'home', w: WeatherKind.rain, label: 'Regen'),
      card(Season.christmas, 'home', w: WeatherKind.snow, label: 'Schnee'),
    ]));
    await base.shot(t, 'v024-9-weihnachten-wetter-2', grid([
      card(Season.christmas, 'home', w: WeatherKind.fog, label: 'Nebel'),
      card(Season.christmas, 'home', w: WeatherKind.ice, label: 'Glätte'),
      card(Season.christmas, 'home', w: WeatherKind.wind, label: 'Sturm'),
      card(Season.christmas, 'home', w: WeatherKind.storm, label: 'Gewitter'),
    ]));
    await base.shot(t, 'v024-9-jahreszeit-wetter', grid([
      card(Season.summer, 'rad', w: WeatherKind.heat, label: 'Sommer · Hitze'),
      card(Season.easter, 'garten', w: WeatherKind.rain, label: 'Ostern · Regen'),
      card(Season.autumn, 'spazieren', w: WeatherKind.wind, label: 'Herbst · Sturm'),
      card(Season.newYear, 'home', w: WeatherKind.snow, label: 'Neujahr · Schnee'),
    ]));

    seasonOverride = Season.christmas;
    weatherNow.value = parseWeather({
      'current': {'temperature_2m': 9.0, 'weather_code': 61},
      'hourly': {'temperature_2m': [9, 10, 11], 'precipitation': [1.2, 5.0, 3.0], 'weather_code': [61, 65, 63]},
    });
    Api.instance.role = 'mama';
    Api.mock = (m, p, b) async => p == '/state'
        ? {
            ...base.state(busy: false, mine: false),
            'me': {'id': 'mama', 'name': 'Mama', 'role': 'mama', 'phone': ''},
            'family': [{'name': 'Christoph', 'phone': '+43 660 1'}],
          }
        : base.mock(m, p, b);
    await base.shot(t, 'v024-7-mama-schirm', TravelerHome(onUnpair: () {}));
    Api.instance.role = 'kind';
  });
}
