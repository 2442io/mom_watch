// Bildschirmfotos zu 0.26.3 (nicht Teil von CI):
//   flutter test tool/shots/v0263_shots_test.dart   → build/shots/v0263-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/outbox.dart';

import 'shots_test.dart' as base;
import 'v023_shots_test.dart' as v023;

void main() {
  base.main();

  testWidgets('v0263', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = v023.mock;
    // Server nicht erreichbar: zuletzt geladener Stand mit Hinweis
    Outbox.online.value = false;
    final now = DateTime.now();
    final at = DateTime(now.year, now.month, now.day, 17, 42);
    void keep() => Api.cachedAt.value ??= at; // Mock-Antworten setzen ihn sonst zurück
    Api.cachedAt.addListener(keep);
    keep();
    await base.shot(t, 'v0263-1-ohne-verbindung', base.HomeShellForShots(), b: Brightness.dark);
    await base.shot(t, 'v0263-2-ohne-verbindung-hell', base.HomeShellForShots());
    Api.cachedAt.removeListener(keep);
    Outbox.online.value = true;
    Api.cachedAt.value = null;
  });
}
