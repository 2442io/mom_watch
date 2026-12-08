import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/e2e.dart';

/// Ende-zu-Ende: die App öffnet, was der Server-Test (PHP, gleiches Verfahren wie der Browser) verschlüsselt hat,
/// und schreibt einen Umschlag für PHP (server/tests/e2e_interop.sh prüft ihn).
void main() {
  final v = jsonDecode(File('test/fixtures/e2e_vector.json').readAsStringSync()) as Map<String, dynamic>;

  test('Schlüssel aus Seed passt zu PHP', () async {
    expect(await E2e.useSeedForTest(base64Decode(v['seed'] as String)), v['pub']);
  });

  test('App öffnet PHP-Umschlag und PHP-Datei', () async {
    await E2e.useSeedForTest(base64Decode(v['seed'] as String));
    expect(utf8.decode((await E2e.open(v['env'] as String))!), 'Grüße vom Server 🏔️');
    final f = v['file'] as Map<String, dynamic>;
    expect(utf8.decode((await E2e.openFile(base64Decode(f['blob'] as String), f['key'] as String, f['nonce'] as String))!), 'BILD');
  });

  test('App verschlüsselt für sich und andere, Fremde können nicht lesen', () async {
    await E2e.useSeedForTest(base64Decode(v['seed'] as String));
    final env = await E2e.sealJson({'text': 'hallo'}, [v['pub'] as String, v['php_pub'] as String]);
    expect((await E2e.openJson(env))!['text'], 'hallo');
    Directory('build').createSync(recursive: true);
    File('build/e2e_from_dart.json').writeAsStringSync(jsonEncode({
      'env': await E2e.seal(utf8.encode('Grüße aus der App'), [v['php_pub'] as String]),
      'php_sk': v['php_sk'],
    }));
    await E2e.useSeedForTest(List.filled(32, 9));
    expect(await E2e.open(env), isNull);
  });
}
