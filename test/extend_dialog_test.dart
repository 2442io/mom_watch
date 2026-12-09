import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/trip_new_screen.dart';

void main() {
  testWidgets('Verlängern: alle drei Zeiten in einer Zeile, auch auf schmalem Handy', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 740);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => TextButton(onPressed: () => askReason(c, extend: true), child: const Text('los'))),
    ));
    await t.tap(find.text('los'));
    await t.pumpAndSettle();
    final ys = ['+30 Min', '+1 Std', '+2 Std'].map((s) => t.getCenter(find.text(s)).dy).toSet();
    expect(ys.length, 1);
    expect(find.text('Andere Dauer'), findsOneWidget);
    expect(find.text('Bis Uhrzeit'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
