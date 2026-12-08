import 'package:flutter/material.dart';

/// Farben der App (hell und dunkel). Grün = alles gut, Orange = unterwegs/bald, Rot = Alarm.
class Pal {
  final Color brand, brand2, ok, okSoft, warn, warnSoft, danger, dangerSoft, ink, muted, card, line, glow;
  const Pal._(this.brand, this.brand2, this.ok, this.okSoft, this.warn, this.warnSoft, this.danger, this.dangerSoft,
      this.ink, this.muted, this.card, this.line, this.glow);

  static const _light = Pal._(
    Color(0xFF0E7A5A), Color(0xFF2BB38A), // Marke: Smaragd → Mint
    Color(0xFF0E7A5A), Color(0xFFE2F4EC),
    Color(0xFFD9730D), Color(0xFFFFF1E2),
    Color(0xFFD93A32), Color(0xFFFDE9E7),
    Color(0xFF101814), Color(0xFF66736C), Colors.white, Color(0xFFE6EAE6),
    Color(0x1A0E7A5A),
  );
  static const _dark = Pal._(
    Color(0xFF3CCB9A), Color(0xFF1E9C76),
    Color(0xFF3CCB9A), Color(0xFF16302A),
    Color(0xFFFFA94D), Color(0xFF3A2A16),
    Color(0xFFFF6B60), Color(0xFF3D1C1A),
    Color(0xFFEFF5F1), Color(0xFF94A39A), Color(0xFF18211D), Color(0xFF26312C),
    Color(0x333CCB9A),
  );

  static Pal of(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  /// Verlauf der Marke (Knöpfe, Kopf).
  LinearGradient get brandGradient =>
      LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [brand, brand2]);
  LinearGradient get warnGradient => LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [warn, Color.lerp(warn, const Color(0xFFFFC25C), .6)!]);
  LinearGradient get dangerGradient => LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [danger, Color.lerp(danger, const Color(0xFFFF8A5C), .55)!]);

  /// Weicher Schatten statt Rahmen.
  List<BoxShadow> shadow(BuildContext context, {double lift = 1}) => Theme.of(context).brightness == Brightness.dark
      ? const []
      : [
          BoxShadow(color: const Color(0x0A0B2A1F), blurRadius: 18 * lift, offset: Offset(0, 2 * lift)),
          const BoxShadow(color: Color(0x0A0B2A1F), blurRadius: 3, offset: Offset(0, 1)),
        ];
}
