// Bildschirmfotos zu 0.40.0 (nicht Teil von CI): „Was ist neu“ nach dem Update.
//   flutter test tool/shots/v040_shots_test.dart --dart-define=BUILD=230 --dart-define=VERSION=0.40.0 → build/shots/v040-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/whats_new.dart';

import 'shots_test.dart' as base;

Widget _sheet(List<Release> list) => Builder(builder: (c) {
      WidgetsBinding.instance.addPostFrameCallback((_) => showModalBottomSheet<bool>(
          context: c, isScrollControlled: true, showDragHandle: true, builder: (_) => WhatsNewSheet(releases: list)));
      return base.HomeShellForShots();
    });

void main() {
  setUpAll(() async {
    await base.setUp();
  });

  testWidgets('v040', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 915 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = (m, p, b) => base.mock(m, p, b, busy: false, mine: false);

    // Update von 0.38.1 auf 0.40.0: drei Versionen dazwischen
    await base.shot(t, 'v040-1-nach-update', _sheet(releasesSince('0.38.1', '0.40.0')));
    await base.shot(t, 'v040-2-nach-update-dunkel', _sheet(releasesSince('0.38.1', '0.40.0')), b: Brightness.dark);
    // viele Versionen übersprungen → „und 3 weitere Neuerungen“
    await base.shot(t, 'v040-3-viele-versionen', _sheet(releasesSince('0.35.0', '0.40.0')));
    await base.shot(t, 'v040-4-einstellungen-liste', const WhatsNewScreen());
    I18n.lang.value = 'en';
    await base.shot(t, 'v040-5-whats-new-en', _sheet(releasesSince('0.38.1', '0.40.0')), b: Brightness.dark);
    I18n.lang.value = 'de';
  });
}
