import 'dart:io';
import 'dart:ui';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'api.dart';
import 'update_notice.dart';

/// Akkustand an den Server melden, damit alle gewarnt werden, wenn ein Handy auf 15 % fällt.
/// Im Vordergrund bei jedem Laden des Zustands, im Hintergrund etwa alle 15 Minuten (Android WorkManager).
const _task = 'mom-watch-battery';

Future<void> reportBattery({bool force = false}) async {
  if (kIsWeb || !Platform.isAndroid || !Api.instance.paired || Api.mock != null) return;
  try {
    final b = Battery();
    final level = await b.batteryLevel;
    final st = await b.batteryState;
    final charging = st == BatteryState.charging || st == BatteryState.full;
    final p = await SharedPreferences.getInstance();
    final lastAt = p.getInt('battery_at') ?? 0;
    final lastLevel = p.getInt('battery_level') ?? -1;
    final lastCharging = p.getBool('battery_charging') ?? false;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final changed = level != lastLevel || charging != lastCharging;
    // Nur melden, wenn sich etwas geändert hat oder es länger her ist – spart Akku und Datenvolumen
    if (!force && !changed && now - lastAt < 30 * 60) return;
    if (!force && now - lastAt < 10 * 60 && !(level <= 20 && level < lastLevel) && charging == lastCharging) return;
    await Api.instance.battery(level, charging);
    await p.setInt('battery_at', now);
    await p.setInt('battery_level', level);
    await p.setBool('battery_charging', charging);
  } catch (e) {
    debugPrint('Akku nicht gemeldet: $e');
  }
}

@pragma('vm:entry-point')
void batteryCallback() {
  Workmanager().executeTask((task, input) async {
    DartPluginRegistrant.ensureInitialized();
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
