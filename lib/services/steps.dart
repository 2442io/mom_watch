import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Schritte aus dem Schrittzähler des Handys (nur Android, wie Samsung Health oder Google Fit).
///
/// Gezählt wird NUR, solange eine eigene Tour läuft („Ich bin unterwegs“). Außerhalb einer Tour merkt
/// sich die App nur den Zählerstand als Ausgangswert, damit die Schritte davor nicht mitzählen.
///
/// Android liefert nur „Schritte seit dem letzten Neustart“. Daraus führt die App ein kleines Buch
/// ([StepBook]): Tour-Schritte pro Tag (für „heute“) und eine laufende Gesamtsumme, die nie kleiner
/// wird, auch nicht nach einem Neustart. Der Server rechnet die Schritte einer Tour als
/// Gesamtsumme am Ende minus Gesamtsumme am Start und baut daraus auch die Tages-Statistik.
class Steps {
  static const _ch = MethodChannel('mom_watch/loud_alarm');
  static const _bookKey = 'step_book';
  static const _onKey = 'steps_on';
  static const _askedKey = 'steps_asked';
  static const _tripKey = 'steps_trip';

  /// Für Bildschirmfotos und Tests.
  static StepStatus? debugStatus;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static Future<StepStatus> status() async {
    if (debugStatus != null) return debugStatus!;
    if (!supported) return const StepStatus(available: false, granted: false);
    try {
      final m = await _ch.invokeMapMethod<String, dynamic>('stepsStatus') ?? {};
      return StepStatus(available: m['available'] == true, granted: m['granted'] == true, enabled: await enabled());
    } catch (_) {
      return const StepStatus(available: false, granted: false);
    }
  }

  /// Schritte zählen und teilen? (Einstellungen › Schritte, Standard: an)
  static Future<bool> enabled() async => (await SharedPreferences.getInstance()).getBool(_onKey) ?? true;
  static Future<void> setEnabled(bool on) async {
    await (await SharedPreferences.getInstance()).setBool(_onKey, on);
    if (!on) await keep(false);
  }

  /// Berechtigung „Körperliche Aktivität“ erfragen. [once]: nur, wenn noch nie gefragt (z. B. beim ersten Unterwegs).
  static Future<bool> request({bool once = false}) async {
    if (!supported || debugStatus != null) return debugStatus?.granted ?? false;
    final p = await SharedPreferences.getInstance();
    try {
      final st = await status();
      if (!st.available || !st.enabled) return false;
      if (st.granted) return true;
      if (once && (p.getBool(_askedKey) ?? false)) return false;
      await p.setBool(_askedKey, true);
      return await _ch.invokeMethod<bool>('stepsRequest') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Während der eigenen Tour den Sensor angemeldet lassen (manche Handys zählen sonst nicht).
  static Future<void> keep(bool on) async {
    if (!supported || debugStatus != null) return;
    try {
      await _ch.invokeMethod('stepsKeep', {'on': on && await enabled()});
    } catch (_) {}
  }

  /// Läuft eine eigene Tour? Beim Wechsel wird der Zähler noch im alten Zustand gelesen:
  /// vor dem Start als Ausgangswert (Schritte davor zählen nicht), am Ende als letzter Stand der Tour.
  static Future<void> trip(bool going) async {
    if (!supported || debugStatus != null) return;
    try {
      final p = await SharedPreferences.getInstance();
      final was = p.getBool(_tripKey) ?? false;
      if (was != going) {
        await sample(count: was);
        await p.setBool(_tripKey, going);
      }
    } catch (_) {}
    await keep(going);
  }

  /// Zähler lesen und ins Buch eintragen. Zurück: das Buch (oder null ohne Sensor/Berechtigung/abgeschaltet).
  /// [count]: neue Schritte mitzählen (Standard: nur während einer eigenen Tour), sonst nur Ausgangswert merken.
  static Future<StepBook?> sample({DateTime? now, bool? count}) async {
    if (!supported || debugStatus != null) return null;
    try {
      if (!await enabled()) return null;
      final m = await _ch.invokeMapMethod<String, dynamic>('stepsRead') ?? {};
      final raw = (m['steps'] as num?)?.toInt();
      if (raw == null) return null;
      final p = await SharedPreferences.getInstance();
      await p.reload(); // der Hintergrund schreibt auch hinein
      final book = StepBook.fromJson(p.getString(_bookKey));
      book.apply(raw, now ?? DateTime.now(), count: count ?? (p.getBool(_tripKey) ?? false));
      await p.setString(_bookKey, book.toJson());
      return book;
    } catch (e) {
      debugPrint('Schritte: $e');
      return null;
    }
  }

  /// Zuletzt eingetragenes Buch, ohne den Sensor zu lesen (für die Anzeige „heute“).
  static Future<StepBook?> lastBook() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_bookKey);
    return s == null ? null : StepBook.fromJson(s);
  }
}

