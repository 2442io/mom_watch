import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion.dart';
import 'palette.dart';

/// Karte mit weichem Schatten statt Rahmen. Optional getönt ([tint]) oder mit Verlauf.
class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final Gradient? gradient;
  final VoidCallback? onTap;
  final double radius;
  const SoftCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.tint, this.gradient, this.onTap, this.radius = 26});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final box = AnimatedContainer(
      duration: Motion.move,
      curve: Motion.out,
      margin: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: gradient == null ? (tint ?? p.card) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: gradient == null && tint == null ? p.shadow(context) : null,
        border: dark && gradient == null && tint == null ? Border.all(color: p.line) : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    return onTap == null ? box : Pressable(child: box);
  }
}

/// Großer Knopf mit Verlauf (Hauptaktion einer Seite).
class BrandButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Gradient? gradient;
  final bool busy;
  final double height;
  const BrandButton({super.key, required this.label, this.icon, this.onPressed, this.gradient, this.busy = false, this.height = 60});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final g = gradient ?? p.brandGradient;
    final enabled = onPressed != null && !busy;
    return Pressable(
      child: AnimatedOpacity(
        duration: Motion.pop,
        opacity: enabled || busy ? 1 : .5,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            gradient: g,
            borderRadius: BorderRadius.circular(height / 2),
            boxShadow: [BoxShadow(color: g.colors.first.withValues(alpha: .18), blurRadius: 14, offset: const Offset(0, 2))],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(height / 2),
              onTap: enabled ? onPressed : null,
              child: Center(
                child: AnimatedSwitcher(
                  duration: Motion.pop,
                  child: busy
                      ? const SizedBox(key: ValueKey('b'), width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white))
                      : Row(key: const ValueKey('l'), mainAxisSize: MainAxisSize.min, children: [
                          if (icon != null) ...[Icon(icon, color: Colors.white, size: 24), const SizedBox(width: 10)],
                          Text(label, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -.2)),
                        ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Erscheint mit kurzem Hochgleiten und Einblenden; [index] staffelt Listen.
class FadeSlideIn extends StatelessWidget {
  final Widget child;
  final int index;
  const FadeSlideIn({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    final ms = 420 + math.min(index, 8) * 60;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: ms),
      curve: Interval(math.min(index, 8) * 60 / ms, 1, curve: Motion.out),
      builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 18), child: c)),
      child: child,
    );
  }
}

/// Pulsierender Punkt (lebendig: „läuft gerade“).
class PulseDot extends StatefulWidget {
  final Color color;
  final double size;
  const PulseDot({super.key, required this.color, this.size = 10});

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> {
  final _c = CalmLoop(const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c.follow(run: !Motion.reduced(context) && TickerMode.of(context));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return RepaintBoundary(
      child: SizedBox(
        width: s * 2.6,
        height: s * 2.6,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Stack(alignment: Alignment.center, children: [
            if (!Motion.reduced(context))
              Container(
                width: s + s * 1.6 * _c.value,
                height: s + s * 1.6 * _c.value,
                decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.withValues(alpha: .35 * (1 - _c.value))),
              ),
            Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color)),
          ]),
        ),
      ),
    );
  }
}

/// Rundes Bild mit Anfangsbuchstaben, Farbe je Name.
class Avatar extends StatelessWidget {
  final String name;
  final double size;
  final IconData? icon;
  const Avatar(this.name, {super.key, this.size = 44, this.icon});

  static const _pairs = [
    [Color(0xFF0E7A5A), Color(0xFF2BB38A)],
    [Color(0xFF3563E9), Color(0xFF6E9BFF)],
    [Color(0xFFD9730D), Color(0xFFFFB35C)],
    [Color(0xFF8E44AD), Color(0xFFC17BE0)],
    [Color(0xFFD93A63), Color(0xFFFF7FA0)],
    [Color(0xFF117A8B), Color(0xFF4FC3D9)],
  ];

  @override
  Widget build(BuildContext context) {
    final c = _pairs[name.codeUnits.fold<int>(0, (a, b) => a + b) % _pairs.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c),
      ),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, color: Colors.white, size: size * .5)
          : Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * .42)),
    );
  }
}

/// Überschrift eines Abschnitts.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 22, 6, 6),
        child: Row(children: [
          Expanded(
            child: Text(text.toUpperCase(),
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: Pal.of(context).muted)),
          ),
          ?trailing,
        ]),
      );
}

/// Kleine Plakette (Status, Netzwerk …).
class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  final bool solid;
  const Pill(this.text, {super.key, required this.color, this.icon, this.solid = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: solid ? color : color.withValues(alpha: .13),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: solid ? Colors.white : color), const SizedBox(width: 5)],
          Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: solid ? Colors.white : color)),
        ]),
      );
}

/// Ring, der sich vom Start bis zur Rückkehrzeit füllt, in der Mitte die Restzeit.
class CountdownRing extends StatelessWidget {
  final double value; // 0..1
  final Color color;
  final double size;
  final Widget center;
  final double stroke;
  const CountdownRing({super.key, required this.value, required this.color, required this.center, this.size = 92, this.stroke = 9});

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.onSurface.withValues(alpha: .08);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0, 1)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => CustomPaint(
          painter: _RingPainter(v, color, track, stroke),
          child: Center(child: center),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double v;
  final Color color, track;
  final double stroke;
  _RingPainter(this.v, this.color, this.track, this.stroke);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = track);
    if (v > 0) {
      canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, p..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color;
}

/// Leerer Zustand: großes Symbol, Satz, optional Aktion.
class EmptyState extends StatelessWidget {
  final String emoji;
  final String title;
  final String? text;
  final Widget? action;
  const EmptyState({super.key, required this.emoji, required this.title, this.text, this.action});

  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
        child: Column(children: [
          Text(emoji, style: const TextStyle(fontSize: 44)),
          const SizedBox(height: 10),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          if (text != null) ...[
            const SizedBox(height: 6),
            Text(text!, textAlign: TextAlign.center, style: TextStyle(color: Pal.of(context).muted, height: 1.4)),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}
