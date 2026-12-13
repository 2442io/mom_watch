import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/help_screen.dart';
import 'package:mom_watch/services/faq_search.dart';
import 'package:mom_watch/services/i18n.dart';

void main() {
  final s = FaqSearch([for (final (q, a) in helpFaq) FaqDoc(q, a)]);
  String top(String q) {
    final h = s.search(q);
    return h.isEmpty ? '' : helpFaq[h.first.index].$1;
  }

  test('Synonyme sind dieselben wie im Web', () {
    final j = (jsonDecode(File('server/src/faq_synonyms.json').readAsStringSync()) as List).map((g) => (g as List).cast<String>()).toList();
    expect(faqSynonyms, j);
  });

  test('Umlaute und Normalisierung', () {
    expect(FaqSearch.norm('Grüße Straße'), 'gruesse strasse');
    expect(FaqSearch.norm('Check-in'), 'checkin');
    expect(FaqSearch.stem('alarme'), 'alarm');
    expect(FaqSearch.stem('benachrichtigungen'), 'benachrichtigung');
  });

  const cases = {
    'akku': 'Akku-Warnung',
    'akk': 'Akku-Warnung',
    'stum': 'lautlos',
    'batterie leer': 'Akku-Warnung',
    'lautlos': 'lautlos',
    'stumm': 'lautlos',
    'handy stumm': 'lautlos',
    'alram lautlos': 'lautlos',
    'sturz': 'Sturzerkennung',
    'hingefallen': 'Sturzerkennung',
    'sturtzerkennung': 'Sturzerkennung',
    'einladen': 'jemanden ein',
    'qr code': 'jemanden ein',
    'mama koppeln': 'Mama',
    'mutter handy': 'Mama',
    'wetter': 'Wetter',
    'verschlüsselt': 'verschlüsselt',
    'verschluesselt': 'verschlüsselt',
    'verschlüselt': 'verschlüsselt',
    'iphone': 'iPhone',
    'kein netz': 'ohne Netz',
    'funkloch': 'ohne Netz',
    'update': 'update',
    'keine benachrichtigungen': 'keine Benachrichtigungen',
    'benachrichtigung': 'Benachrichtigungen',
    'smiley': 'reagiere',
    'täglich': 'tägliche Check-in',
    'checkin': 'Check-in',
    'sichere orte': 'sichere Orte',
    'gemeinsam': 'gemeinsam',
    'ältere touren': 'älter',
    'wo ist mama gerade': 'gerade',
    'niemand bestätigt': 'niemand',
    'eigene aktivität': 'eigene Aktivität',
    'battery': 'Akku',
    'silent': 'lautlos',
    'invite': 'jemanden ein',
    'fall detection': 'Sturzerkennung',
  };
  for (final e in cases.entries) {
    test('„${e.key}“ findet „${e.value}“', () {
      expect(top(e.key).toLowerCase(), contains(e.value.toLowerCase()), reason: s.search(e.key).take(3).map((h) => '${helpFaq[h.index].$1} ${h.score.toStringAsFixed(2)}').join(' | '));
    });
  }

  test('Unsinn findet nichts', () {
    expect(s.search('xyzqw'), isEmpty);
    expect(s.search('   '), isEmpty);
  });

  test('Hervorheben findet Wortstellen', () {
    const t = 'Die Akku-Warnung kommt bei 15 %.';
    final r = s.highlight(t, 'akku');
    expect(r.map((x) => t.substring(x.$1, x.$2)), ['Akku-Warnung']);
    expect(s.highlight('Ist das Handy lautlos?', 'lautlso').map((x) => x.$1), [14]);
  });

  test('Englisch: sucht englisch und deutsch', () {
    I18n.lang.value = 'en';
    final en = FaqSearch([for (final (q, a) in helpFaq) FaqDoc(tr(q), tr(a), extraQ: q, extraA: a)]);
    String t(String q) => en.docs[en.search(q).first.index].question.toLowerCase();
    expect(t('silent'), contains('silent'));
    expect(t('lautlos'), contains('silent'));
    expect(t('batery'), contains('battery'));
    expect(t('invite someone'), contains('invite'));
    I18n.lang.value = 'de';
  });
}
