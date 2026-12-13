// Bildschirmfotos zu 0.31.0 – Suche in der Hilfe (nicht Teil von CI):
//   flutter test tool/shots/v031_shots_test.dart   → build/shots/v031-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/help_screen.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';

import 'shots_test.dart' as base;

void main() {
  setUpAll(base.setUp);

  testWidgets('v031', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = (m, p, b) => base.mock(m, p, b);
    await base.shot(t, 'v031-1-hilfe-start', const HelpScreen());
    await base.shot(t, 'v031-2-suche-stumm', const HelpScreen(query: 'stum'));
    await base.shot(t, 'v031-3-tippfehler', const HelpScreen(query: 'akku warnug'));
    await base.shot(t, 'v031-4-synonym', const HelpScreen(query: 'Mutter Telefon'));
    await base.shot(t, 'v031-5-nichts-gefunden', const HelpScreen(query: 'Rezept Gulasch'));
    await base.shot(t, 'v031-6-dunkel', const HelpScreen(query: 'wird automatisch der notruf gewählt?'), b: Brightness.dark);
    I18n.lang.value = 'en';
    await base.shot(t, 'v031-7-search-en', const HelpScreen(query: 'silent'));
    I18n.lang.value = 'de';
    // Fokus Mode (Mama): große Schrift
    Api.instance.role = 'mama';
    Api.seniorMode.value = true;
    Api.mock = (m, p, b) async => p == '/help' ? {'admin': false, 'inbox': [], 'mine': []} : {};
    await base.shot(t, 'v031-8-mama-suche', const HelpScreen(query: 'Notruf'));
    Api.seniorMode.value = false;
    Api.instance.role = 'kind';
  });
}
