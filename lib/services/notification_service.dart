import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'api.dart';
import 'app_log.dart';
import 'i18n.dart';
import 'loud_alarm.dart';

/// Push ist nur aktiv, wenn die App mit Firebase-Werten gebaut wurde
/// (GitHub-Variablen, siehe README). Ohne Push funktioniert alles andere,
/// Mamas Wecker läuft ohnehin lokal.
const bool kPushBuild = bool.fromEnvironment('FIREBASE');

/// Kanäle:
///  - alarm:   Vollbild, vibriert, wiederholt bis man reagiert. Den Ton spielt die App selbst ab
///             (AlarmSetup.playSound: eigener Dienst auf dem Wecker-Stream), weil Samsung den Ton einer
///             Meldung bei Lautlos stumm schaltet – auch wenn der Kanal den Wecker-Ton nutzt.
///             „Nicht stören“ überschreibt er, sobald die App die Freigabe hat, siehe [refreshAlarmChannel].
///  - alarm_v1: wie früher mit Ton in der Meldung – nur noch, falls die App den Ton nicht selbst starten darf.
///  - checkin: normale, gut hörbare Info
final _alarmChannel = AndroidNotificationChannel(
  AlarmSetup.alarmChannelId,
  tr('Alarm'),
  description: tr('Zeit abgelaufen, Notfall, keine Rückmeldung'),
  importance: Importance.max,
  playSound: false,
  enableVibration: true,
  bypassDnd: true,
  audioAttributesUsage: AudioAttributesUsage.alarm,
);

final _alarmSoundChannel = AndroidNotificationChannel(
  'alarm_v1',
  tr('Alarm (Ersatz mit Ton)'),
  description: tr('Zeit abgelaufen, Notfall, keine Rückmeldung'),
  importance: Importance.max,
  playSound: true,
  enableVibration: true,
  bypassDnd: true,
  audioAttributesUsage: AudioAttributesUsage.alarm,
  sound: UriAndroidNotificationSound('content://settings/system/alarm_alert'),
);

final _infoChannel = AndroidNotificationChannel(
  'checkin_v1',
  tr('Check-ins'),
  description: tr('Unterwegs, zurück, wer kümmert sich'),
  importance: Importance.high,
);

/// „Bitte bestätigen“-Erinnerung von der Person unterwegs: einmal laut mit Wecker-Ton (auch bei Lautlos),
/// aber ohne Vollbild und ohne Dauerklingeln.
final _nudgeChannel = AndroidNotificationChannel(
  'nudge_v2',
  tr('Bitte bestätigen'),
  description: tr('Jemand unterwegs bittet um „Gesehen“'),
  importance: Importance.max,
  playSound: false,
  enableVibration: true,
  bypassDnd: true,
  audioAttributesUsage: AudioAttributesUsage.alarm,
);

final _nudgeSoundChannel = AndroidNotificationChannel(
  'nudge_v1',
  tr('Bitte bestätigen (Ersatz mit Ton)'),
  description: tr('Jemand unterwegs bittet um „Gesehen“'),
  importance: Importance.max,
  playSound: true,
  enableVibration: true,
  bypassDnd: true,
  audioAttributesUsage: AudioAttributesUsage.alarm,
  sound: UriAndroidNotificationSound('content://settings/system/notification_sound'),
);

const int _flagInsistent = 4; // Notification.FLAG_INSISTENT

final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
bool _initialized = false;

/// Eine Notification-ID pro Check-in: lokaler Wecker und Server-Alarm
/// ersetzen sich gegenseitig, statt doppelt zu klingeln.
int notificationIdFor(String checkinId) => checkinId.hashCode & 0x7fffffff;

/// Was eine angetippte Meldung öffnen soll: 'daily' = eigener täglicher Check-in,
/// 'checkin' = Reiter Check-in (Meldungen der anderen), 'trip:<id>' = diese Tour zum Bestätigen,
/// 'home' = Übersicht, 'chat' = Reiter Chat.
const String tapDaily = 'daily';
const String tapCheckin = 'checkin';
const String tapTrip = 'trip:';
const String tapHome = 'home';
const String tapChat = 'chat';

