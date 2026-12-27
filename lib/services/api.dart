import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart' show Position;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_log.dart';
import 'battery_service.dart';
import 'e2e.dart';
import 'location_service.dart';
import 'models.dart';
import 'i18n.dart';
import 'outbox.dart';
import 'fall_detector.dart';
import 'steps.dart';

/// Server-Adresse, mit der die App gebaut wurde (beim Koppeln änderbar).
const String kDefaultServer =
    String.fromEnvironment('SERVER_URL', defaultValue: 'https://mom.2442.io');

class ApiException implements Exception {
  final String message;
  final int status;
  ApiException(this.message, this.status);
  @override
  String toString() => message;
}

/// Verbindung zum Mom-Watch-Server (PHP). Gekoppelt wird einmal per Code,
/// danach weist sich die App mit einem Geräte-Token aus.
/// Ungelesene Chat-Nachrichten (für das Abzeichen unten).
final chatUnread = ValueNotifier<int>(0);

/// Mein täglicher Check-in (für den Vollbild-Wecker, der sich selbst öffnet).
final dailyState = ValueNotifier<DailyMine?>(null);

/// Letzter Stand vom Server (für Seiten, die sich mit aktualisieren).
final appState = ValueNotifier<AppState?>(null);

/// Gewählter Reiter unten (0 Übersicht, 1 Check-in, 2 Chat, 3 Netzwerke, 4 Einstellungen).
final homeTab = ValueNotifier<int>(0);

/// Zuletzt selbst gemeldet (lokal): verhindert, dass der Wecker nach dem Melden ohne Netz wieder aufgeht.
DateTime? lastDailyAnswer;
void dailyAnswered(DateTime t) => lastDailyAnswer = t;

class Api {
  Api._();
  static final instance = Api._();

  String server = kDefaultServer;
  String? token;
  String _role = 'kind';
  String get role => _role;
  set role(String r) {
    _role = r;
    seniorMode.value = r == 'mama';
  }

  /// Einfache App (Mama): alles groß (siehe SeniorScope).
  static final seniorMode = ValueNotifier<bool>(false);
  AppState? last;

