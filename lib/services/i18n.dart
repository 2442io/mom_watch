import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n_en.dart';

/// Sprache der App: Deutsch oder Englisch, umschaltbar unter Einstellungen › Sprache.
/// „Wie das Handy“ nimmt Englisch, wenn das Handy nicht auf Deutsch steht.
class I18n {
  /// Gewählte Einstellung: 'system', 'de' oder 'en'.
  static String choice = 'system';

  /// Wirksame Sprache: 'de' oder 'en'. Die App baut sich bei einer Änderung neu auf.
  static final lang = ValueNotifier<String>('de');

  static bool get en => lang.value == 'en';

  /// Für Datums- und Zahlenformate (intl).
  static String get locale => en ? 'en_GB' : 'de_AT';

  static String _resolve(String c) {
    if (c == 'de' || c == 'en') return c;
    return PlatformDispatcher.instance.locale.languageCode == 'de' ? 'de' : 'en';
  }

  static Future<void> load() async {
    await initializeDateFormatting('de_AT');
    await initializeDateFormatting('en_GB');
    final p = await SharedPreferences.getInstance();
    choice = p.getString('lang') ?? 'system';
    lang.value = _resolve(choice);
  }

  static Future<void> set(String c) async {
    choice = c;
    final p = await SharedPreferences.getInstance();
    await p.setString('lang', c);
    lang.value = _resolve(c);
  }
}

/// Deutscher Text → Text in der gewählten Sprache. Platzhalter: tr('Hallo {name}', {'name': n}).
String tr(String de, [Map<String, Object?> args = const {}]) {
  var s = I18n.en ? (en[de] ?? de) : de;
  args.forEach((k, v) => s = s.replaceAll('{$k}', '${v ?? ''}'));
  return s;
}
