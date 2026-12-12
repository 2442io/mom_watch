import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Einfache App (Mama/Oma): alles groß, nicht nur die Knöpfe.
///
/// Liegt um den ganzen Navigator (MaterialApp.builder), damit auch Seiten, die darüber geöffnet werden
/// (Einstellungen, Hilfe, Notruf, Check-in, Fenster), groß sind.
///  - Schrift: kleine Schrift deutlich größer (×1,4), große Überschriften bleiben, wie sie sind (max. 30).
///    Hat jemand am Handy selbst noch größere Schrift eingestellt, gilt die.
///  - Icons wachsen mit der Schrift mit (auch solche mit fester Größe).
class SeniorScope extends StatelessWidget {
  final bool on;
  final Widget child;
  const SeniorScope({super.key, required this.on, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: SeniorTextScaler(mq.textScaler)),
      child: Theme(data: seniorTheme(Theme.of(context)), child: child),
    );
  }
}

/// Vergrößert kleine Schrift stark, große kaum: 14 → 19,6 · 16 → 22,4 · 20 → 28 · ab 30 unverändert.
class SeniorTextScaler extends TextScaler {
  final TextScaler base;
  const SeniorTextScaler([this.base = TextScaler.noScaling]);

  static const double factor = 1.4;
  static const double cap = 30;

  static double grow(double x) => math.min(x * factor, math.max(x, cap));

  @override
  double scale(double fontSize) => math.max(base.scale(fontSize), grow(fontSize));

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => math.max(base.textScaleFactor, factor);

  @override
  bool operator ==(Object other) => other is SeniorTextScaler && other.base == base;

  @override
  int get hashCode => Object.hash(SeniorTextScaler, base);
}

/// Größere Bedienelemente; Schrift und Icons wachsen über [SeniorTextScaler] mit.
ThemeData seniorTheme(ThemeData t) {
  final s = t.colorScheme;
  return t.copyWith(
    iconTheme: t.iconTheme.copyWith(size: 26, applyTextScaling: true),
    appBarTheme: t.appBarTheme.copyWith(
      toolbarHeight: 72,
      iconTheme: IconThemeData(size: 30, color: s.onSurface, applyTextScaling: true),
      actionsIconTheme: IconThemeData(size: 30, color: s.onSurface, applyTextScaling: true),
    ),
    listTileTheme: t.listTileTheme.copyWith(
      minVerticalPadding: 14,
      minLeadingWidth: 44,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: (t.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(64, 64)),
            iconSize: const WidgetStatePropertyAll(28))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: (t.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(64, 60)),
            iconSize: const WidgetStatePropertyAll(26))),
    textButtonTheme: TextButtonThemeData(
        style: (t.textButtonTheme.style ?? const ButtonStyle()).copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(56, 52)),
            iconSize: const WidgetStatePropertyAll(26))),
    iconButtonTheme: IconButtonThemeData(
        style: (t.iconButtonTheme.style ?? const ButtonStyle()).copyWith(iconSize: const WidgetStatePropertyAll(30))),
    switchTheme: t.switchTheme.copyWith(materialTapTargetSize: MaterialTapTargetSize.padded),
    checkboxTheme: t.checkboxTheme.copyWith(visualDensity: const VisualDensity(horizontal: 2, vertical: 2)),
    radioTheme: t.radioTheme.copyWith(visualDensity: const VisualDensity(horizontal: 2, vertical: 2)),
  );
}