/// Meldungen zu einer Tour, bei denen man etwas tun soll (bestätigen, kümmern, verlängern):
/// Antippen öffnet genau diese Tour.
const _tripTypes = {'checkin', 'remind', 'nudge', 'due', 'escalated', 'sos', 'extended', 'acked', 'handled', 'soon', 'noack'};

/// Wohin eine Server-Meldung beim Antippen führt.
String? tapFor(Map<String, dynamic> d) {
  final type = '${d['type'] ?? ''}';
  final cid = '${d['checkinId'] ?? ''}';
  if (type.startsWith('daily_')) return tapCheckin;
  if ('${d['chat'] ?? ''}'.isNotEmpty || type == 'chat') return tapChat;
  if (cid.isNotEmpty) return _tripTypes.contains(type) ? '$tapTrip$cid' : tapHome;
  return null;
}

/// Knöpfe in der Meldung: „Gesehen“ bei neuer Tour/Erinnerung, „Ich kümmere mich“ bei Alarm.
List<AndroidNotificationAction>? _actionsFor(String type) => switch (type) {
      'checkin' || 'remind' || 'nudge' => [AndroidNotificationAction('ack', tr('👍 Gesehen'), cancelNotification: true)],
      'escalated' || 'sos' => [AndroidNotificationAction('care', tr('🏃 Ich kümmere mich'), cancelNotification: true)],
      _ => null,
    };

final _taps = StreamController<String>.broadcast();

/// Angetippte Meldungen, während die App läuft oder im Hintergrund ist.
Stream<String> get notificationTaps => _taps.stream;

void _onTap(NotificationResponse r) {
  final p = r.payload;
  // Meldung angetippt oder Knopf gedrückt: man hat reagiert, Alarm-Ton aus
  AlarmSetup.stopSound();
  // Knopf in der Meldung (falls er doch hier ankommt): nur senden, nichts öffnen
  if (r.actionId == 'ack' || r.actionId == 'care') {
    if (p != null && p.startsWith(tapTrip)) {
      Api.instance.quickAction(p.substring(tapTrip.length), r.actionId!).then((_) => Api.instance.state()).catchError((Object e) {
        debugPrint('Knopf in der Meldung: $e');
        return Api.instance.last!;
      });
    }
    return;
  }
  if (p != null && p.isNotEmpty) _taps.add(p);
}

/// Knopf „Gesehen“ / „Ich kümmere mich“ in der Meldung, während die App zu ist (eigener Hintergrund-Ablauf).
/// Klappt auch am Sperrbildschirm, ohne zu entsperren.
@pragma('vm:entry-point')
Future<void> notificationActionBackground(NotificationResponse r) async {
  final p = r.payload ?? '';
  final a = r.actionId ?? '';
  if (!p.startsWith(tapTrip) || (a != 'ack' && a != 'care')) return;
  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    await AppLog.init(background: true);
    await Api.instance.load();
    if (!Api.instance.paired) return;
    await Api.instance.quickAction(p.substring(tapTrip.length), a);
  } catch (e) {
    debugPrint('Knopf in der Meldung: $e');
  }
}

/// Wurde die App durch Antippen einer Meldung gestartet? Liefert deren Ziel (nur einmal).
bool _launchTaken = false;
Future<String?> takeLaunchTap() async {
  if (_launchTaken) return null;
  _launchTaken = true;
  try {
    await initLocalNotifications();
    final d = await _plugin.getNotificationAppLaunchDetails();
    if (d?.didNotificationLaunchApp != true) return null;
    await AlarmSetup.stopSound(); // App durch Antippen geöffnet: Alarm-Ton aus
    final p = d?.notificationResponse?.payload;
    return p == null || p.isEmpty ? null : p;
  } catch (_) {
    return null;
  }
}

