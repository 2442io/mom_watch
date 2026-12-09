import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/outbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Postausgang: ohne Netz speichern, später der Reihe nach senden', () async {
    SharedPreferences.setMockInitialValues({});
    Api.mock = (m, p, b) async => {}; // retry() fragt den Server, ohne echtes Netz
    await Outbox.load();
    final sent = <String>[];
    var net = false;
    Outbox.runners['test'] = (it) async {
      if (!net) throw ApiException('kein Netz', 0);
      sent.add('${it.args['n']}');
    };
    Outbox.runners['bad'] = (it) async => throw ApiException('Nicht gefunden', 404);

    await Outbox.add('test', {'n': 1}, 'eins');
    await Outbox.add('bad', {'n': 2}, 'zwei');
    await Outbox.add('test', {'n': 3}, 'drei');
    expect(Outbox.items.value.length, 3);
    expect(Outbox.online.value, isFalse);

    await Outbox.flush(); // noch kein Netz: nichts geht weg, nichts geht verloren
    expect(sent, isEmpty);
    expect(Outbox.items.value.length, 3);

    // bleibt nach einem Neustart erhalten
    await Outbox.load();
    expect(Outbox.items.value.map((i) => i.label), ['eins', 'zwei', 'drei']);

    net = true;
    await Outbox.flush();
    expect(sent, ['1', '3']); // abgelehnter Eintrag wird verworfen, Reihenfolge bleibt
    expect(Outbox.items.value, isEmpty);
    expect(Outbox.sentLater.value!.$2.map((i) => i.label), ['eins', 'drei']);
    Api.mock = null;
  });

  test('Beenden derselben Tour nur einmal im Postausgang', () async {
    SharedPreferences.setMockInitialValues({});
    await Outbox.load();
    await Outbox.add('finish', {'id': 'abc'}, 'Bin zurück');
    await Outbox.add('finish', {'id': 'abc'}, 'Bin zurück');
    expect(Outbox.items.value.length, 1);
    expect(Outbox.pendingFor('abc')?.label, 'Bin zurück');
    expect(Outbox.pendingFor('xyz'), isNull);
  });
}
