import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/outbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ohne Verbindung zeigt die App den zuletzt gespeicherten Stand', () async {
    // flutter test lässt keine echten Verbindungen zu: jede Anfrage scheitert wie bei einer IP-Sperre
    final at = DateTime(2026, 12, 12, 17, 30);
    SharedPreferences.setMockInitialValues({
      'server': 'https://mom.example.invalid',
      'token': 'abc',
      'role': 'kind',
      'state_cache': jsonEncode({'role': 'kind', 'me': {'id': 'm1', 'name': 'Christoph'}}),
      'state_cache_at': at.millisecondsSinceEpoch,
    });
    final api = Api.instance;
    await api.load();
    final s = await api.state();
    expect(s.role, 'kind');
    expect(Api.cachedAt.value, at);
    expect(Outbox.online.value, isFalse);
  });

  test('ohne gespeicherten Stand bleibt es bei „Keine Verbindung“', () async {
    SharedPreferences.setMockInitialValues({'server': 'https://mom.example.invalid', 'token': 'abc'});
    Api.cachedAt.value = null;
    await Api.instance.load();
    await expectLater(Api.instance.state(), throwsA(isA<ApiException>().having((e) => e.status, 'status', 0)));
  });
}
