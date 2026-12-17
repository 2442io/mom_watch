import 'package:flutter_test/flutter_test.dart';
import 'dart:io';

import 'package:mom_watch/services/i18n_en.dart';
import 'package:mom_watch/services/models.dart';

void main() {
  test('unknown activity falls back to "Unterwegs"', () {
    expect(activityByKey('xyz').label, 'Unterwegs');
    expect(activityByKey('garten').emoji, '🌷');
  });

  test('jede Aktivität steht in genau einer Reihe von „Ich bin unterwegs“', () {
    final all = [for (final (_, keys) in activityGroups) ...keys];
    expect(all.toSet().length, all.length);
    expect(all.toSet(), activities.map((a) => a.key).toSet());
    for (final (label, _) in activityGroups) {
      expect(en.containsKey(label), isTrue, reason: label);
    }
  });

  test('state from server JSON', () {
    final s = AppState.fromJson({
      'me': {'id': 'a', 'name': 'Mama', 'role': 'mama'},
      'family': [
        {'name': 'Christoph', 'phone': '+43 660 1', 'role': 'kind'}
      ],
      'push': true,
      'checkin': {
        'id': '0123456789abcdef',
        'activity': 'einkaufen',
        'traveler': 'Mama',
        'status': 'due',
        'started_at': 1765101600,
        'deadline': 1765103400,
        'extensions': 1,
        'acks': [
          {'id': 'b', 'name': 'Christoph'}
        ],
      },
    });
    expect(s.isMama, isTrue);
    expect(s.family.single.name, 'Christoph');
    expect(s.checkin!.isAlarm, isTrue);
    expect(s.checkin!.deadline.difference(s.checkin!.startedAt).inMinutes, 30);
    expect(s.checkin!.acks.single.name, 'Christoph');
  });

  test('täglicher Check-in aus Server-JSON', () {
    final st = AppState.fromJson({
      'me': {'id': 'a', 'name': 'Mama', 'role': 'mama'},
      'daily': {
        'plan': {'times': ['09:00'], 'grace_min': 45},
        'open': {'id': 's1', 'due_at': 1700000000, 'status': 'open', 'missed': true},
        'next': 1700086400,
        'upcoming': [1700086400],
        'problems': ['Bitte ruft mich an'],
      },
      'daily_board': [
        {'id': 'b', 'name': 'Peter', 'kind': 'kind', 'latest': {'id': 's2', 'due_at': 1700000000, 'status': 'problem', 'answered_at': 1700000100}, 'week': [{'day': '2023-11-14', 'codes': ['ok', 'problem']}]},
      ],
    });
    expect(st.daily!.open!.missed, isTrue);
    expect(st.daily!.graceMin, 45);
    expect(st.daily!.upcoming.length, 1);
    expect(st.dailyBoard.single.needsAttention, isTrue);
    expect(st.dailyBoard.single.week.single.$2, ['ok', 'problem']);
  });

  test('Reaktionen: lesen und eigene umschalten', () {
    final m = ChatMessage.fromJson({
      'id': 'a', 'from': 'Anna', 'mine': false, 'text': 'Hallo', 'at': 1,
      'reactions': [
        {'emoji': '👍', 'count': 2, 'mine': false, 'names': ['Anna', 'Bert']},
      ],
    });
    expect(m.reactions.single.count, 2);
    var r = Reaction.toggle(m.reactions, '👍', 'Christoph');
    expect(r.single.count, 3);
    expect(r.single.mine, isTrue);
    r = Reaction.toggle(r, '❤️', 'Christoph'); // ändern: 👍 wieder 2, ❤️ neu
    expect(r.map((x) => '${x.emoji}${x.count}${x.mine}').toList(), ['👍2false', '❤️1true']);
    r = Reaction.toggle(r, '❤️', 'Christoph'); // gleicher noch einmal: weg
    expect(r.map((x) => x.emoji).toList(), ['👍']);
    expect(Reaction.map({'a': [{'emoji': '😂', 'count': 1, 'mine': true}]})['a']!.single.mine, isTrue);
    expect(Reaction.map([]), isEmpty); // PHP liefert leere Liste statt {}
  });

  test('Aktivitäten: App und Server haben dieselben Schlüssel, Symbole und „Bin zurück“-Liste', () {
    final php = File('server/src/Logic.php').readAsStringSync();
    final block = php.substring(php.indexOf('ACTIVITIES = ['), php.indexOf('];', php.indexOf('ACTIVITIES = [')));
    final server = {
      for (final m in RegExp(r"'(\w+)'\s*=>\s*\['([^']+)',\s*'([^']+)'\]").allMatches(block)) m[1]!: (m[2]!, m[3]!)
    };
    expect(server.keys.toList(), activities.map((a) => a.key).toList());
    for (final a in activities) {
      expect(server[a.key], (a.de, a.emoji), reason: a.key);
      expect(en.containsKey(a.de), isTrue, reason: 'Englisch fehlt: ${a.de}');
    }
    final rt = php.substring(php.indexOf('ROUND_TRIP = ['), php.indexOf('];', php.indexOf('ROUND_TRIP = [')));
    expect(RegExp(r"'(\w+)'").allMatches(rt).map((m) => m[1]).toSet(), Checkin.roundTripKeys);
    expect(seniorActivities.length, lessThan(activities.length));
    expect(seniorActivities.map((a) => a.key), containsAll(['gassi', 'friseur', 'arzt', 'sonstiges']));
  });
}
