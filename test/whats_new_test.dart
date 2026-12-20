import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/whats_new.dart';

void main() {
  test('Für die Version aus VERSION gibt es einen „Was ist neu“-Eintrag', () {
    final v = File('VERSION').readAsStringSync().trim();
    expect(whatsNew.first.version, v, reason: 'Neuen Eintrag oben in lib/services/whats_new.dart ergänzen');
  });

  test('Einträge absteigend sortiert, Datum TT.MM.JJJJ', () {
    for (var i = 1; i < whatsNew.length; i++) {
      expect(compareVersions(whatsNew[i - 1].version, whatsNew[i].version), 1, reason: whatsNew[i].version);
    }
    for (final r in whatsNew) {
      expect(RegExp(r'^\d\d\.\d\d\.\d{4}$').hasMatch(r.date), isTrue, reason: r.version);
    }
  });

  test('Versionen vergleichen', () {
    expect(compareVersions('0.38.2', '0.40.0'), -1);
    expect(compareVersions('0.40.0', '0.40'), 0);
    expect(compareVersions('1.0.0', '0.99.9'), 1);
  });

  const all = [
    Release('0.3.0', '01.01.2026', [NewItem('a', 'A', 'a', senior: true)]),
    Release('0.2.1', '01.01.2026', []),
    Release('0.2.0', '01.01.2026', [NewItem('b', 'B', 'b')]),
    Release('0.1.0', '01.01.2026', [NewItem('c', 'C', 'c')]),
  ];

  test('Seit der letzten gesehenen Version, neueste zuerst, leere weg', () {
    expect(releasesSince('0.1.0', '0.3.0', all: all).map((r) => r.version), ['0.3.0', '0.2.0']);
    expect(releasesSince('0.2.0', '0.3.0', all: all).map((r) => r.version), ['0.3.0']);
    expect(releasesSince('0.3.0', '0.3.0', all: all), isEmpty);
    // Version davor unbekannt: nur die aktuelle
    expect(releasesSince('', '0.3.0', all: all).map((r) => r.version), ['0.3.0']);
    // nichts aus der Zukunft
    expect(releasesSince('0.1.0', '0.2.0', all: all).map((r) => r.version), ['0.2.0']);
  });

  test('Fokus Mode sieht nur ihre Punkte', () {
    expect(releasesSince('0.1.0', '0.3.0', senior: true, all: all).map((r) => r.version), ['0.3.0']);
    expect(releasesSince('0.1.0', '0.2.0', senior: true, all: all), isEmpty);
  });
}
