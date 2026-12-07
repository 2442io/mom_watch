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
}
