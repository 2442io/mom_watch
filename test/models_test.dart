import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/models.dart';

void main() {
  test('unknown activity falls back to "Unterwegs"', () {
    expect(activityByKey('xyz').label, 'Unterwegs');
    expect(activityByKey('garten').emoji, '🌷');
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
}
