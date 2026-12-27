import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

enum LogLevel { info, warn, error }

class LogEntry {
  final DateTime at;
  final LogLevel level;
  final String area; // z. B. „GPS“, „Tour“, „Netz“
  final String text;
  const LogEntry(this.at, this.level, this.area, this.text);

  String toLine() => jsonEncode({'t': at.millisecondsSinceEpoch, 'l': level.index, 'a': area, 'x': text});

  static LogEntry? fromLine(String line) {
    try {
      final j = jsonDecode(line) as Map;
      return LogEntry(DateTime.fromMillisecondsSinceEpoch(j['t'] as int), LogLevel.values[j['l'] as int], '${j['a']}', '${j['x']}');
    } catch (_) {
      return null; // halb geschriebene Zeile
    }
  }
}

/// Fehler-Log auf diesem Handy (Einstellungen › App › Fehler-Log).
///
/// Merkt sich, was die App im Hintergrund tut und was schiefgeht. Bleibt auf dem Handy, bis man es selbst teilt.
/// Nie hineinschreiben: Koordinaten, Namen, Nachrichten, Zugangsdaten. Koordinaten in Fehlertexten entfernt [clean].
/// Jeder `debugPrint` der App landet als Warnung hier (siehe [init]).
class AppLog {
  AppLog._();

  static const keep = Duration(days: 14);
  static const maxEntries = 3000;

  /// Ältester zuerst. Neue Einträge lösen aus.
  static final entries = ValueNotifier<List<LogEntry>>(const []);

  static File? _file;
  static Future<void> _writing = Future.value();
  static bool _ready = false;

  /// Beim Start. [background]: Hintergrund-Isolat (Push, Akku-Meldung) – schreibt nur dazu, liest und kürzt nicht.
  static Future<void> init({bool background = false, Directory? dir}) async {
    if (_ready) return;
    _ready = true;
    if (dir == null) _captureErrors(); // [dir] nur in Tests
    if (kIsWeb) return;
    try {
      final f = File('${(dir ?? await getApplicationSupportDirectory()).path}/mom-watch-log.jsonl');
      if (!background) {
        final early = entries.value; // schon vor dem Laden gemerkt
        entries.value = [...await _read(f), ...early];
        await _rewrite(f);
      }
      _file = f;
    } catch (e) {
      add('Log', 'Datei nicht nutzbar: $e', level: LogLevel.warn);
    }
  }

  static void _captureErrors() {
    final print = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) add('App', message, level: LogLevel.warn);
      if (kDebugMode) print(message, wrapWidth: wrapWidth);
    };
    FlutterError.onError = (d) {
      // z. B. auch: Android verweigert den Standort-Dienst (kommt nicht über den Strom selbst)
      add('Fehler', '${d.exceptionAsString()}${_where(d.stack)}', level: LogLevel.error);
      if (kDebugMode) FlutterError.dumpErrorToConsole(d);
    };
    PlatformDispatcher.instance.onError = (e, s) {
      add('Fehler', '$e${_where(s)}', level: LogLevel.error);
      return true;
    };
  }

  /// Die ersten Zeilen des Aufrufwegs reichen zum Finden der Stelle.
  static String _where(StackTrace? s) =>
      s == null ? '' : '\n${s.toString().split('\n').where((l) => l.trim().isNotEmpty).take(6).join('\n')}';

  static void info(String area, String text) => add(area, text);
  static void warn(String area, String text) => add(area, text, level: LogLevel.warn);

  static void add(String area, String text, {LogLevel level = LogLevel.info}) {
    final e = LogEntry(DateTime.now(), level, area, clean(text));
    final list = entries.value;
    entries.value = [...list.length >= maxEntries ? list.skip(list.length - maxEntries + 1) : list, e];
    final f = _file;
    if (f == null) return;
    _writing = _writing.then((_) => f.writeAsString('${e.toLine()}\n', mode: FileMode.append)).then((_) {}, onError: (_) {});
  }

  /// Koordinaten und Geheimnisse aus fremden Fehlertexten entfernen, Länge begrenzen.
  static String clean(String s) {
    final t = s
        .replaceAll(RegExp(r'-?\b\d{1,3}\.\d{4,}'), '…')
        .replaceAll(RegExp(r'\b[A-Za-z0-9_-]{32,}\b'), '…')
        .trim();
    return t.length > 900 ? '${t.substring(0, 900)}…' : t;
  }

  static Future<List<LogEntry>> _read(File f) async {
    if (!await f.exists()) return [];
    final from = DateTime.now().subtract(keep);
    final list = [
      for (final l in const LineSplitter().convert(utf8.decode(await f.readAsBytes(), allowMalformed: true)))
        if (LogEntry.fromLine(l) case final e? when e.at.isAfter(from)) e
    ];
    return list.length > maxEntries ? list.sublist(list.length - maxEntries) : list;
  }

  static Future<void> _rewrite(File f) =>
      f.writeAsString(entries.value.map((e) => '${e.toLine()}\n').join(), flush: true);

  /// Auch Einträge aus Hintergrund-Isolaten zeigen (stehen nur in der Datei).
  static Future<void> reload() async {
    final f = _file;
    if (f == null) return;
    await _writing;
    try {
      entries.value = await _read(f);
    } catch (_) {
      /* dann eben nur das im Speicher */
    }
  }

  static Future<void> clear() async {
    entries.value = const [];
    final f = _file;
    if (f == null) return;
    await (_writing = _writing.then((_) => f.writeAsString('')).then((_) {}, onError: (_) {}));
  }

  /// Zum Teilen: eine Zeile pro Eintrag, ältester zuerst.
  static String export(List<LogEntry> list, {String header = ''}) {
    String two(int n) => n.toString().padLeft(2, '0');
    final b = StringBuffer(header.isEmpty ? '' : '$header\n\n');
    for (final e in list) {
      final t = e.at;
      b.writeln('${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)} '
          '${const ['    ', 'WARN', 'FEHL'][e.level.index]} [${e.area}] ${e.text.replaceAll('\n', '\n    ')}');
    }
    return b.toString();
  }

  @visibleForTesting
  static void reset() {
    _ready = false;
    _file = null;
    entries.value = const [];
  }
}
