import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/models.dart';

void main() {
  test('unknown activity falls back to "Unterwegs"', () {
    expect(activityByKey('xyz').label, 'Unterwegs');
    expect(activityByKey('garten').emoji, '🌷');
  });

  test('roles round-trip', () {
    for (final r in Role.values) {
      expect(roleFromString(roleToString(r)), r);
    }
  });
}
