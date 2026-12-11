import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'i18n.dart';

/// Wetter für den Hinweis auf der Übersicht („Schirm mitnehmen“, „Glättegefahr“) und die Animation.
/// Quelle: Open-Meteo (kostenlos, ohne Konto). Geschickt wird nur der ungefähre Ort (auf etwa 1 km gerundet),
/// und nur wenn die App den Standort schon darf. Abschaltbar in den Einstellungen.
enum WeatherKind { clear, cloudy, fog, rain, heavyRain, storm, snow, ice, heat, wind }

class Weather {
  final double temp;
  final WeatherKind now; // jetzt gerade (für die Animation)
  final WeatherKind? warn; // was in den nächsten Stunden kommt (für den Hinweis)
  final double maxTemp;
  final double minTemp;
  final double gusts; // stärkste Böe in km/h
  const Weather({required this.temp, required this.now, this.warn, required this.maxTemp, required this.minTemp, this.gusts = 0});

  String get emoji => switch (now) {
        WeatherKind.clear => '☀️',
        WeatherKind.cloudy => '⛅',
        WeatherKind.fog => '🌫️',
        WeatherKind.rain => '🌦️',
        WeatherKind.heavyRain => '🌧️',
        WeatherKind.storm => '⛈️',
        WeatherKind.snow => '🌨️',
        WeatherKind.ice => '🧊',
        WeatherKind.heat => '☀️',
        WeatherKind.wind => '💨',
      };

  /// Kurzer Hinweis, oder null wenn nichts Besonderes kommt.
  String? get hint => switch (warn) {
        WeatherKind.ice => tr('Glättegefahr! Vorsichtig gehen und rutschfeste Schuhe anziehen.'),
        WeatherKind.storm => tr('Gewitter möglich. Lieber drinnen bleiben oder Unterstand suchen.'),
        WeatherKind.snow => tr('Schnee erwartet. Warm anziehen und feste Schuhe nehmen.'),
        WeatherKind.heavyRain => tr('Starkregen erwartet. Schirm mitnehmen!'),
        WeatherKind.rain => tr('Regen möglich. Schirm mitnehmen.'),
        WeatherKind.heat => tr('Heiß heute (bis {t} °C). Genug trinken und Sonne meiden.', {'t': maxTemp.round()}),
        WeatherKind.wind => tr('Sturm mit Böen bis {v} km/h. Vorsicht vor herabfallenden Ästen.', {'v': gusts.round()}),
        WeatherKind.fog => tr('Dichter Nebel. Hell anziehen und langsam fahren.'),
        _ => null,
      };

  /// Wie ernst? 2 = Warnung (rot/orange), 1 = Hinweis.
  int get level => switch (warn) {
        WeatherKind.ice || WeatherKind.storm || WeatherKind.heavyRain || WeatherKind.wind => 2,
        null => 0,
        _ => 1,
      };
}

/// WMO-Wettercode → Art.
WeatherKind kindOf(int code, double temp) {
  if (code == 56 || code == 57 || code == 66 || code == 67) return WeatherKind.ice;
  if (code >= 95) return WeatherKind.storm;
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) return WeatherKind.snow;
  if (code == 65 || code == 82) return WeatherKind.heavyRain;
  if ((code >= 51 && code <= 55) || (code >= 61 && code <= 63) || code == 80 || code == 81) return WeatherKind.rain;
  if (code == 45 || code == 48) return WeatherKind.fog;
  if (code >= 1 && code <= 3) return WeatherKind.cloudy;
  return temp >= 30 ? WeatherKind.heat : WeatherKind.clear;
}

