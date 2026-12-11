// Bilder für die Webseite zu 0.24.0 (nicht Teil von CI):
//   flutter test tool/shots/site_v024_shots_test.dart → build/shots/site-*.png
//   danach: python3 tool/shots/to_webp.py (420×909 WebP nach website/public/assets/)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/history_screen.dart';
import 'package:mom_watch/screens/season.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/weather.dart';

import 'shots_test.dart' as base;
import 'v024_shots_test.dart' as v;

void main() {
  base.main();

  testWidgets('site v024', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    for (final lang in ['de', 'en']) {
      I18n.lang.value = lang;
      final en = lang == 'en';
      seasonOverride = Season.christmas;
      weatherNow.value = parseWeather({
        'current': {'temperature_2m': 0.4, 'weather_code': 3},
        'hourly': {'temperature_2m': [0.4, -1.0, -2.0], 'precipitation': [0, .6, .4], 'weather_code': [3, 66, 71]},
      });
      Api.mock = (m, p, b) async => p == '/state' ? base.state(busy: true, mine: false) : v.mock(m, p, b);
      await base.shot(t, 'site-home-$lang', base.HomeShellForShots());
      Api.mock = v.mock;
      await base.shot(t, 'site-history-$lang', const HistoryScreen());
      await base.shot(t, 'site-season-$lang', Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(14), children: [
            v.card(Season.christmas, 'home', w: WeatherKind.rain, label: en ? 'Christmas · rain' : 'Weihnachten · Regen'),
            v.card(Season.spring, 'garten', label: en ? 'Spring' : 'Frühling'),
            v.card(Season.summer, 'rad', w: WeatherKind.heat, label: en ? 'Summer · heat' : 'Sommer · Hitze'),
            v.card(Season.autumn, 'spazieren', w: WeatherKind.wind, label: en ? 'Autumn · storm' : 'Herbst · Sturm'),
            v.card(Season.winter, 'home', w: WeatherKind.snow, label: en ? 'Winter · snow' : 'Winter · Schnee'),
          ]),
        ),
      ));
    }
    I18n.lang.value = 'de';
  });
}
