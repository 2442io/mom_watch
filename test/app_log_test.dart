import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/app_log.dart';

void main() {
  late Directory dir;
  File file() => File('${dir.path}/mom-watch-log.jsonl');
  setUp(() {
    AppLog.reset();
    dir = Directory.systemTemp.createTempSync('log');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('Einträge überleben einen Neustart, auch die von vor dem Laden', () async {
    AppLog.info('App', 'früh');
    await AppLog.init(dir: dir);
    AppLog.warn('GPS', 'zwei\nZeilen');
    await AppLog.reload(); // wartet auf das Schreiben
    AppLog.reset();
    await AppLog.init(dir: dir);
    expect(AppLog.entries.value.map((e) => e.text), ['früh', 'zwei\nZeilen']);
    expect(AppLog.entries.value.last.level, LogLevel.warn);
  });

  test('Altes und Kaputtes fällt weg, höchstens maxEntries', () async {
    final now = DateTime.now();
    LogEntry e(DateTime t, String x) => LogEntry(t, LogLevel.info, 'A', x);
    file().writeAsStringSync([
      e(now.subtract(const Duration(days: 15)), 'alt').toLine(),
      '{"t":12',
      for (var i = 0; i < AppLog.maxEntries + 5; i++) e(now, '$i').toLine(),
    ].join('\n'));
    await AppLog.init(dir: dir);
    expect(AppLog.entries.value.length, AppLog.maxEntries);
    expect(AppLog.entries.value.first.text, '5');
    AppLog.info('A', 'neu');
    expect(AppLog.entries.value.length, AppLog.maxEntries);
    expect(AppLog.entries.value.last.text, 'neu');
  });

  test('Hintergrund schreibt nur dazu, reload zeigt es', () async {
    await AppLog.init(dir: dir);
    file().writeAsStringSync('${LogEntry(DateTime.now(), LogLevel.info, 'Push', 'von nebenan').toLine()}\n', mode: FileMode.append);
    await AppLog.reload();
    expect(AppLog.entries.value.single.text, 'von nebenan');
    await AppLog.clear();
    expect(file().readAsStringSync(), isEmpty);
  });

  test('Koordinaten und Geheimnisse kommen nicht ins Log', () {
    AppLog.warn('X', 'Fehler bei 48.208174, 16.373819 mit Token abcdefghijklmnopqrstuvwxyz0123456789');
    final t = AppLog.entries.value.single.text;
    expect(t, 'Fehler bei …, … mit Token …');
    expect(AppLog.clean('x' * 5000).length, lessThan(1000));
  });

  test('Text zum Teilen', () {
    final t = AppLog.export([LogEntry(DateTime(2026, 12, 27, 14, 8, 3), LogLevel.warn, 'GPS', 'a\nb')], header: 'Mom Watch 1');
    expect(t, 'Mom Watch 1\n\n2026-12-27 14:08:03 WARN [GPS] a\n    b\n');
  });
}