Future<void> initLocalNotifications() async {
  if (_initialized) return;
  tzdata.initializeTimeZones();
  await _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_pin'),
    ),
    onDidReceiveNotificationResponse: _onTap,
    onDidReceiveBackgroundNotificationResponse: notificationActionBackground,
  );
  final android = _plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(_alarmChannel);
  await android?.createNotificationChannel(_alarmSoundChannel);
  await android?.createNotificationChannel(_infoChannel);
  await android?.createNotificationChannel(_nudgeChannel);
  await android?.createNotificationChannel(_nudgeSoundChannel);
  _initialized = true;
}

/// Alarm-Kanal noch einmal anlegen. Android übernimmt „Nicht stören überschreiben“ erst,
/// wenn die App die Freigabe hat – deshalb nach dem Erteilen erneut aufrufen.
Future<void> refreshAlarmChannel() async {
  await initLocalNotifications();
  final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(_alarmChannel);
  await android?.createNotificationChannel(_alarmSoundChannel);
  await android?.createNotificationChannel(_nudgeChannel);
  await android?.createNotificationChannel(_nudgeSoundChannel);
}

/// [ownSound] = die App spielt den Ton selbst (dann Meldung ohne Ton, sonst klingt es doppelt).
NotificationDetails _alarmDetails([List<AndroidNotificationAction>? actions, bool ownSound = false]) {
  final ch = ownSound ? _alarmChannel : _alarmSoundChannel;
  return NotificationDetails(
      android: AndroidNotificationDetails(
        ch.id,
        ch.name,
        channelDescription: ch.description,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: true,
        playSound: !ownSound,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        sound: ownSound ? null : _alarmSoundChannel.sound,
        vibrationPattern: Int64List.fromList([0, 800, 400, 800, 400, 800]),
        additionalFlags: Int32List.fromList([_flagInsistent]),
        visibility: NotificationVisibility.public,
        ongoing: true,
        actions: actions,
      ),
    );
}

/// Ton-ID: zu welcher Meldung der selbst gespielte Ton gehört (Antippen/Erledigen stoppt ihn).
const int _testAlarmId = 4242;

NotificationDetails _infoDetails([List<AndroidNotificationAction>? actions]) => NotificationDetails(
      android: AndroidNotificationDetails(
        _infoChannel.id,
        _infoChannel.name,
        channelDescription: _infoChannel.description,
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.public,
        actions: actions,
      ),
    );

Future<void> showLocal({
  required int id,
  required String title,
  required String body,
  required bool alarm,
  String? payload,
  List<AndroidNotificationAction>? actions,
}) async {
  await initLocalNotifications();
  // Alarm: Ton selbst abspielen (Wecker-Stream, Lautstärke hoch) – klingt auch bei Lautlos, auch auf Samsung
  var own = false;
  if (alarm) {
    await AlarmSetup.ensureVolume();
    own = await AlarmSetup.playSound(id: id, maxSeconds: id == _testAlarmId ? 20 : 300, title: title);
  }
  await _plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: alarm ? _alarmDetails(actions, own) : _infoDetails(actions),
    payload: payload,
  );
}

/// Meldung mit Ton, der auch bei Lautlos zu hören ist (einmal, nicht wie ein Alarm).
Future<void> showLoud(
    {required int id, required String title, required String body, String? payload, List<AndroidNotificationAction>? actions}) async {
  await initLocalNotifications();
  await AlarmSetup.ensureVolume(.6);
  // Kurzer Hinweiston, selbst abgespielt (klingt auch bei Lautlos); geht das nicht, Ton der Meldung
  final own = await AlarmSetup.playSound(id: id, loop: false, ping: true, maxSeconds: 15, title: title);
  final ch = own ? _nudgeChannel : _nudgeSoundChannel;
  await _plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        ch.id,
        ch.name,
        channelDescription: ch.description,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.reminder,
        playSound: !own,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        sound: own ? null : _nudgeSoundChannel.sound,
        vibrationPattern: Int64List.fromList([0, 500, 250, 500]),
        visibility: NotificationVisibility.public,
        actions: actions,
      ),
    ),
    payload: payload,
  );
}

