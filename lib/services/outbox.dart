import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'i18n.dart';
import 'visible_timer.dart';

/// Etwas, das ohne Netz gedrückt wurde und später gesendet wird.
class OutboxItem {
  final String id;
  final String kind; // daily | finish | cancel | extend | chat | sos
  final Map<String, dynamic> args;
  final String label; // für die Anzeige, z. B. „Check-in Grün“
  final DateTime at;
  OutboxItem({required this.id, required this.kind, required this.args, required this.label, required this.at});

  Map<String, dynamic> toJson() => {'id': id, 'kind': kind, 'args': args, 'label': label, 'at': at.millisecondsSinceEpoch};
  static OutboxItem? fromJson(dynamic j) {
    if (j is! Map) return null;
    return OutboxItem(
      id: '${j['id']}',
      kind: '${j['kind']}',
      args: (j['args'] as Map?)?.cast<String, dynamic>() ?? {},
      label: '${j['label'] ?? ''}',
      at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num?)?.toInt() ?? 0),
    );
  }
}

/// Wird geworfen, wenn eine Aktion ohne Netz gespeichert wurde (statt eines Fehlers).
class QueuedOffline implements Exception {
  final OutboxItem item;
  QueuedOffline(this.item);
  @override
  String toString() => tr('Kein Netz. Gespeichert – wird automatisch gesendet, sobald wieder Netz da ist.');
}

/// Postausgang ohne Netz: hält Meldungen auf dem Handy und sendet sie, sobald der Server wieder erreichbar ist.
/// [online] = false nach einem Verbindungsfehler, wieder true nach der nächsten Antwort des Servers.
class Outbox {
  Outbox._();
  static final items = ValueNotifier<List<OutboxItem>>(const []);
  static final online = ValueNotifier<bool>(true);

  /// Was zuletzt nachträglich gesendet wurde (für den grünen Hinweis), mit Zeitpunkt.
  static final sentLater = ValueNotifier<(DateTime, List<OutboxItem>)?>(null);

  /// Ausführer pro Art (gesetzt von der Api, damit hier kein Kreisbezug entsteht).
  static final runners = <String, Future<void> Function(OutboxItem)>{};

  static Timer? _timer;
  static bool _flushing = false;
  static const _key = 'outbox';

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final l = jsonDecode(p.getString(_key) ?? '[]') as List;
      items.value = [for (final j in l) ?OutboxItem.fromJson(j)];
    } catch (_) {
      items.value = const [];
    }
    _schedule();
  }

  static Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([for (final i in items.value) i.toJson()]));
  }

  static Future<OutboxItem> add(String kind, Map<String, dynamic> args, String label) async {
    final now = DateTime.now();
    final it = OutboxItem(id: '${now.microsecondsSinceEpoch}', kind: kind, args: args, label: label, at: now);
    // Gleiches Beenden/Verlängern nicht doppelt
    final once = (kind == 'finish' || kind == 'cancel') && args['id'] != null;
    items.value = [...items.value.where((x) => !(once && x.kind == kind && x.args['id'] == args['id'])), it];
    online.value = false;
    await _save();
    _schedule();
    return it;
  }

  /// Wartet etwas für diese Tour (z. B. „Bin angekommen“)?
  static OutboxItem? pendingFor(String checkinId) {
    for (final i in items.value.reversed) {
      if ('${i.args['id']}' == checkinId && (i.kind == 'finish' || i.kind == 'cancel' || i.kind == 'extend')) return i;
    }
    return null;
  }

  static void markOffline() {
    online.value = false;
    _schedule();
  }

  static void markOnline(bool ok) {
    if (online.value != ok) online.value = ok;
    if (ok && items.value.isNotEmpty) scheduleMicrotask(flush);
    _schedule();
  }

  /// Alle 20 Sekunden erneut versuchen, solange etwas wartet oder der Server nicht erreichbar war.
  static void _schedule() {
    final need = items.value.isNotEmpty || !online.value;
    if (need && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 20), (_) => retry());
    } else if (!need) {
      _timer?.cancel();
      _timer = null;
    }
  }

  /// Ohne wartende Meldungen: kurz beim Server nachfragen, ob er wieder erreichbar ist.
  static Future<void> retry() async {
    if (items.value.isNotEmpty) return flush();
    // Nur für die Anzeige „Keine Verbindung“: bei ausgeschaltetem Bildschirm nicht nötig
    if (!AppVisible.now.value) return;
    try {
      await Api.instance.state();
    } catch (_) {}
  }

  /// Der Reihe nach senden. Bricht beim ersten Verbindungsfehler ab; vom Server abgelehnte Einträge werden verworfen.
  static Future<void> flush() async {
    if (_flushing || items.value.isEmpty) return;
    _flushing = true;
    final done = <OutboxItem>[];
    try {
      for (final it in [...items.value]) {
        final run = runners[it.kind];
        try {
          if (run != null) await run(it);
          done.add(it);
        } on ApiException catch (e) {
          if (e.status == 0) break; // immer noch kein Netz
          // Server sagt nein (z. B. Tour schon beendet): nicht ewig wiederholen
          debugPrint('Postausgang: ${it.kind} abgelehnt: $e');
        } catch (e) {
          debugPrint('Postausgang: ${it.kind} Fehler: $e');
          break;
        }
        items.value = items.value.where((x) => x.id != it.id).toList();
        await _save();
      }
    } finally {
      _flushing = false;
    }
    if (done.isNotEmpty) {
      sentLater.value = (DateTime.now(), done);
      try {
        await Api.instance.state();
      } catch (_) {}
    }
    _schedule();
  }
}
