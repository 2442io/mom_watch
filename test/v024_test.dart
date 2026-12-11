import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/history_screen.dart';
import 'package:mom_watch/screens/season.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/update_notice.dart';
import 'package:mom_watch/services/weather.dart';

Map<String, dynamic> om(int code, double temp, {List<double> rain = const [0, 0, 0], List<int>? codes, List<double>? temps}) => {
      'current': {'temperature_2m': temp, 'weather_code': code},
      'hourly': {
        'temperature_2m': temps ?? [temp, temp, temp],
        'precipitation': rain,
        'weather_code': codes ?? [code, code, code],
      },
    };

void main() {
  test('Ostersonntag stimmt', () {
    expect(easterSunday(2026), DateTime(2026, 4, 5));
    expect(easterSunday(2027), DateTime(2027, 3, 28));
    expect(easterSunday(2025), DateTime(2025, 4, 20));
  });

  test('Jahreszeit und Feste', () {
    expect(seasonFor(DateTime(2026, 12, 11)), Season.christmas);
    expect(seasonFor(DateTime(2026, 12, 27)), Season.winter);
    expect(seasonFor(DateTime(2026, 12, 31)), Season.newYear);
    expect(seasonFor(DateTime(2027, 1, 2)), Season.newYear);
    expect(seasonFor(DateTime(2027, 1, 3)), Season.winter);
    expect(seasonFor(DateTime(2026, 4, 2)), Season.easter); // Gründonnerstag
    expect(seasonFor(DateTime(2026, 4, 6)), Season.easter); // Ostermontag
    expect(seasonFor(DateTime(2026, 4, 7)), Season.spring);
    expect(seasonFor(DateTime(2026, 7, 1)), Season.summer);
    expect(seasonFor(DateTime(2026, 10, 1)), Season.autumn);
  });

  test('Wetter: Hinweise', () {
    expect(parseWeather(om(0, 18))!.hint, isNull);
    expect(parseWeather(om(61, 12, rain: [.5, .8, .2]))!.warn, WeatherKind.rain);
    expect(parseWeather(om(3, 12, rain: [0, 5, 1], codes: [3, 65, 61]))!.warn, WeatherKind.heavyRain);
    expect(parseWeather(om(73, -2))!.warn, WeatherKind.snow);
    expect(parseWeather(om(73, -2, rain: [0, .5, .3]))!.warn, WeatherKind.ice); // Niederschlag bei Frost → Glätte
  });

  test('Wetter: Glätte, Schnee, Gewitter, Hitze', () {
    expect(parseWeather(om(3, 2, codes: [3, 66, 3]))!.warn, WeatherKind.ice);
    expect(parseWeather(om(3, 0.5, rain: [0, .4, 0]))!.warn, WeatherKind.ice);
    expect(parseWeather(om(71, -3, rain: [0, 0, 0]))!.warn, WeatherKind.snow);
    expect(parseWeather(om(95, 22))!.warn, WeatherKind.storm);
    final hot = parseWeather(om(0, 28, temps: [29, 31, 32]))!;
    expect(hot.warn, WeatherKind.heat);
    expect(hot.level, 1);
    expect(parseWeather(om(3, 2, codes: [3, 66, 3]))!.level, 2);
    expect(parseWeather({'nix': 1}), isNull);
    final windy = parseWeather({
      'current': {'temperature_2m': 8, 'weather_code': 2, 'wind_gusts_10m': 70},
      'hourly': {'temperature_2m': [8], 'precipitation': [0], 'weather_code': [2], 'wind_gusts_10m': [75]},
    })!;
    expect(windy.warn, WeatherKind.wind);
    expect(windy.now, WeatherKind.wind);
    expect(windy.level, 2);
    expect(parseWeather(om(45, 4))!.warn, WeatherKind.fog);
    expect(parseWeather(om(45, 4))!.now, WeatherKind.fog);
  });

  test('Update-Fenster: einmal pro Version, nach „Später“ in 3 Tagen wieder', () {
    final now = DateTime(2026, 12, 11, 12);
    expect(shouldPromptUpdate(build: 95, askedBuild: null, askedAt: null, now: now), isTrue);
    expect(shouldPromptUpdate(build: 95, askedBuild: 95, askedAt: now.subtract(const Duration(hours: 5)), now: now), isFalse);
    expect(shouldPromptUpdate(build: 95, askedBuild: 95, askedAt: now.subtract(const Duration(days: 3)), now: now), isTrue);
    expect(shouldPromptUpdate(build: 96, askedBuild: 95, askedAt: now, now: now), isTrue);
  });

  test('Verlauf: Kalenderwoche und Überschriften', () {
    expect(isoWeek(DateTime(2026, 12, 7)), 50);
    expect(isoWeek(DateTime(2027, 1, 1)), 53);
    expect(isoWeek(DateTime(2026, 1, 1)), 1);
    final now = DateTime(2026, 12, 11);
    expect(periodLabel('week', DateTime(2026, 12, 7), DateTime(2026, 12, 14), now: now), startsWith('Diese Woche'));
    expect(periodLabel('week', DateTime(2026, 11, 30), DateTime(2026, 12, 7), now: now), startsWith('Letzte Woche'));
    expect(periodLabel('week', DateTime(2026, 11, 23), DateTime(2026, 11, 30), now: now), 'KW 48 · 23.11.–29.11.');
    expect(periodLabel('year', DateTime(2026, 1, 1), DateTime(2027, 1, 1), now: now), '2026');
  });

  test('Verlauf: Seite vom Server lesen', () {
    final p = HistoryPage.fromJson({
      'group': 'month',
      'page': 1,
      'more': true,
      'periods': [
        {'from': 1764543600, 'to': 1767222000, 'count': 0, 'sos': 0, 'cancel': 0, 'items': []},
      ],
    });
    expect(p.group, 'month');
    expect(p.more, isTrue);
    expect(p.periods.single.count, 0);
  });
}