Future<void> cancelLocal(int id) async {
  await initLocalNotifications();
  await _plugin.cancel(id: id);
  // Gehört der laufende oder geplante Ton zu dieser Meldung: ebenfalls aus
  await AlarmSetup.stopSound([id]);
  await AlarmSetup.cancelSound(id);
}

/// Lokaler Wecker bei Mama: klingelt pünktlich, auch ganz ohne Netz.
Future<void> scheduleLocalDueAlarm(String checkinId, DateTime deadline) async {
  await initLocalNotifications();
  final when = tz.TZDateTime.from(deadline.toUtc(), tz.UTC);
  final id = notificationIdFor(checkinId);
  await _plugin.cancel(id: id);
  if (when.isBefore(tz.TZDateTime.now(tz.UTC))) return;
  // Geplante Wecker läuten ohne die App: Lautstärke schon jetzt sicherstellen
  await AlarmSetup.ensureVolume();
  // Ton zur selben Zeit selbst abspielen (Samsung spielt den Ton der Meldung bei Lautlos nicht)
  final own = await AlarmSetup.scheduleSound(id, deadline);
  await _schedule(id, when, _alarmDetails(null, own), AndroidScheduleMode.alarmClock,
      tr('⏰ Zeit ist um!'), tr('Alles in Ordnung? Bitte die App öffnen und bestätigen.'));
}

/// Plant eine lokale Meldung. Darf die App keine exakten Wecker stellen (Android 12+,
/// „Wecker und Erinnerungen“ aus), kommt sie eben ungefähr pünktlich – aber nie ein Fehler.
Future<void> _schedule(int id, tz.TZDateTime when, NotificationDetails details,
    AndroidScheduleMode mode, String title, String body, {String? payload}) async {
  try {
    await _plugin.zonedSchedule(
        id: id, scheduledDate: when, notificationDetails: details, androidScheduleMode: mode, title: title, body: body, payload: payload);
  } catch (_) {
    try {
      await _plugin.zonedSchedule(
          id: id,
          scheduledDate: when,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title,
          body: body,
          payload: payload);
    } catch (_) {
      // Der Server erinnert und alarmiert trotzdem; die lokale Meldung ist nur die Absicherung ohne Netz.
    }
  }
}

/// Erinnerung für den, der unterwegs ist: 15 Minuten vor Ende, damit er
/// verlängert oder beendet. Läuft lokal, auch ohne Netz am Berg.
Future<void> scheduleLocalSoonReminder(String checkinId, DateTime deadline) async {
  await initLocalNotifications();
  final id = (notificationIdFor(checkinId) ^ 0x5157) & 0x7fffffff;
  await _plugin.cancel(id: id);
  final when = tz.TZDateTime.from(
      deadline.subtract(const Duration(minutes: 15)).toUtc(), tz.UTC);
  if (when.isBefore(tz.TZDateTime.now(tz.UTC))) return;
  await _schedule(id, when, _infoDetails(), AndroidScheduleMode.inexactAllowWhileIdle,
      tr('⏳ Noch 15 Minuten'), tr('Verlängern oder beenden? Sonst bekommt dein Netzwerk einen Alarm.'));
}

Future<void> cancelLocalReminders(String checkinId) async {
  await cancelLocal(notificationIdFor(checkinId));
  await cancelLocal((notificationIdFor(checkinId) ^ 0x5157) & 0x7fffffff);
}

// ── Täglicher Check-in ──
// Geplante Wecker: _dailyBase + 0…11 (die nächsten Termine), der vom Server ausgelöste: _dailyOpen.
const int _dailyBase = 0x0DA10000;
const int _dailySlots = 12;
const int dailyNotificationId = 0x0DA1FFFF;

bool _isDailyId(int? id) => id != null && (id == dailyNotificationId || (id >= _dailyBase && id < _dailyBase + _dailySlots));

