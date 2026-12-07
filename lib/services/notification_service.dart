import 'dart:typed_data';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../firebase_config.dart';
import 'family_service.dart';

/// Kanäle:
///  - alarm:   laut, Vollbild, Alarm-Lautstärke (wiederholt bis man reagiert)
///  - checkin: normale, gut hörbare Info
const _alarmChannel = AndroidNotificationChannel(
  'alarm_v1',
  'Alarm',
  description: 'Zeit abgelaufen, Notfall, keine Rückmeldung',
  importance: Importance.max,
  playSound: true,
  enableVibration: true,
  bypassDnd: true,
  audioAttributesUsage: AudioAttributesUsage.alarm,
  sound: UriAndroidNotificationSound('content://settings/system/alarm_alert'),
);

const _infoChannel = AndroidNotificationChannel(
  'checkin_v1',
  'Check-ins',
  description: 'Mama ist unterwegs / zurück',
  importance: Importance.high,
);

const int _flagInsistent = 4; // Notification.FLAG_INSISTENT

final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
bool _initialized = false;

/// Notification-ID pro Check-in, damit lokaler Alarm und Server-Alarm
/// sich gegenseitig ersetzen statt doppelt zu klingeln.
int notificationIdFor(String checkinId) => checkinId.hashCode & 0x7fffffff;

Future<void> initLocalNotifications() async {
  if (kIsWeb || _initialized) return;
  tzdata.initializeTimeZones();
  await _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );
  final android = _plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(_alarmChannel);
  await android?.createNotificationChannel(_infoChannel);
  _initialized = true;
}

NotificationDetails _alarmDetails() => NotificationDetails(
      android: AndroidNotificationDetails(
        _alarmChannel.id,
        _alarmChannel.name,
        channelDescription: _alarmChannel.description,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        sound: _alarmChannel.sound,
        vibrationPattern: Int64List.fromList([0, 800, 400, 800, 400, 800]),
        additionalFlags: Int32List.fromList([_flagInsistent]),
        visibility: NotificationVisibility.public,
        autoCancel: true,
        ongoing: true,
      ),
    );

NotificationDetails _infoDetails() => NotificationDetails(
      android: AndroidNotificationDetails(
        _infoChannel.id,
        _infoChannel.name,
        channelDescription: _infoChannel.description,
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.public,
      ),
    );

Future<void> showLocal({
  required int id,
  required String title,
  required String body,
  required bool alarm,
}) async {
  if (kIsWeb) return;
  await initLocalNotifications();
  await _plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: alarm ? _alarmDetails() : _infoDetails(),
  );
}

Future<void> cancelLocal(int id) async {
  if (kIsWeb) return;
  await initLocalNotifications();
  await _plugin.cancel(id: id);
}

/// Lokaler Wecker als Absicherung, falls das Handy kein Netz hat.
Future<void> scheduleLocalDueAlarm(String checkinId, DateTime deadline) async {
  if (kIsWeb) return;
  await initLocalNotifications();
  final when = tz.TZDateTime.from(deadline.toUtc(), tz.UTC);
  if (when.isBefore(tz.TZDateTime.now(tz.UTC))) return;
  final id = notificationIdFor(checkinId);
  await _plugin.cancel(id: id);
  await _plugin.zonedSchedule(
    id: id,
    scheduledDate: when,
    notificationDetails: _alarmDetails(),
    androidScheduleMode: AndroidScheduleMode.alarmClock,
    title: '⏰ Zeit ist um!',
    body: 'Alles in Ordnung? Bitte die App öffnen und bestätigen.',
  );
}

Future<void> requestAndroidPermissions({required bool traveler}) async {
  if (kIsWeb) return;
  await initLocalNotifications();
  final android = _plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.requestNotificationsPermission();
  if (traveler) {
    await android?.requestExactAlarmsPermission();
  }
  await android?.requestFullScreenIntentPermission();
}

/// Wird bei Daten-Nachrichten im Hintergrund aufgerufen (eigener Isolate).
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  await handleDataMessage(message);
}

/// Server schickt Daten-Nachrichten an Android-Geräte:
/// type, title, body, alarm ('1'/'0'), checkinId
Future<void> handleDataMessage(RemoteMessage message) async {
  if (kIsWeb) return;
  final d = message.data;
  final title = d['title'] ?? message.notification?.title;
  final body = d['body'] ?? message.notification?.body;
  if (title == null) return;
  final cid = d['checkinId'] ?? '';
  final alarm = d['alarm'] == '1';
  final id = d['type'] == 'due' && cid.isNotEmpty
      ? notificationIdFor(cid)
      : (cid.hashCode ^ (d['type'] ?? '').hashCode) & 0x7fffffff;
  if (d['type'] == 'stop' && cid.isNotEmpty) {
    await cancelLocal(notificationIdFor(cid));
    return;
  }
  await showLocal(id: id, title: title, body: body ?? '', alarm: alarm);
}

/// Push einrichten und Token speichern.
Future<String?> setupPush() async {
  final fm = FirebaseMessaging.instance;
  final settings = await fm.requestPermission(alert: true, sound: true);
  if (settings.authorizationStatus == AuthorizationStatus.denied) {
    return null;
  }
  String? token;
  if (kIsWeb) {
    if (kVapidKey.isEmpty) return null;
    token = await fm.getToken(vapidKey: kVapidKey);
  } else {
    token = await fm.getToken();
  }
  if (token != null) {
    await FamilyService.instance.saveToken(token, web: kIsWeb);
  }
  fm.onTokenRefresh.listen(
      (t) => FamilyService.instance.saveToken(t, web: kIsWeb));
  return token;
}

void listenForeground() {
  FirebaseMessaging.onMessage.listen((m) {
    if (kIsWeb) return; // Web: Anzeige in der offenen App reicht.
    handleDataMessage(m);
  });
}
