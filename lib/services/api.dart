import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'battery_service.dart';
import 'location_service.dart';
import 'models.dart';
import 'i18n.dart';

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

class Api {
  Api._();
  static final instance = Api._();

  String server = kDefaultServer;
  String? token;
  String role = 'kind';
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
      throw ApiException(tr('Keine Verbindung zum Server.'), 0);
    }
    Map<String, dynamic> data;
    try {
      data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('Unerwartete Antwort vom Server (${r.statusCode}).', r.statusCode);
    }
    if (r.statusCode >= 400) {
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
  }

  Future<void> pair(String serverUrl, String code, String device) async {
    _setServer(serverUrl);
    token = null;
    final r = await _call('POST', '/pair', {'code': code.trim(), 'device': device});
    await _store(r);
  }

  AppState _state(Map<String, dynamic> j) {
    last = AppState.fromJson(j);
    role = last!.role;
    if (j['chat_unread'] is num) chatUnread.value = (j['chat_unread'] as num).toInt();
    return last!;
  }

  Future<AppState> state() async {
    final s = _state(await _call('GET', '/state'));
    reportBattery(); // nebenbei, Fehler egal
    return s;
  }

  // ── Hilfe ──
  Future<Map<String, dynamic>> help({String? ask, String? answerId, String? answer}) async => ask != null
      ? _call('POST', '/help', {'question': ask})
      : answerId != null
          ? _call('POST', '/help/$answerId/answer', {'answer': answer ?? ''})
          : _call('GET', '/help');

  /// Akkustand melden (für die Warnung bei 15 %). Höchstens alle 10 Minuten, außer der Wert ist neu niedrig.
  Future<void> battery(int level, bool charging) async => _call('POST', '/battery', {'level': level, 'charging': charging});

  Future<Map<String, dynamic>> _loc() async {
    final pos = await LocationService.current();
    if (pos == null) return {};
    return {'lat': pos.latitude, 'lng': pos.longitude, 'acc': pos.accuracy};
  }

  // ── Mama ──
  Future<AppState> start(String activity, int minutes) async =>
      _state(await _call('POST', '/checkins',
          {'activity': activity, 'minutes': minutes, ...await _loc()}));

  Future<AppState> extend(String id, int minutes, [String reason = '']) async =>
      _state(await _call('POST', '/checkins/$id/extend',
          {'minutes': minutes, 'reason': reason, ...await _loc()}));

  /// Unterwegs melden (alle): Tour-Link, Zeitfenster, Netzwerke.
  Future<AppState> startTrip({
    required String activity,
    required DateTime until,
    DateTime? startsAt,
    String title = '',
    String link = '',
    String note = '',
    List<String>? networks,
  }) async =>
      _state(await _call('POST', '/checkins', {
        'activity': activity,
        'until': until.millisecondsSinceEpoch ~/ 1000,
        if (startsAt != null) 'starts_at': startsAt.millisecondsSinceEpoch ~/ 1000,
        'minutes': until.difference(startsAt ?? DateTime.now()).inMinutes,
        'title': title,
        'link': link,
        'note': note,
        if (networks != null) 'networks': networks,
        ...await _loc(),
      }));

  Future<AppState> cancel(String id, String reason) async =>
      _state(await _call('POST', '/checkins/$id/cancel', {'reason': reason}));

  Future<AppState> finish(String id) async =>
      _state(await _call('POST', '/checkins/$id/finish'));

  Future<void> sendLocation(String id) async {
    final l = await _loc();
    if (l.isEmpty) return;
    await _call('POST', '/checkins/$id/location', l);
  }

  Future<AppState> sos(String reason) async =>
      _state(await _call('POST', '/sos', {'reason': reason, ...await _loc()}));

  // ── Kinder ──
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
  Future<List<ChatInfo>> chats() async {
    final list = ((await _call('GET', '/chats'))['chats'] as List? ?? [])
        .map((e) => ChatInfo.fromJson(e as Map<String, dynamic>))
        .toList();
    chatUnread.value = list.fold(0, (a, c) => a + c.unread);
    return list;
  }

  Future<List<ChatMessage>> chat(String key, {int after = 0, String? send, String? fileName, List<int>? fileBytes}) async {
    final r = send != null || fileBytes != null
        ? await _call('POST', '/chats/$key', {
            'text': send ?? '',
            if (fileBytes != null) 'file': {'name': fileName ?? 'datei', 'data': base64Encode(fileBytes)},
          }, Duration(seconds: fileBytes != null ? 120 : 20))
        : await _call('GET', '/chats/$key?after=$after');
    return ((r['messages'] as List?) ?? [])
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Bild/Datei einer Nachricht (mit Anmeldung, für Image.network und zum Herunterladen).
  Uri chatFileUrl(String key, String id) => _u('/chats/$key/file/$id');
  Map<String, String> get authHeaders => {if (token != null) 'Authorization': 'Bearer $token'};

  Future<List<int>> chatFile(String key, String id) async {
    try {
      final r = await http.get(chatFileUrl(key, id), headers: authHeaders).timeout(const Duration(seconds: 120));
      if (r.statusCode == 200) return r.bodyBytes;
    } catch (_) {}
    throw ApiException(tr('Die Datei konnte nicht geladen werden.'), 0);
  }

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