/// Wecker für die nächsten Termine stellen. Er läutet (FLAG_INSISTENT) und lässt sich nicht wegwischen,
/// bis ein Code abgegeben ist; der Bildschirm mit dem Slider öffnet sich dann von selbst.
Future<void> scheduleDailyAlarms(List<DateTime> upcoming) async {
  await initLocalNotifications();
  final now = tz.TZDateTime.now(tz.UTC);
  final future = [for (final t in upcoming) if (t.isAfter(DateTime.now())) t]..sort();
  final p = await SharedPreferences.getInstance();
  final key = future.take(_dailySlots).map((t) => t.millisecondsSinceEpoch ~/ 1000).join(',');
  if (p.getString('daily_sched') == key) return; // nichts geändert
  if (future.isNotEmpty) await AlarmSetup.ensureVolume();
  final active = await _activeDailyIds();
  for (var k = 0; k < _dailySlots; k++) {
    // Eine gerade läutende Erinnerung nicht abschalten – das macht erst der Code
    if (!active.contains(_dailyBase + k)) {
      await _plugin.cancel(id: _dailyBase + k);
      await AlarmSetup.cancelSound(_dailyBase + k);
    }
  }
  var k = 0;
  for (final t in future.take(_dailySlots)) {
    while (k < _dailySlots && active.contains(_dailyBase + k)) {
      k++;
    }
    if (k >= _dailySlots) break;
    final when = tz.TZDateTime.from(t.toUtc(), tz.UTC);
    if (when.isBefore(now)) continue;
    final own = await AlarmSetup.scheduleSound(_dailyBase + k, t);
    await _schedule(_dailyBase + k, when, _alarmDetails(null, own), AndroidScheduleMode.alarmClock,
        tr('🟢 Täglicher Check-in'), tr('Wie geht es dir? Bitte Grün, Gelb oder Rot melden.'),
        payload: tapDaily);
    k++;
  }
  await p.setString('daily_sched', key);
}

Future<Set<int>> _activeDailyIds() async {
  try {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final list = await android?.getActiveNotifications() ?? [];
    return {for (final n in list) if (_isDailyId(n.id)) n.id!};
  } catch (_) {
    return {};
  }
}

/// Läutet gerade schon eine Check-in-Erinnerung?
Future<bool> dailyRinging() async => (await _activeDailyIds()).isNotEmpty;

/// Code abgegeben: alle läutenden Check-in-Erinnerungen aus (geplante künftige bleiben).
Future<void> stopDailyAlarms() async {
  await initLocalNotifications();
  for (final id in await _activeDailyIds()) {
    await _plugin.cancel(id: id);
  }
  await _plugin.cancel(id: dailyNotificationId);
  await AlarmSetup.stopSound([dailyNotificationId, for (var k = 0; k < _dailySlots; k++) _dailyBase + k]);
  // Geplante Termine neu setzen lassen (die abgelaufene Nummer ist wieder frei)
  final p = await SharedPreferences.getInstance();
  await p.remove('daily_sched');
}

/// Erinnerung vom Server (FCM), falls der lokale Wecker nicht läutet (z. B. neu eingerichtet).
Future<void> showDailyAlarm(String title, String body) async {
  if (await dailyRinging()) return;
  await showLocal(id: dailyNotificationId, title: title, body: body, alarm: true, payload: tapDaily);
}

Future<void> requestAndroidPermissions({required bool mama}) async {
  await initLocalNotifications();
  final android = _plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.requestNotificationsPermission();
  if (mama) await android?.requestExactAlarmsPermission();
  await android?.requestFullScreenIntentPermission();
}

