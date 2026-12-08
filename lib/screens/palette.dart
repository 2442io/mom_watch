import 'package:flutter/material.dart';

/// Statusfarben wie im Web (app.css), hell und dunkel.
class Pal {
  final Color brand, ok, okSoft, warn, warnSoft, danger, dangerSoft;
  const Pal._(this.brand, this.ok, this.okSoft, this.warn, this.warnSoft, this.danger, this.dangerSoft);

  static const _light = Pal._(Color(0xFF1E6B52), Color(0xFF1E6B52), Color(0xFFE3F0EA), Color(0xFFB86500),
      Color(0xFFFFF3E0), Color(0xFFC4302B), Color(0xFFFDECEA));
  static const _dark = Pal._(Color(0xFF5CC29B), Color(0xFF5CC29B), Color(0xFF1C3329), Color(0xFFFFB454),
      Color(0xFF3A2C17), Color(0xFFFF6B5E), Color(0xFF3A1D1A));

  static Pal of(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? _dark : _light;
}