  bool get paired => token != null;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    server = p.getString('server') ?? kDefaultServer;
    token = p.getString('token');
    role = p.getString('role') ?? 'kind';
  }

  Future<void> unpair() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('token');
    await p.remove('role');
    await p.remove(_cacheKey);
    await p.remove(_cacheAtKey);
    cachedAt.value = null;
    role = 'kind';
    token = null;
    last = null;
  }

  Uri _u(String path) => Uri.parse('${server.replaceAll(RegExp(r'/+$'), '')}/api$path');

  /// Nur für Bildschirmfotos/Tests: Antworten ohne Server.
  static Future<Map<String, dynamic>> Function(String method, String path, Map<String, dynamic>? body)? mock;

  Future<Map<String, dynamic>> _call(String method, String path,
      [Map<String, dynamic>? body, Duration wait = const Duration(seconds: 20)]) async {
    if (mock != null) return mock!(method, path, body);
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Accept-Language': I18n.lang.value,
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final http.Response r;
    try {
      r = method == 'GET'
          ? await http.get(_u(path), headers: headers).timeout(wait)
          : await http
              .post(_u(path), headers: headers, body: jsonEncode(body ?? {}))
              .timeout(wait);
    } catch (e) {
      if (Outbox.online.value) AppLog.warn('Netz', 'Server nicht erreichbar: ${e.runtimeType} $e');
      Outbox.markOffline();
      throw ApiException(tr('Keine Verbindung zum Server.'), 0);
    }
    Map<String, dynamic> data;
    try {
      data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      // Keine JSON-Antwort: Sperre (z. B. IP abgelehnt), Wartungsseite, Proxy – für die App wie „nicht erreichbar“,
      // damit Postausgang und zuletzt gespeicherter Stand greifen.
      if (Outbox.online.value) AppLog.warn('Netz', 'Antwort ist kein JSON (${r.statusCode})');
      Outbox.markOffline();
      throw ApiException(tr('Keine Verbindung zum Server.') + ' (${r.statusCode})', 0);
    }
    if (!Outbox.online.value) AppLog.info('Netz', 'Server wieder erreichbar');
    Outbox.markOnline(true);
    if (r.statusCode >= 400) {
      if (r.statusCode != 404 || !path.startsWith('/e2e/')) AppLog.warn('Netz', '$method ${path.split('?').first}: ${r.statusCode} ${data['error'] ?? ''}');
      throw ApiException(data['error'] as String? ?? 'Fehler ${r.statusCode}', r.statusCode);
    }
    return data;
  }

  void _setServer(String serverUrl) {
    server = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (!server.startsWith('http')) server = 'https://$server';
  }

  /// Anmelden aus der App: Geheimnis erzeugen, Adresse für den Browser.
  ({String nonce, String url}) loginStart(String serverUrl, {String invite = ''}) {
    _setServer(serverUrl);
    final r = Random.secure();
    final nonce = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    final inv = RegExp(r'[A-Za-z0-9_-]{20,40}$').firstMatch(invite.trim())?.group(0) ?? '';
    return (nonce: nonce, url: '$server/app-login/$nonce${inv.isNotEmpty ? '?invite=$inv' : ''}');
  }

  /// true, sobald die Anmeldung im Browser geklappt hat (dann ist die App gekoppelt).
  Future<bool> loginPoll(String nonce, String device) async {
    final r = await _call('POST', '/login-poll', {'nonce': nonce, 'device': device});
    if (r['token'] == null) return false;
    await _store(r);
    return true;
  }

  Future<void> _store(Map<String, dynamic> r) async {
    token = r['token'] as String;
    role = r['role'] as String? ?? 'kind';
    final p = await SharedPreferences.getInstance();
    await p.setString('server', server);
    await p.setString('token', token!);
    await p.setString('role', role);
    await p.remove(_cacheKey); // neues Konto: alten Stand nicht zeigen
    await p.remove(_cacheAtKey);
  }

  Future<void> pair(String serverUrl, String code, String device) async {
    _setServer(serverUrl);
    token = null;
    final r = await _call('POST', '/pair', {'code': code.trim(), 'device': device});
    await _store(r);
  }

  /// Stand übernehmen. [cached]: vom Handy (ohne Verbindung), sonst frisch vom Server.
  Future<AppState> _state(Map<String, dynamic> j, {bool cached = false}) async {
    final known = last;
    final st = AppState.fromJson(j);
    // Ende-zu-Ende: Link und Standort der Meldungen auf diesem Handy entschlüsseln
    for (final c in [if (st.checkin != null) st.checkin!, ...st.open, ...st.recent]) {
      if (c.secret != null && mock == null) c.applySecret(await E2e.openJson(c.secret));
    }
    last = st;
    role = st.role;
    _applied++;
    if (!cached) {
      cachedAt.value = null;
      // Jeden Stand merken, auch den nach „Ich bin unterwegs“: sonst zeigt ein Funkloch gleich nach dem
      // Losfahren den Stand von vor der Tour.
      _saveCache(j);
    }
    // Nur der Server beendet die Ortung. Ein gespeicherter Stand darf sie höchstens nach dem App-Start beginnen.
    _followTrip(cached ? known ?? st : st);
    dailyState.value = st.daily;
    appState.value = st;
    if (j['chat_unread'] is num) chatUnread.value = (j['chat_unread'] as num).toInt();
    return st;
  }

  int _applied = 0; // zählt jeden übernommenen Stand
  DateTime _askedAt = DateTime.fromMillisecondsSinceEpoch(0); // zuletzt beim Server nach dem Stand gefragt

  /// Bei ausgeschaltetem Bildschirm (etwa jede Minute): Unterwegs kommt der Stand ohnehin mit jedem
  /// gesendeten Standort zurück, nur sonst wird alle 5 Minuten nachgefragt. Liefert den aktuellen Stand.
  Future<AppState?> backgroundTick() async {
    final st = last;
    if (st == null || DateTime.now().difference(_askedAt) >= const Duration(minutes: 5)) return state();
    _followTrip(st); // geplante Tour beginnt jetzt
    return st;
  }

  String? _loggedTrip;

  /// Standort, Sturzerkennung und Schritte passend zur eigenen Tour ein- oder ausschalten.
  void _followTrip(AppState st) {
    if (st.checkin?.id != _loggedTrip) {
      final c = st.checkin;
      AppLog.info('Tour', c == null ? 'Keine eigene Tour mehr offen' : 'Eigene Tour offen: ${c.activity}, Standort ${c.locEvery == 0 ? 'live' : c.locEvery < 0 ? 'aus' : 'alle ${c.locEvery} Min.'}');
      _loggedTrip = c?.id;
    }
    // Live-Standort, solange die eigene Meldung läuft (geplante erst ab 5 Min. vor Start)
    final mine = st.checkin;
    final live = mine != null && mine.startedAt.isBefore(DateTime.now().add(const Duration(minutes: 5)));
    if (mock == null) {
      LiveLocation.follow(live ? mine.id : null, (id, pos) => sendLocation(id, pos), every: mine?.locEvery ?? 0)
          .catchError((Object e) => AppLog.warn('GPS', 'Ortung nicht gestartet: $e'));
      FallDetector.follow(mine != null && !mine.startedAt.isAfter(DateTime.now()));
      // Akku und Schritte der Tour: während der eigenen Tour öfter melden. Schritte zählen NUR dann.
      final going = mine != null && !mine.startedAt.isAfter(DateTime.now());
      SharedPreferences.getInstance().then((p) => p.setBool(ownTripKey, going)).catchError((_) => false);
      Steps.trip(going);
    }
  }

  // ── Ende-zu-Ende ──
  bool _e2eRegistered = false;
  final _keyCache = <String, (DateTime, List<String>)>{};

  /// Eigenen öffentlichen Schlüssel beim Server melden (einmal pro Start).
  Future<void> e2eRegister() async {
    if (_e2eRegistered || mock != null || !paired) return;
    try {
      final pub = await E2e.ensure();
      await _call('POST', '/e2e/key', {'pub': pub, 'label': 'Android'});
      _e2eRegistered = true;
    } catch (e) {
      debugPrint('E2E-Schlüssel nicht gemeldet: $e');
    }
  }

  /// Öffentliche Schlüssel der Empfänger (chat=…, networks=…, checkin=…). Null: Server kennt kein Ende-zu-Ende.
  Future<List<String>?> e2eKeys(String query, {String? chat}) async {
    final ck = chat ?? query;
    final hit = _keyCache[ck];
    if (hit != null && DateTime.now().difference(hit.$1).inMinutes < 2) return hit.$2;
    await e2eRegister();
    try {
      final r = await _call('GET', chat != null ? '/chats/$chat/keys' : '/e2e/keys?$query');
      final keys = [for (final k in (r['keys'] as List? ?? [])) '${(k as Map)['pub']}'];
      final me = E2e.publicKey;
      if (me != null && !keys.contains(me)) keys.add(me);
      _keyCache[ck] = (DateTime.now(), keys);
      return keys;
    } on ApiException catch (e) {
      if (e.status == 404) return null; // älterer Server
      rethrow;
    }
  }

  /// Link und/oder Standort als Umschlag für die Empfänger. Null: unverschlüsselt senden (älterer Server).
  Future<Map<String, dynamic>?> _secret(String query, {String link = '', Map<String, dynamic> loc = const {}}) async {
    if (link.isEmpty && loc.isEmpty) return {};
    final keys = await e2eKeys(query);
    if (keys == null) return null;
    final normalized = link.isEmpty || RegExp(r'^https?://', caseSensitive: false).hasMatch(link) ? link : 'https://$link';
    return {
      'secret': await E2e.sealJson({if (normalized.isNotEmpty) 'link': normalized, ...loc}, keys),
      'secret_loc': loc.isNotEmpty,
    };
  }

  /// Zuletzt geladener Stand liegt auf dem Handy (für die Anzeige ohne Verbindung).
  static const _cacheKey = 'state_cache';
  static const _cacheAtKey = 'state_cache_at';

  /// Gesetzt, solange die Übersicht den gespeicherten Stand zeigt (Zeitpunkt, an dem er geladen wurde).
  static final cachedAt = ValueNotifier<DateTime?>(null);

  Future<AppState> state() async {
    e2eRegister();
    _askedAt = DateTime.now();
    final before = _applied;
    final Map<String, dynamic> j;
    try {
      j = await _call('GET', '/state');
    } on ApiException catch (e) {
      // Server nicht erreichbar: letzten Stand zeigen statt leerer Seite
      if (e.status != 0 || mock != null) rethrow;
      final cached = await _loadCache();
      if (cached == null) rethrow;
      cachedAt.value = cached.$1;
      return _state(cached.$2, cached: true);
    }
    // Während der Anfrage kam ein neuerer Stand (z. B. „Ich bin unterwegs“ gedrückt): Diese Antwort ist
    // älter und würde die gerade begonnene Ortung wieder beenden.
    final newer = last;
    if (before != _applied && newer != null && cachedAt.value == null) return newer;
    final s = await _state(j);
    reportBattery(); // nebenbei, Fehler egal
    return s;
  }

  /// Beim App-Start: gespeicherten Stand sofort zeigen, bis der Server antwortet (kein leerer Bildschirm).
  Future<void> warmStart() async {
    if (!paired || last != null || mock != null) return;
    final cached = await _loadCache();
    if (cached == null) return;
    try {
      await _state(cached.$2, cached: true);
    } catch (_) {}
  }

  Future<void> _saveCache(Map<String, dynamic> j) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_cacheKey, jsonEncode(j));
      await p.setInt(_cacheAtKey, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  Future<(DateTime, Map<String, dynamic>)?> _loadCache() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_cacheKey);
      final at = p.getInt(_cacheAtKey);
      if (raw == null || at == null) return null;
      return (DateTime.fromMillisecondsSinceEpoch(at), jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  // ── Hilfe ──
  Future<Map<String, dynamic>> help({String? ask, String? answerId, String? answer}) async => ask != null
      ? _call('POST', '/help', {'question': ask})
      : answerId != null
          ? _call('POST', '/help/$answerId/answer', {'answer': answer ?? ''})
          : _call('GET', '/help');

  /// Akkustand melden (für die Warnung bei 15 %). Höchstens alle 10 Minuten, außer der Wert ist neu niedrig.
  /// Akku (und Schritte: [stepsLife] = Gesamtsumme, [stepDays] = Schritte pro Tag) melden.
  Future<void> battery(int level, bool charging, {int? stepsLife, Map<String, int>? stepDays}) async => _call('POST', '/battery', {
        'level': level,
        'charging': charging,
        if (stepsLife != null) 'steps_life': stepsLife,
        if (stepDays != null && stepDays.isNotEmpty) 'steps_days': stepDays,
      });

  Future<Map<String, dynamic>> _loc() async {
    final pos = await LocationService.current();
    if (pos == null) return {};
    return {'lat': pos.latitude, 'lng': pos.longitude, 'acc': pos.accuracy};
  }

  // ── Mama ──
  Future<AppState> start(String activity, int minutes) async {
    final loc = await _loc();
    final sec = await _secret('', loc: loc);
    await Steps.request(once: true);
    final meter = await meterNow();
    return _state(await _call('POST', '/checkins', {'activity': activity, 'minutes': minutes, ...(sec ?? loc), if (meter.isNotEmpty) 'meter': meter}));
  }

  Future<AppState> extend(String id, int minutes, [String reason = '']) async {
    final s = await _offline(
        () async => _state(await _call('POST', '/checkins/$id/extend', {'minutes': minutes, 'reason': reason})),
        'extend', {'id': id, 'minutes': minutes, 'reason': reason}, tr('Verlängert um {m} Min.', {'m': minutes}));
    sendLocation(id).catchError((_) {}); // Standort verschlüsselt hinterher
    return s;
  }

  /// Ohne Netz: Aktion im Postausgang speichern und [QueuedOffline] werfen (die Seite zeigt das an).
  Future<T> _offline<T>(Future<T> Function() f, String kind, Map<String, dynamic> args, String label) async {
    try {
      return await f();
    } on ApiException catch (e) {
      if (e.status != 0 || mock != null) rethrow;
      throw QueuedOffline(await Outbox.add(kind, args, label));
    }
  }

  /// Was der Postausgang später sendet (einmal beim Start eingetragen).
  void registerOutbox() {
    Outbox.runners.addAll({
      'finish': (it) async => _state(await _call('POST', '/checkins/${it.args['id']}/finish',
          {'at': it.at.millisecondsSinceEpoch ~/ 1000, if (it.args['meter'] is Map) 'meter': it.args['meter']})),
      'cancel': (it) async => _state(await _call('POST', '/checkins/${it.args['id']}/cancel',
          {'reason': it.args['reason'] ?? '', if (it.args['meter'] is Map) 'meter': it.args['meter']})),
      'extend': (it) async => _state(await _call('POST', '/checkins/${it.args['id']}/extend', {'minutes': it.args['minutes'], 'reason': it.args['reason'] ?? ''})),
      'daily': (it) async {
        final loc = (it.args['loc'] as Map?)?.cast<String, dynamic>() ?? {};
        Map<String, dynamic>? sec;
        if (loc.isNotEmpty) {
          try {
            sec = await _secret('', loc: loc);
          } catch (_) {}
        }
        await _state(await _call('POST', '/daily/answer', {
          'code': it.args['code'], 'note': it.args['note'] ?? '', 'at': it.at.millisecondsSinceEpoch ~/ 1000, ...(sec ?? loc)}));
      },
      'sos': (it) async {
        final loc = (it.args['loc'] as Map?)?.cast<String, dynamic>() ?? {};
        Map<String, dynamic>? sec;
        try {
          sec = await _secret('', loc: loc);
        } catch (_) {}
        await _state(await _call('POST', '/sos', {'reason': it.args['reason'] ?? '', ...(sec ?? loc)}));
      },
      'chat': (it) async => chat('${it.args['chat']}', send: '${it.args['text']}', queue: false),
    });
  }

  /// Eigene Aktivität anlegen bzw. entfernen („Was?“ selbst definieren).
  Future<AppState> addActivity(String label, String emoji) async =>
      _state(await _call('POST', '/activities', {'label': label, 'emoji': emoji}));
  Future<AppState> removeActivity(String label) async =>
      _state(await _call('POST', '/activities/delete', {'label': label}));

  /// Unterwegs melden (alle): Tour-Link, Zeitfenster, Netzwerke. [custom]: eigene Aktivität.
  Future<AppState> startTrip({
    required String activity,
    Activity? custom,
    required DateTime until,
    DateTime? startsAt,
    String title = '',
    String link = '',
    String note = '',
    List<String>? networks,
    int locEvery = 0,
    List<String> companions = const [],
  }) async {
    final loc = locEvery < 0 ? <String, dynamic>{} : await _loc();
    final sec = await _secret(networks != null ? 'networks=${networks.join(',')}' : '', link: link.trim(), loc: loc);
    // Akku und Schritte zum Start (Verbrauch und Schritte der Tour stehen danach im Verlauf)
    await Steps.request(once: true);
    final meter = startsAt == null ? await meterNow() : <String, dynamic>{};
    return _state(await _call('POST', '/checkins', {
      if (meter.isNotEmpty) 'meter': meter,
      'activity': activity,
      'until': until.millisecondsSinceEpoch ~/ 1000,
      if (startsAt != null) 'starts_at': startsAt.millisecondsSinceEpoch ~/ 1000,
      'minutes': until.difference(startsAt ?? DateTime.now()).inMinutes,
      'title': title,
      'note': note,
      if (custom != null) ...{'activity_label': custom.label, 'emoji': custom.emoji},
      if (networks != null) 'networks': networks,
      'loc_every': locEvery,
      if (companions.isNotEmpty) 'with': companions,
      // Ende-zu-Ende: Link und Standort nur im Umschlag; älterer Server: wie bisher
      ...(sec ?? {'link': link, ...loc}),
    }));
  }

  /// Standort während der Tour: 0 live, N alle N Min., -1 nicht teilen. Beim Ausschalten bleibt der Tour-Link (neuer Umschlag ohne Standort).
  Future<AppState> setLocMode(Checkin c, int every) async {
    Map<String, dynamic> extra = {};
    if (every < 0 && c.secret != null) {
      final link = c.link ?? '';
      final sec = link.isEmpty ? <String, dynamic>{} : await _secret('checkin=${c.id}', link: link);
      extra = {'secret': sec?['secret'] ?? ''};
    }
    final s = await _state(await _call('POST', '/checkins/${c.id}/locmode', {'every': every, ...extra}));
    if (every >= 0) sendLocation(c.id).catchError((_) {});
    return s;
  }

  Future<AppState> cancel(String id, String reason) async {
    final meter = await meterNow();
    return _offline(
        () async => _state(await _call('POST', '/checkins/$id/cancel', {'reason': reason, if (meter.isNotEmpty) 'meter': meter})),
        'cancel', {'id': id, 'reason': reason, if (meter.isNotEmpty) 'meter': meter}, tr('Abgebrochen'));
  }

  /// [label]: „Bin zurück“ / „Bin angekommen“ (für die Anzeige im Postausgang).
  Future<AppState> finish(String id, {String? label}) async {
    final meter = await meterNow();
    return _offline(
        () async => _state(await _call('POST', '/checkins/$id/finish', {if (meter.isNotEmpty) 'meter': meter})),
        'finish', {'id': id, if (meter.isNotEmpty) 'meter': meter}, label ?? tr('Bin zurück'));
  }

  /// Standort zur laufenden Meldung schicken. [pos] aus dem Live-Standort, sonst wird neu gemessen.
  /// loc_ts = Messzeit, damit ein älterer Fix nicht als „jetzt“ angezeigt wird.
  Future<void> sendLocation(String id, [Position? pos]) async {
    pos ??= await LocationService.current();
    if (pos == null) return;
    final l = {'lat': pos.latitude, 'lng': pos.longitude, 'acc': pos.accuracy};
    final sec = await _secret('checkin=$id', loc: l);
    final before = _applied;
    final j = await _call('POST', '/checkins/$id/location', {...(sec ?? l), 'loc_ts': pos.timestamp.millisecondsSinceEpoch ~/ 1000});
    // Die Antwort ist der ganze Stand: übernehmen statt extra abzufragen. Kam inzwischen ein anderer
    // Stand (z. B. „Bin zurück“ gedrückt), ist dieser hier älter und zählt nicht.
    if (before == _applied) {
      try {
        await _state(j);
        _askedAt = DateTime.now();
      } catch (e) {
        debugPrint('Stand nach Standort: $e');
      }
    }
    reportBattery(); // Akku und Schritte der Tour nebenbei (höchstens alle 5 Minuten)
  }

  /// Notruf: Standort verschlüsselt; klappt das nicht (kein Netz zum Schlüsselholen), lieber unverschlüsselt als gar nicht.
  Future<AppState> sos(String reason) async {
    final loc = await _loc();
    Map<String, dynamic>? sec;
    try {
      sec = await _secret('', loc: loc);
    } catch (_) {}
    return _offline(() async => _state(await _call('POST', '/sos', {'reason': reason, ...(sec ?? loc)})),
        'sos', {'reason': reason, 'loc': loc}, tr('Notruf'));
  }

  // ── Täglicher Check-in ──
  /// Code abgeben: ok | problem | alarm. Bei Rot geht der Standort mit (verschlüsselt, wenn möglich).
  Future<AppState> dailyAnswer(String code, {String note = ''}) async {
    Map<String, dynamic> extra = {};
    if (code == 'alarm') {
      final loc = await _loc();
      Map<String, dynamic>? sec;
      try {
        sec = await _secret('', loc: loc);
      } catch (_) {}
      extra = sec ?? loc;
    }
    try {
      final s = await _state(await _call('POST', '/daily/answer', {'code': code, 'note': note, ...extra}));
      dailyAnswered(DateTime.now());
      return s;
    } on ApiException catch (e) {
      if (e.status != 0 || mock != null) rethrow;
      dailyAnswered(DateTime.now()); // Wecker nicht erneut läuten lassen
      final loc = extra.containsKey('secret') ? await _loc() : extra;
      throw QueuedOffline(await Outbox.add('daily', {'code': code, 'note': note, if (loc.isNotEmpty) 'loc': loc},
          tr('Check-in {c}', {'c': code == 'ok' ? tr('Grün') : code == 'problem' ? tr('Gelb') : tr('Rot')})));
    }
  }

  Future<AppState> dailyCare(String slotId) async => _state(await _call('POST', '/daily/$slotId/care'));

  /// Wen ich einrichten darf (ich selbst und Leute in Netzwerken, die ich verwalte), mit Plan.
  Future<Map<String, dynamic>> dailyPlans() async => _call('GET', '/daily/plans');

  Future<Map<String, dynamic>> saveDailyPlan(String memberId, Map<String, dynamic> plan) async =>
      _call('POST', '/daily/plans/$memberId', plan);

  /// „Nochmal erinnern“: alle, die die eigene Meldung noch nicht bestätigt haben, bekommen sie erneut mit Ton.
  Future<AppState> nudge(String id) async =>
      _state(await _call('POST', '/checkins/$id/nudge'));

  // ── Kinder ──
  /// Knopf direkt in der Meldung („Gesehen“ / „Ich kümmere mich“): nur senden, ohne Zustand zu verarbeiten
  /// (läuft auch im Hintergrund, wenn die App zu ist).
  Future<void> quickAction(String id, String action) async {
    if (action != 'ack' && action != 'care') return;
    await _call('POST', '/checkins/$id/$action');
  }

  Future<AppState> ack(String id) async =>
      _state(await _call('POST', '/checkins/$id/ack'));
  Future<AppState> care(String id) async =>
      _state(await _call('POST', '/checkins/$id/care'));
  Future<AppState> close(String id) async =>
      _state(await _call('POST', '/checkins/$id/close'));

  // ── Netzwerke ──
  List<NetworkDetail> _nets(Map<String, dynamic> j) =>
      ((j['networks'] as List?) ?? [])
          .map((e) => NetworkDetail.fromJson(e as Map<String, dynamic>))
          .toList();

  Future<List<NetworkDetail>> networks() async =>
      _nets(await _call('GET', '/networks'));

  Future<List<NetworkDetail>> createNetwork(String name) async =>
      _nets(await _call('POST', '/networks', {'name': name}));

  /// Aktion in einem Netzwerk: invite, revoke, rename, role, remove, add_mama,
  /// pair, edit, leave, delete. Antwort enthält ggf. link (Einladung) oder code.
  Future<Map<String, dynamic>> networkAction(String id, String action,
          [Map<String, dynamic> body = const {}]) async =>
      _call('POST', '/networks/$id/$action', body);

  Future<Map<String, dynamic>> acceptInvite(String linkOrToken) async =>
      _call('POST', '/invites/accept', {'token': linkOrToken});

  /// Persönliche Einladung annehmen (true) oder ablehnen (false).
  Future<Map<String, dynamic>> answerInvite(String id, bool accept) async =>
      _call('POST', '/invites/$id/${accept ? 'accept' : 'decline'}');

  // ── Chat ──
  /// Reaktionen aller zuletzt geladenen Nachrichten des offenen Chats (auch ältere).
  Map<String, List<Reaction>> chatReactions = {};
  List<String> reactionChoices = const ['👍', '❤️', '😂', '😮', '😢', '🙏'];

  /// Reaktion setzen / ändern / gleichen Smiley noch einmal = entfernen. Liefert alle Reaktionen des Chats.
  Future<Map<String, List<Reaction>>> react(String chat, String messageId, String emoji) async {
    final r = await _call('POST', '/chats/$chat/react', {'id': messageId, 'emoji': emoji});
    return chatReactions = Reaction.map(r['reactions']);
  }

  Future<List<ChatInfo>> chats() async {
    final list = ((await _call('GET', '/chats'))['chats'] as List? ?? [])
        .map((e) => ChatInfo.fromJson(e as Map<String, dynamic>))
        .toList();
    chatUnread.value = list.fold(0, (a, c) => a + c.unread);
    return list;
  }

  Future<List<ChatMessage>> chat(String key, {int after = 0, String? send, String? fileName, List<int>? fileBytes, String? mime, bool queue = true}) async {
    if (queue && send != null && send.trim().isNotEmpty && fileBytes == null) {
      // Text ohne Netz: im Postausgang merken (bleibt bis zum Senden nur auf diesem Handy)
      return _offline(() => chat(key, send: send, queue: false), 'chat', {'chat': key, 'text': send},
          tr('Nachricht: „{t}“', {'t': send.length > 30 ? '${send.substring(0, 30)}…' : send}));
    }
    Map<String, dynamic> r;
    if (send != null || fileBytes != null) {
      final keys = mock == null ? await e2eKeys('', chat: key) : null;
      if (keys != null) {
        // Ende-zu-Ende: Text und Dateischlüssel im Umschlag, Datei als Geheimtext
        final msg = <String, dynamic>{'text': send ?? ''};
        String kind = 'text';
        String? blob;
        if (fileBytes != null) {
          final f = await E2e.sealFile(fileBytes);
          final m = mime ?? _mimeOf(fileName ?? '');
          kind = m.startsWith('image/') ? 'image' : 'file';
          msg['file'] = {'name': fileName ?? 'datei', 'mime': m, 'size': fileBytes.length, 'key': f.key, 'nonce': f.nonce};
          blob = base64Encode(f.blob);
        }
        r = await _call('POST', '/chats/$key', {
          'e2e': {'env': await E2e.sealJson(msg, keys), 'kind': kind, if (blob != null) 'blob': blob},
        }, Duration(seconds: fileBytes != null ? 120 : 20));
      } else {
        r = await _call('POST', '/chats/$key', {
          'text': send ?? '',
          if (fileBytes != null) 'file': {'name': fileName ?? 'datei', 'data': base64Encode(fileBytes)},
        }, Duration(seconds: fileBytes != null ? 120 : 20));
      }
    } else {
      r = await _call('GET', '/chats/$key?after=$after');
    }
    final list = ((r['messages'] as List?) ?? []).map((e) => ChatMessage.fromJson(e as Map<String, dynamic>)).toList();
    chatReactions = Reaction.map(r['reactions']);
    if (r['reaction_choices'] is List) reactionChoices = [for (final e in r['reaction_choices'] as List) '$e'];
    for (final m in list) {
      if (m.e2e == null) continue;
      final j = await E2e.openJson(m.e2e);
      if (j == null) {
        m.locked = true;
        m.text = tr('🔒 Auf diesem Handy nicht lesbar');
        continue;
      }
      m.text = '${j['text'] ?? ''}';
      final f = j['file'];
      if (f is Map && m.file != null) {
        m.file!
          ..name = '${f['name'] ?? 'datei'}'
          ..mime = '${f['mime'] ?? 'application/octet-stream'}'
          ..size = (f['size'] as num?)?.toInt() ?? m.file!.size
          ..image = RegExp(r'^image/(jpeg|png|gif|webp)$').hasMatch('${f['mime']}')
          ..key = '${f['key']}'
          ..nonce = '${f['nonce']}';
      }
    }
    return list;
  }

  static String _mimeOf(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.gif')) return 'image/gif';
    if (n.endsWith('.pdf')) return 'application/pdf';
    return 'application/octet-stream';
  }

  /// Bild/Datei einer Nachricht (mit Anmeldung, für Image.network und zum Herunterladen).
  Uri chatFileUrl(String key, String id) => _u('/chats/$key/file/$id');
  Map<String, String> get authHeaders => {if (token != null) 'Authorization': 'Bearer $token'};

  final _fileCache = <String, List<int>>{};

  /// Datei einer Nachricht laden (bei Ende-zu-Ende gleich entschlüsselt).
  Future<List<int>> chatFile(String key, ChatFile f) async {
    final hit = _fileCache[f.id];
    if (hit != null) return hit;
    try {
      final r = await http.get(chatFileUrl(key, f.id), headers: authHeaders).timeout(const Duration(seconds: 120));
      if (r.statusCode == 200) {
        final data = f.key != null ? await E2e.openFile(r.bodyBytes, f.key!, f.nonce!) : r.bodyBytes;
        if (data != null) {
          if (data.length < 3 * 1024 * 1024) _fileCache[f.id] = data;
          return data;
        }
      }
    } catch (_) {}
    throw ApiException(tr('Die Datei konnte nicht geladen werden.'), 0);
  }

  /// Verlauf nach Woche/Monat/Jahr, Seite 0 = aktueller Zeitraum.
  /// Route einer Tour (für die Karte). Nur Punkte nach [since] (Unix-Sekunden).
  Future<Map<String, dynamic>> track(String id, {int since = 0, int max = 600}) async =>
      _call('GET', '/checkins/$id/track?since=$since&max=$max');

  Future<HistoryPage> history({String group = 'week', int page = 0}) async =>
      HistoryPage.fromJson(await _call('GET', '/history?group=$group&page=$page'));

  /// Schritte: [period] day|week|month|year, [offset] 0 = jetzt, 1 = davor …; [scope] '' = ich und alle aus meinen Netzwerken, sonst Netzwerk-ID.
  Future<StepStats> stepStats({String period = 'week', int offset = 0, String scope = ''}) async =>
      StepStats.fromJson(await _call('GET', '/steps?period=$period&offset=$offset&network=${Uri.encodeQueryComponent(scope)}'));

  Future<Map<String, dynamic>> stats({int days = 30, String? network}) async =>
      _call('GET', '/stats?days=$days${network != null ? '&network=$network' : ''}');

  // ── Profil und Verwaltung ──
  Future<AppState> saveProfile(String name, String phone) async =>
      _state(await _call('POST', '/me', {'name': name, 'phone': phone}));

  Future<String> sendTest({required bool alarm}) async =>
      (await _call('POST', '/me/test', {'alarm': alarm}))['msg'] as String? ?? '';

  Future<Map<String, dynamic>> admin([String action = '', Map<String, dynamic>? body]) async =>
      action.isEmpty ? _call('GET', '/admin') : _call('POST', '/admin/$action', body ?? {},
          // „Jetzt prüfen“ lädt die neue App (~40 MB) auf den Server, das dauert
          Duration(seconds: action == 'app-check' ? 300 : 20));

  Future<void> pushToken(String t) async =>
      _call('POST', '/push-token', {'token': t, 'platform': 'android'});
}
