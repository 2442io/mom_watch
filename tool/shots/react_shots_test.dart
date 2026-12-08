// Bilder für 0.22.0: Reaktionen im Chat. flutter test tool/shots/react_shots_test.dart → build/shots/react-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/chat_screen.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/models.dart';
import 'shots_test.dart' as base;

void main() {
  base.main();
  testWidgets('react', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = (m, p, b) => base.mock(m, p, b);
    await base.shot(t, 'react-1-chat', ChatScreen(chat: ChatInfo('n-n1', 'n', 'Familie', 0, null, null, null)));
  });
}
