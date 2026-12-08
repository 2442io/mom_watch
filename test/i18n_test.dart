import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/i18n_en.dart';

void main() {
  test('Jeder Text der App hat eine englische Fassung', () {
    final pat = RegExp(r"\btr\(\s*'((?:[^'\\]|\\.)*)'");
    final missing = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.contains('i18n')) continue;
      for (final m in pat.allMatches(f.readAsStringSync())) {
        final key = m.group(1)!.replaceAll(r"\'", "'").replaceAll(r'\n', '\n');
        if (!en.containsKey(key)) missing.add('${f.path}: $key');
      }
    }
    expect(missing, isEmpty);
  });

  test('Platzhalter werden ersetzt', () {
    I18n.lang.value = 'en';
    expect(tr('Hallo {name}', {'name': 'Anna'}), 'Hi Anna');
    expect(tr('Gibt es nicht'), 'Gibt es nicht');
    I18n.lang.value = 'de';
    expect(tr('Hallo {name}', {'name': 'Anna'}), 'Hallo Anna');
  });

  test('Englische Texte behalten die Platzhalter', () {
    final ph = RegExp(r'\{\w+\}');
    en.forEach((de, e) {
      final a = ph.allMatches(de).map((m) => m.group(0)).toSet();
      final b = ph.allMatches(e).map((m) => m.group(0)).toSet();
      expect(b, a, reason: de);
    });
  });
}
