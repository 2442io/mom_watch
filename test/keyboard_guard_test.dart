import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/keyboard_guard.dart';

/// Samsung meldet nach dem Schließen der Tastatur manchmal weiter deren Höhe.
/// Ohne Eingabefeld im Fokus darf das keine Seite abschneiden.
Widget _app(WidgetTester t, Widget body) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(400, 800);
  t.view.viewInsets = const FakeViewPadding(bottom: 300);
  addTearDown(t.view.reset);
  return MaterialApp(
    builder: (c, child) => KeyboardGuard(child: child!),
    home: Scaffold(body: body),
  );
}

void main() {
  testWidgets('hängender Tastatur-Abstand ohne Fokus wird ignoriert', (t) async {
    await t.pumpWidget(_app(t, const SizedBox.expand(key: Key('body'))));
    expect(t.getSize(find.byKey(const Key('body'))).height, 800);
  });

  testWidgets('beim Tippen bleibt Platz für die Tastatur', (t) async {
    await t.pumpWidget(_app(t, const Column(children: [TextField(autofocus: true), Expanded(child: SizedBox.expand(key: Key('rest')))])));
    await t.pump();
    final h = t.getSize(find.byKey(const Key('rest'))).height + t.getSize(find.byType(TextField)).height;
    expect(h, 500);
  });
}
