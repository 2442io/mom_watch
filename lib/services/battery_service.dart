import 'dart:io';
import 'dart:ui';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'api.dart';
import 'app_log.dart';
import 'steps.dart';
import 'update_notice.dart';

/// Akkustand und Schritte an den Server melden: Warnung bei 15 %, Akku und Schritte pro Tour, Schritte pro Tag.
/// Im Vordergrund bei jedem Laden des Zustands und während einer Tour mit dem Standort,
/// im Hintergrund etwa alle 15 Minuten (Android WorkManager).
const _task = 'mom-watch-battery';

/// Läuft gerade eine eigene Tour? (setzt die App beim Laden des Zustands; dann wird öfter gemeldet)
const ownTripKey = 'own_trip_open';

/// Akku und Schritte jetzt, für Start und Ende einer Tour: {'battery', 'charging', 'steps'} (fehlt, was es nicht gibt).
Future<Map<String, dynamic>> meterNow() async {
  if (kIsWeb || !Platform.isAndroid || Api.mock != null) return {};
  final out = <String, dynamic>{};
  try {
    final b = Battery();
    out['battery'] = await b.batteryLevel;
    final st = await b.batteryState;
    out['charging'] = st == BatteryState.charging || st == BatteryState.full;
  } catch (_) {}
  final book = await Steps.sample();
  if (book != null) out['steps'] = book.life;
  return out;
}

Future<void> reportBattery({bool force = false}) async {
  if (kIsWeb || !Platform.isAndroid || !Api.instance.paired || Api.mock != null) return;
  try {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final lastAt = p.getInt('battery_at') ?? 0;
    final trip = p.getBool(ownTripKey) ?? false;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    // Unterwegs höchstens alle 5 Minuten: dann auch Akku und Schrittzähler gar nicht erst lesen
    if (!force && trip && now - lastAt < 5 * 60) return;
    final b = Battery();
    final level = await b.batteryLevel;
    final st = await b.batteryState;
    final charging = st == BatteryState.charging || st == BatteryState.full;
    final book = await Steps.sample();
    final lastLevel = p.getInt('battery_level') ?? -1;
    final lastCharging = p.getBool('battery_charging') ?? false;
    final lastLife = p.getInt('steps_life_sent') ?? -1;
    final stepsChanged = book != null && book.life != lastLife;
    final changed = level != lastLevel || charging != lastCharging;
    // Nur melden, wenn sich etwas geändert hat oder es länger her ist – spart Akku und Datenvolumen.
    // Während einer eigenen Tour alle 5 Minuten (Akku und Schritte der Tour), sonst wie bisher.
    if (!force) {
      if (trip) {
        if (!changed && !stepsChanged && now - lastAt < 30 * 60) return;
      } else {
        final stepsDue = stepsChanged && now - lastAt >= 30 * 60;
        if (!changed && !stepsDue && now - lastAt < 30 * 60) return;
        if (!stepsDue && now - lastAt < 10 * 60 && !(level <= 20 && level < lastLevel) && charging == lastCharging) return;
      }
    }
    // Nur die Gesamtsumme: sie wächst nur während einer eigenen Tour, der Server macht daraus Tour- und Tages-Schritte.
    await Api.instance.battery(level, charging, stepsLife: book?.life);
    await p.setInt('battery_at', now);
    await p.setInt('battery_level', level);
    await p.setBool('battery_charging', charging);
    if (book != null) await p.setInt('steps_life_sent', book.life);
  } catch (e) {
    debugPrint('Akku nicht gemeldet: $e');
  }
}

@pragma('vm:entry-point')
void batteryCallback() {
  Workmanager().executeTask((task, input) async {
    DartPluginRegistrant.ensureInitialized();
    await AppLog.init(background: true);
    await Api.instance.load();
    await reportBattery();
    await notifyUpdateInBackground();
    return true;
  });
}

/// Einmal beim Start: Hintergrund-Aufgabe anmelden (bleibt bestehen, wird nicht doppelt angelegt).
Future<void> initBatteryWatch() async {
  if (kIsWeb || !Platform.isAndroid || !Api.instance.paired) return;
  try {
    await Workmanager().initialize(batteryCallback);
    await Workmanager().registerPeriodicTask(_task, _task,
        frequency: const Duration(minutes: 15), existingWorkPolicy: ExistingPeriodicWorkPolicy.keep);
  } catch (e) {
    debugPrint('Akku-Überwachung nicht gestartet: $e');
  }
}
