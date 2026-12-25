import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/visible_timer.dart';

/// Bewegung an einer Stelle: dieselben Kurven und Zeiten wie im Web (app.css).
class Motion {
  /// Kommen und Gehen (Dialoge, Hinweise, Seiten)
  static const Curve out = Cubic(0.32, 0.72, 0, 1);

  /// Bewegen auf der Stelle (Balken, Aufklappen)
  static const Curve inOut = Cubic(0.77, 0, 0.175, 1);

  static const Duration press = Duration(milliseconds: 150);
  static const Duration pop = Duration(milliseconds: 200);
  static const Duration move = Duration(milliseconds: 250);

  /// Systemeinstellung „Bewegung reduzieren“
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Gibt beim Drücken nach (auf 0,97), damit der Knopf sofort antwortet.
class Pressable extends StatefulWidget {
  final Widget child;
  const Pressable({super.key, required this.child});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down && !Motion.reduced(context) ? 0.97 : 1,
          duration: Motion.press,
          curve: Motion.out,
          child: widget.child,
        ),
      );
}

/// Text, bei dem nur die Zeichen rollen, die sich ändern (Zahlen, Countdown).
/// [falling]: Wert wird kleiner (Countdown) → Ziffern fallen, sonst steigen sie.
class RollingText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final bool falling;
  const RollingText(this.text, {super.key, this.style, this.falling = false});

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    final chars = text.characters.toList();
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        for (var i = 0; i < chars.length; i++)
          ClipRect(
            child: AnimatedSwitcher(
              duration: reduced ? Duration.zero : Motion.pop,
              switchInCurve: Motion.out,
              switchOutCurve: Motion.out,
              layoutBuilder: (cur, prev) => Stack(alignment: Alignment.center, children: [...prev, if (cur != null) cur]),
              transitionBuilder: (child, anim) {
                final incoming = child.key == ValueKey('$i:${chars[i]}');
                final dir = (falling ? -1.0 : 1.0) * (incoming ? 1 : -1);
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween(begin: Offset(0, 0.5 * dir), end: Offset.zero).animate(anim),
                    child: child,
                  ),
                );
              },
              child: Text(chars[i], key: ValueKey('$i:${chars[i]}'), style: style),
            ),
          ),
      ]),
    );
  }
}

/// Endlos laufende Hintergrund-Bewegung (Schnee, Szenen, pulsierender Punkt) von 0 bis 1.
///
/// Ein AnimationController zeichnet so oft, wie der Bildschirm kann (bis 120-mal pro Sekunde), und hält
/// damit Grafik und Bildschirm dauernd auf vollem Takt. Für ruhige Bewegung reichen 20 Bilder.
class CalmLoop extends ChangeNotifier implements ValueListenable<double> {
  final Duration duration;
  CalmLoop(this.duration);

  static const _frame = Duration(milliseconds: 50);
  VisibleTimer? _t;
  double _v = 0;

  @override
  double get value => _v;

  /// [run]: laufen lassen; sonst stehen bleiben, bei [rest] an dieser Stelle.
  void follow({required bool run, double? rest}) {
    if (run) {
      _t ??= VisibleTimer(_frame, () {
        _v = (_v + _frame.inMicroseconds / duration.inMicroseconds) % 1;
        notifyListeners();
      });
    } else {
      _t?.cancel();
      _t = null;
      if (rest != null) _v = rest;
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }
}