/// Antwort von Open-Meteo (current + hourly für die nächsten Stunden) auswerten. Reine Logik, testbar.
Weather? parseWeather(Map<String, dynamic> j) {
  final cur = j['current'];
  if (cur is! Map) return null;
  final temp = (cur['temperature_2m'] as num?)?.toDouble() ?? 0;
  final code = (cur['weather_code'] as num?)?.toInt() ?? 0;
  final gustNow = (cur['wind_gusts_10m'] as num?)?.toDouble() ?? 0;
  final h = j['hourly'] is Map ? j['hourly'] as Map : const {};
  List<num> nums(String k) => [for (final v in (h[k] as List? ?? const [])) if (v is num) v];
  final temps = nums('temperature_2m').map((e) => e.toDouble()).toList()..add(temp);
  final rain = nums('precipitation').map((e) => e.toDouble()).toList();
  final codes = nums('weather_code').map((e) => e.toInt()).toList()..add(code);
  final minT = temps.reduce((a, b) => a < b ? a : b);
  final maxT = temps.reduce((a, b) => a > b ? a : b);
  final sum = rain.fold<double>(0, (a, b) => a + b);
  final peak = rain.fold<double>(0, (a, b) => a > b ? a : b);
  final kinds = codes.map((c) => kindOf(c, temp)).toSet();
  final gusts = [gustNow, ...nums('wind_gusts_10m').map((e) => e.toDouble())].reduce((a, b) => a > b ? a : b);
  final fogHours = codes.where((c) => c == 45 || c == 48).length;

  WeatherKind? warn;
  if (kinds.contains(WeatherKind.ice) || (minT <= 1 && sum >= .2)) {
    warn = WeatherKind.ice;
  } else if (kinds.contains(WeatherKind.storm)) {
    warn = WeatherKind.storm;
  } else if (gusts >= 60) {
    warn = WeatherKind.wind;
  } else if (kinds.contains(WeatherKind.snow)) {
    warn = WeatherKind.snow;
  } else if (kinds.contains(WeatherKind.heavyRain) || peak >= 4) {
    warn = WeatherKind.heavyRain;
  } else if (kinds.contains(WeatherKind.rain) || sum >= 1) {
    warn = WeatherKind.rain;
  } else if (maxT >= 30) {
    warn = WeatherKind.heat;
  } else if (code == 45 || code == 48 || fogHours >= 3) {
    warn = WeatherKind.fog;
  }
  // Jetzt: Wettercode, bei trockenem Wetter mit kräftigen Böen „Wind“, bei Frost nach Niederschlag „Glätte“
  var now = kindOf(code, temp);
  if (gustNow >= 45 && (now == WeatherKind.clear || now == WeatherKind.cloudy || now == WeatherKind.heat)) now = WeatherKind.wind;
  if (now == WeatherKind.clear || now == WeatherKind.cloudy) {
    if (temp <= 0 && warn == WeatherKind.ice) now = WeatherKind.ice;
  }
  return Weather(temp: temp, now: now, warn: warn, maxTemp: maxT, minTemp: minT, gusts: gusts);
}

/// Aktuelles Wetter (null = unbekannt oder abgeschaltet).
final weatherNow = ValueNotifier<Weather?>(null);

class WeatherService {
  static const _every = Duration(minutes: 30);
  static bool _busy = false;

  /// Schalter in den Einstellungen (Standard: an).
  static final on = ValueNotifier<bool>(true);

  static Future<void> setEnabled(bool v) async {
    on.value = v;
    await (await SharedPreferences.getInstance()).setBool('weather_on', v);
    if (!v) {
      weatherNow.value = null;
    } else {
      await refresh(force: true);
    }
  }

  /// Höchstens alle 30 Minuten neu holen, sonst den gespeicherten Stand zeigen.
  static Future<void> refresh({bool force = false}) async {
    if (_busy || kIsWeb || Api.mock != null) return;
    _busy = true;
    try {
      final p = await SharedPreferences.getInstance();
      on.value = p.getBool('weather_on') ?? true;
      if (!on.value) return;
      final at = p.getInt('weather_at') ?? 0;
      final cached = p.getString('weather');
      if (!force && cached != null && DateTime.now().millisecondsSinceEpoch - at < _every.inMilliseconds) {
        weatherNow.value ??= parseWeather(jsonDecode(cached) as Map<String, dynamic>);
        return;
      }
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) return;
      final pos = await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)));
      final lat = pos.latitude.toStringAsFixed(2), lng = pos.longitude.toStringAsFixed(2);
      final r = await http
          .get(Uri.parse('https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lng'
              '&current=temperature_2m,weather_code,wind_gusts_10m&hourly=temperature_2m,precipitation,weather_code,wind_gusts_10m&forecast_hours=12&timezone=auto'))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return;
      final w = parseWeather(jsonDecode(r.body) as Map<String, dynamic>);
      if (w == null) return;
      weatherNow.value = w;
      await p.setString('weather', r.body);
      await p.setInt('weather_at', DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('Wetter: $e');
    } finally {
      _busy = false;
    }
  }
}
