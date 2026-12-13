import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Lauter Alarm trotz Lautlos (nur Android).
///
/// Alarme laufen über den Wecker-Ton (USAGE_ALARM). Der klingelt auch, wenn das Handy auf
/// Lautlos oder Vibrieren steht – solange die Wecker-Lautstärke nicht auf 0 ist, die App
/// Vollbild-Meldungen zeigen darf und Android sie nicht im Akku-Sparen schlafen legt.
/// Mit der Freigabe „Nicht stören“ klingelt er auch dann, wenn dort Wecker ausgeschaltet sind.
class AlarmSetup {
  static const _ch = MethodChannel('mom_watch/loud_alarm');

  /// Kanal-ID der Alarm-Meldungen (muss zu notification_service.dart passen). Seit 0.28.3 ohne eigenen Ton:
  /// den Ton spielt die App selbst ab ([playSound]), weil Samsung den Ton von Meldungen bei Lautlos stumm schaltet.
  static const String alarmChannelId = 'alarm_v2';

  /// Ab dieser Wecker-Lautstärke (Anteil vom Maximum) gilt der Alarm als laut.
  static const double loudEnough = .7;

  /// Für Bildschirmfotos und Tests: feste Werte statt Android.
  static AlarmSetup? debugOverride;

  final bool notifications, fullScreen, dndAccess, dndOn, battery, channelLoud, channelBypassDnd;
  final int ringer, alarmVolume, alarmMax, sdk;
  final String maker;

  const AlarmSetup({
    this.notifications = true,
    this.fullScreen = true,
    this.dndAccess = false,
    this.dndOn = false,
    this.battery = false,
    this.channelLoud = true,
    this.channelBypassDnd = false,
    this.ringer = 2,
    this.alarmVolume = 5,
    this.alarmMax = 7,
    this.sdk = 34,
    this.maker = 'samsung',
  });

  factory AlarmSetup.fromMap(Map m) => AlarmSetup(
        notifications: m['notifications'] == true,
        fullScreen: m['fullScreen'] != false,
        dndAccess: m['dndAccess'] == true,
        dndOn: m['dndOn'] == true,
        battery: m['battery'] == true,
        // Kanal noch nicht angelegt = wird gleich laut angelegt
        channelLoud: m['channelExists'] != true || (m['channelImportance'] as int? ?? 4) >= 4,
        channelBypassDnd: m['channelBypassDnd'] == true,
        ringer: m['ringer'] as int? ?? 2,
        alarmVolume: m['alarmVolume'] as int? ?? 0,
        alarmMax: m['alarmMax'] as int? ?? 7,
        sdk: m['sdk'] as int? ?? 0,
        maker: (m['maker'] as String? ?? '').toLowerCase(),
      );

  double get volume => alarmMax <= 0 ? 0 : alarmVolume / alarmMax;
  bool get volumeOk => volume >= loudEnough;
  bool get samsung => maker.contains('samsung');
  bool get silent => ringer == 0;
  bool get vibrate => ringer == 1;

  /// Nicht stören überschreiben: Freigabe da und der Alarm-Kanal hat sie übernommen.
  bool get dndOk => dndAccess && channelBypassDnd;

  /// Was nötig ist, damit der Alarm bei Lautlos laut klingelt (Nicht stören ist nur empfohlen).
  bool get ready => notifications && fullScreen && battery && channelLoud && volumeOk;

  /// Anzahl offener Punkte (nötige + empfohlene).
  int get open => [notifications, fullScreen, battery, channelLoud, volumeOk, dndOk].where((b) => !b).length;

  static bool get supported => debugOverride != null || (!kIsWeb && Platform.isAndroid);

  /// Aktueller Stand, oder null (kein Android / ältere App ohne Plugin).
  static Future<AlarmSetup?> check() async {
    if (debugOverride != null) return debugOverride;
    if (!supported) return null;
    try {
      final m = await _ch.invokeMethod<Map>('status', {'channel': alarmChannelId});
      return m == null ? null : AlarmSetup.fromMap(m);
    } catch (_) {
      return null;
    }
  }

  /// Wecker-Lautstärke auf mindestens [min] (0…1) stellen. Bei jedem Alarm automatisch.
  static Future<void> ensureVolume([double min = .85]) async {
    if (debugOverride != null || !supported) return;
    try {
      await _ch.invokeMethod('ensureAlarmVolume', {'min': min});
    } catch (_) {
      // Alarm klingelt trotzdem, nur eben mit der eingestellten Lautstärke
    }
  }

  /// Alarm-Ton selbst abspielen (Wecker-Stream, eigener Dienst) – klingt auch auf Samsung bei Lautlos.
  /// [ping] = kurzer Hinweiston statt Dauer-Alarm. false = ging nicht (dann bleibt der Ton der Meldung).
  static Future<bool> playSound({required int id, bool loop = true, int maxSeconds = 300, bool ping = false, String? title}) async {
    if (debugOverride != null || !supported) return false;
    try {
      return await _ch.invokeMethod<bool>('playSound', {'id': id, 'loop': loop, 'max': maxSeconds, 'ping': ping, 'title': title}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Ton aus, wenn er zu einer der [ids] gehört (null = immer).
  static Future<void> stopSound([List<int>? ids]) async {
    if (debugOverride != null || !supported) return;
    try {
      await _ch.invokeMethod('stopSound', {'ids': ids ?? <int>[]});
    } catch (_) {}
  }

  /// Ton zu einer festen Zeit (Wecker), auch bei geschlossener App und nach Neustart.
  static Future<bool> scheduleSound(int id, DateTime at) async {
    if (debugOverride != null || !supported) return false;
    try {
      return await _ch.invokeMethod<bool>('scheduleSound', {'id': id, 'at': at.millisecondsSinceEpoch}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> cancelSound(int id) async {
    if (debugOverride != null || !supported) return;
    try {
      await _ch.invokeMethod('cancelSound', {'id': id});
    } catch (_) {}
  }

  /// Android-Einstellungen öffnen: dnd, fullScreen, battery, channel, notifications, sound, app.
  static Future<void> openSettings(String what) async {
    if (debugOverride != null || !supported) return;
    try {
      await _ch.invokeMethod('open', {'what': what, 'channel': alarmChannelId});
    } catch (_) {}
  }
}