/// Daten-Nachrichten vom Server (FCM): type, title, body, alarm ('1'/'0'), checkinId
Future<void> handleDataMessage(RemoteMessage message) async {
  final d = message.data;
  final cid = d['checkinId'] ?? '';
  final type = d['type'] ?? '';
  if (type == 'stop') {
    if (cid.isNotEmpty) await cancelLocal(notificationIdFor(cid));
    return;
  }
  if (type == 'daily_stop') {
    await stopDailyAlarms();
    return;
  }
  if (type == 'daily_due') {
    await showDailyAlarm(d['title'] ?? tr('🟢 Täglicher Check-in'), d['body'] ?? '');
    return;
  }
  final title = d['title'];
  if (title == null || title.isEmpty) return;
  // Mamas „Zeit ist um“ ersetzt ihren lokalen Wecker (gleiche ID);
  // alle anderen Meldungen bekommen eine eigene ID pro Check-in und Art.
  final chat = d['chat'] ?? '';
  final slot = d['slot'] ?? '';
  final id = type == 'due' && cid.isNotEmpty
      ? notificationIdFor(cid)
      : ((chat.isNotEmpty ? chat : (slot.isNotEmpty ? slot : cid)).hashCode ^ type.hashCode) & 0x7fffffff;
  // Antippen führt dorthin, wo man etwas tun soll: Tour bestätigen, Reiter „Check-in“, Chat
  final tap = tapFor(d);
  final actions = tap != null && tap.startsWith(tapTrip) && Api.instance.role != 'mama' ? _actionsFor(type) : null;
  if (d['loud'] == '1' && d['alarm'] != '1') {
    await showLoud(id: id, title: title, body: d['body'] ?? '', payload: tap, actions: actions);
    return;
  }
  await showLocal(
      id: id, title: title, body: d['body'] ?? '', alarm: d['alarm'] == '1', payload: tap, actions: actions);
}

/// Firebase-Werte: im Build eingebaut (GitHub-Variablen) oder vom Server geholt
/// und gespeichert, damit auch der Hintergrund-Empfang sie hat.
Future<FirebaseOptions?> _storedOptions() async {
  final p = await SharedPreferences.getInstance();
  final raw = p.getString('firebase');
  if (raw == null) return null;
  final j = jsonDecode(raw) as Map<String, dynamic>;
  return FirebaseOptions(
    apiKey: j['apiKey'] as String,
    appId: j['appId'] as String,
    messagingSenderId: j['senderId'] as String,
    projectId: j['projectId'] as String,
  );
}

Future<bool> _initFirebase() async {
  if (Firebase.apps.isNotEmpty) return true;
  if (kPushBuild) {
    await Firebase.initializeApp();
    return true;
  }
  final o = await _storedOptions();
  if (o == null) return false;
  await Firebase.initializeApp(options: o);
  return true;
}

@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  await AppLog.init(background: true);
  await _initFirebase();
  if (!Api.instance.paired) await Api.instance.load(); // Rolle (Mama: keine Knöpfe in der Meldung)
  await handleDataMessage(message);
}

bool _pushStarted = false;

/// Push ist möglich: im Build eingebaut oder Werte vom Server vorhanden.
bool get pushAvailable => kPushBuild || (Api.instance.last?.firebase != null);

/// Push starten und Token melden. Läuft nur einmal; wird nach jedem
/// Laden des Zustands aufgerufen, damit Werte vom Server sofort greifen.
Future<void> initPush() async {
  if (_pushStarted || !Api.instance.paired) return;
  final cfg = Api.instance.last?.firebase;
  if (cfg != null) {
    final p = await SharedPreferences.getInstance();
    await p.setString('firebase', jsonEncode(cfg.toJson()));
  }
  try {
    if (!await _initFirebase()) return;
    _pushStarted = true;
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
    FirebaseMessaging.onMessage.listen(handleDataMessage);
    final fm = FirebaseMessaging.instance;
    await fm.requestPermission(alert: true, sound: true);
    // ignore: deprecated_member_use
    final t = await fm.getToken();
    if (t != null && Api.instance.paired) await Api.instance.pushToken(t);
    // ignore: deprecated_member_use
    fm.onTokenRefresh.listen((t) {
      if (Api.instance.paired) Api.instance.pushToken(t);
    });
  } catch (e) {
    debugPrint('Push nicht verfügbar: $e');
  }
}