class StepStatus {
  final bool available, granted, enabled;
  const StepStatus({required this.available, required this.granted, this.enabled = true});
  bool get ready => available && granted && enabled;
}

/// Buchhaltung der Schritte (reine Logik, getestet in test/steps_test.dart).
class StepBook {
  /// Letzter Zählerstand des Sensors (seit Neustart), null = noch nie gelesen.
  int? lastRaw;

  /// Gesamtsumme aller gezählten Schritte seit der ersten Messung. Wird nie kleiner.
  int life;

  /// Tour-Schritte pro Kalendertag ('2026-12-16' → 4231), die letzten [keepDays] Tage.
  final Map<String, int> days;

  static const keepDays = 8;

  /// Mehr als so viele Schritte zwischen zwei Messungen gelten als Messfehler.
  static const maxDelta = 60000;

  StepBook({this.lastRaw, this.life = 0, Map<String, int>? days}) : days = days ?? {};

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Neuen Zählerstand eintragen. Zurück: neu dazugekommene Schritte.
  /// Kleinerer Wert als zuletzt = das Handy wurde neu gestartet: dann zählt der neue Wert ganz.
  /// [count] false (keine eigene Tour): nur den Zählerstand merken, nichts zählen.
  int apply(int raw, DateTime now, {bool count = true}) {
    if (raw < 0) return 0;
    final prev = lastRaw;
    lastRaw = raw;
    if (!count) return 0;
    if (prev == null) {
      days.putIfAbsent(dayKey(now), () => 0);
      return 0; // erste Messung: nur Ausgangswert merken
    }
    var delta = raw >= prev ? raw - prev : raw;
    if (delta > maxDelta) delta = 0;
    life += delta;
    final k = dayKey(now);
    days[k] = (days[k] ?? 0) + delta;
    final cut = dayKey(now.subtract(const Duration(days: keepDays)));
    days.removeWhere((key, _) => key.compareTo(cut) <= 0);
    return delta;
  }

  int today(DateTime now) => days[dayKey(now)] ?? 0;

  /// Für den Server: heute und gestern (gestern kann sich nach Mitternacht noch ändern).
  Map<String, int> recent(DateTime now) {
    final out = <String, int>{};
    for (final d in [now, now.subtract(const Duration(days: 1))]) {
      final k = dayKey(d);
      if (days.containsKey(k)) out[k] = days[k]!;
    }
    return out;
  }

  String toJson() => jsonEncode({'raw': lastRaw, 'life': life, 'days': days});

  factory StepBook.fromJson(String? s) {
    if (s == null || s.isEmpty) return StepBook();
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      return StepBook(
        lastRaw: (j['raw'] as num?)?.toInt(),
        life: (j['life'] as num?)?.toInt() ?? 0,
        days: {for (final e in ((j['days'] as Map?) ?? {}).entries) '${e.key}': (e.value as num).toInt()},
      );
    } catch (_) {
      return StepBook();
    }
  }
}
