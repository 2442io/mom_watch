import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion.dart';

/// Kleine animierte Szene für die Statuskarte: zu Hause (Tag/Nacht), Wandern, Radfahren, Spazieren, Reise,
/// Garten, Einkaufen, Alarm und ein allgemeiner „unterwegs“-Pin. Weiß, halbtransparent, auf farbigem Grund.
/// Bei „Bewegung reduzieren“ steht das Bild still.
class StatusScene extends StatefulWidget {
  /// 'home', 'alarm' oder ein Aktivitäts-Schlüssel (wandern, rad, spazieren, reise, garten, einkaufen, …)
  final String kind;
  final double size;
  final DateTime? now;
  /// false bei Regen, Nebel, Schnee: dann zeigt das Haus keine Sonne bzw. keinen Mond.
  final bool sky;
  /// Kräftig und farbig statt weiß-durchsichtig (auf dem Banner der Jahreszeit).
  final bool solid;
  const StatusScene({super.key, required this.kind, this.size = 150, this.now, this.sky = true, this.solid = false});

  @override
  State<StatusScene> createState() => _StatusSceneState();
}

class _StatusSceneState extends State<StatusScene> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.stop();
      _c.value = .3;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hour = (widget.now ?? DateTime.now()).hour;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.size,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 500),
            child: CustomPaint(
              key: ValueKey(widget.kind),
              size: Size.square(widget.size),
              painter: _ScenePainter(_c, widget.kind, night: hour < 6 || hour >= 20, sky: widget.sky, solid: widget.solid),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mehrere Leute mit verschiedenen Aktivitäten unterwegs: die Szenen wechseln sich alle paar Sekunden ab.
class CyclingStatusScene extends StatefulWidget {
  final List<String> kinds;
  final double size;
  final bool solid;
  const CyclingStatusScene({super.key, required this.kinds, this.size = 150, this.solid = false});

  @override
  State<CyclingStatusScene> createState() => _CyclingStatusSceneState();
}

class _CyclingStatusSceneState extends State<CyclingStatusScene> {
  int _i = 0;
  late final _timer = Stream.periodic(const Duration(seconds: 6)).listen((_) {
    if (mounted && widget.kinds.length > 1) setState(() => _i++);
  });

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.kinds.isEmpty ? 'home' : widget.kinds[_i % widget.kinds.length];
    return StatusScene(kind: k, size: widget.size, solid: widget.solid);
  }
}

class _ScenePainter extends CustomPainter {
  final Animation<double> a;
  final String kind;
  final bool night;
  final bool sky;
  final bool solid;
  _ScenePainter(this.a, this.kind, {required this.night, this.sky = true, this.solid = false}) : super(repaint: a);

  static const _w = Colors.white;
  /// Farbe: normal weiß mit Deckkraft o; im kräftigen Modus die angegebene Farbe (sonst Weiß) fast deckend.
  Color _col(double o, Color? c) => solid ? (c ?? _w).withValues(alpha: math.min(1.0, o * 2.6)) : _w.withValues(alpha: o);
  Paint _fill(double o, [Color? c]) => Paint()..color = _col(o, c);
  Paint _line(double o, double w, [Color? c]) => Paint()
    ..color = _col(o, c)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas c, Size s) {
    final t = a.value;
    c.save();
    c.scale(s.width / 100, s.height / 100); // alles in 100×100 gezeichnet
    switch (kind) {
      case 'home':
        _home(c, t);
      case 'alarm':
        _alarm(c, t);
      case 'wandern':
        _hike(c, t);
      case 'rad':
        _bike(c, t);
      case 'spazieren' || 'laufen' || 'friedhof':
        _walk(c, t);
      case 'gassi':
        _walk(c, t);
        _paws(c, t);
      case 'reise':
        _plane(c, t);
      case 'garten':
        _garden(c, t);
      case 'einkaufen':
        _cart(c, t);
      default:
        _pin(c, t);
    }
    c.restore();
  }

  double _wave(double t, [double cycles = 1, double phase = 0]) => math.sin((t * cycles + phase) * 2 * math.pi);

  // Haus mit Rauch aus dem Kamin; Sonne mit drehenden Strahlen oder Mond mit funkelnden Sternen
  void _home(Canvas c, double t) {
    final body = Path()
      ..moveTo(22, 92)
      ..lineTo(22, 58)
      ..lineTo(50, 36)
      ..lineTo(78, 58)
      ..lineTo(78, 92)
      ..close();
    c.drawPath(body, _fill(.16));
    c.drawRect(const Rect.fromLTWH(62, 38, 8, 14), _fill(.16));
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(43, 70, 14, 22), const Radius.circular(3)), _fill(.22));
    final glow = night ? .45 + .15 * _wave(t, 1) : .22;
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(28, 62, 10, 10), const Radius.circular(2)), _fill(glow));
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(62, 62, 10, 10), const Radius.circular(2)), _fill(glow));
    for (var i = 0; i < 3; i++) {
      final p = (t * 2 + i / 3) % 1;
      c.drawCircle(Offset(66 + 6 * _wave(p, 1) + p * 6, 34 - p * 26), 2.5 + p * 4, _fill(.22 * (1 - p)));
    }
    if (!sky) return;
    if (night) {
      final moon = Path.combine(PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: const Offset(24, 20), radius: 10)),
          Path()..addOval(Rect.fromCircle(center: const Offset(30, 15), radius: 9)));
      c.drawPath(moon, _fill(.32));
      for (final (x, y, ph) in [(44.0, 10.0, 0.0), (86.0, 22.0, .4), (8.0, 40.0, .7), (90.0, 6.0, .2)]) {
        final o = .12 + .25 * (.5 + .5 * _wave(t, 2, ph));
        c.drawCircle(Offset(x, y), 1.6, _fill(o));
      }
    } else {
      const sun = Offset(22, 22);
      c.drawCircle(sun, 8, _fill(.3));
      c.save();
      c.translate(sun.dx, sun.dy);
      c.rotate(t * 2 * math.pi / 3);
      for (var i = 0; i < 8; i++) {
        c.rotate(math.pi / 4);
        c.drawLine(const Offset(12, 0), const Offset(16, 0), _line(.28, 2.2));
      }
      c.restore();
    }
  }

  // Ringe, die sich ausbreiten, mit Glocke in der Mitte
  void _alarm(Canvas c, double t) {
    const m = Offset(56, 56);
    for (var i = 0; i < 3; i++) {
      final p = (t * 3 + i / 3) % 1;
      c.drawCircle(m, 14 + p * 34, _line(.35 * (1 - p), 3));
    }
    c.save();
    c.translate(m.dx, m.dy);
    c.rotate(.18 * _wave(t, 6));
    final bell = Path()
      ..moveTo(-12, 8)
      ..quadraticBezierTo(-12, -14, 0, -14)
      ..quadraticBezierTo(12, -14, 12, 8)
      ..lineTo(15, 11)
      ..lineTo(-15, 11)
      ..close();
    c.drawPath(bell, _fill(.3));
    c.drawCircle(const Offset(0, 14), 3.5, _fill(.3));
    c.restore();
  }

  // Berge, Zickzack-Weg, Wanderer läuft hinauf, Fahne am Gipfel weht
  void _hike(Canvas c, double t) {
    c.drawPath(Path()..moveTo(-4, 96)..lineTo(30, 44)..lineTo(52, 70)..lineTo(70, 30)..lineTo(108, 96)..close(), _fill(.3, const Color(0xFF78909C)));
    c.drawPath(Path()..moveTo(64, 42)..lineTo(70, 30)..lineTo(77, 43)..lineTo(72, 40)..lineTo(68, 44)..close(), _fill(.4, const Color(0xFFE53935)));
    final route = [const Offset(20, 92), const Offset(52, 84), const Offset(38, 74), const Offset(62, 62), const Offset(56, 50), const Offset(70, 32)];
    final path = Path()..moveTo(route.first.dx, route.first.dy);
    for (final o in route.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    final metric = path.computeMetrics().first;
    for (double d = 0; d < metric.length; d += 6) {
      c.drawPath(metric.extractPath(d, d + 3), _line(.35, 1.6, const Color(0xFF8D6E63)));
    }
    final at = metric.getTangentForOffset(metric.length * (t % 1))!.position;
    c.drawCircle(at, 5.5, _fill(.18, const Color(0xFFFFB300)));
    c.drawCircle(at, 3, _fill(.55, const Color(0xFFFF6F00)));
    c.drawLine(const Offset(70, 30), const Offset(70, 12), _line(.4, 1.6, const Color(0xFF37474F)));
    final f = 2.5 * _wave(t, 4);
    c.drawPath(Path()..moveTo(70, 12)..quadraticBezierTo(76, 13 + f, 83, 14)..lineTo(83, 21)..quadraticBezierTo(76, 20 - f, 70, 20)..close(), _fill(.4, const Color(0xFFE53935)));
  }

  // Fahrrad mit drehenden Rädern, vorbeiziehende Straßenstriche, leichtes Wippen
  void _bike(Canvas c, double t) {
    for (var i = 0; i < 4; i++) {
      final x = 110 - ((t * 4 + i / 4) % 1) * 130;
      c.drawLine(Offset(x, 90), Offset(x + 14, 90), _line(.25, 2.4, const Color(0xFFECEFF1)));
    }
    final bob = 1.2 * _wave(t, 8);
    c.save();
    c.translate(0, bob);
    const back = Offset(30, 70), front = Offset(74, 70);
    for (final w in [back, front]) {
      c.drawCircle(w, 15, _line(.4, 2.8, const Color(0xFF37474F)));
      c.save();
      c.translate(w.dx, w.dy);
      c.rotate(t * 2 * math.pi * 6);
      for (var i = 0; i < 3; i++) {
        c.rotate(math.pi / 3);
        c.drawLine(const Offset(-14, 0), const Offset(14, 0), _line(.22, 1.2, const Color(0xFF90A4AE)));
      }
      c.restore();
    }
    final frame = Path()
      ..moveTo(back.dx, back.dy)
      ..lineTo(48, 70)
      ..lineTo(66, 50)
      ..lineTo(42, 50)
      ..close()
      ..moveTo(48, 70)
      ..lineTo(40, 44)
      ..moveTo(36, 44)
      ..lineTo(46, 44)
      ..moveTo(front.dx, front.dy)
      ..lineTo(64, 42)
      ..lineTo(70, 40);
    c.drawPath(frame, _line(.45, 3, const Color(0xFFE53935)));
    c.restore();
  }

  // Fußspuren, die nacheinander erscheinen und verblassen
  void _walk(Canvas c, double t) {
    const steps = 6;
    for (var i = 0; i < steps; i++) {
      final appear = i / steps;
      final age = (t - appear) % 1;
      final o = age < .5 ? .55 * (1 - age * 2) + .08 : .08;
      final left = i.isEven;
      final x = 16 + i * 14.0, y = 84 - i * 11.0 + (left ? 0 : -6);
      c.save();
      c.translate(x, y);
      c.rotate(-.65);
      c.drawOval(const Rect.fromLTWH(-4, -7, 8, 11), _fill(o, const Color(0xFF5D4037)));
      c.drawOval(const Rect.fromLTWH(-3, 5, 6, 5), _fill(o, const Color(0xFF5D4037)));
      c.restore();
    }
  }

  // Pfotenabdrücke neben den Fußspuren (Gassi gehen)
  void _paws(Canvas c, double t) {
    const steps = 7;
    const brown = Color(0xFF6D4C41);
    for (var i = 0; i < steps; i++) {
      final appear = i / steps;
      final age = (t - appear + .08) % 1;
      final o = age < .5 ? .5 * (1 - age * 2) + .07 : .07;
      final x = 34 + i * 10.5, y = 92 - i * 9.0 + (i.isEven ? 0 : -4);
      c.save();
      c.translate(x, y);
      c.rotate(.55);
      c.drawOval(const Rect.fromLTWH(-3, -1, 6, 5), _fill(o, brown));
      for (final (dx, dy) in [(-3.6, -3.4), (-1.2, -5.0), (1.2, -5.0), (3.6, -3.4)]) {
        c.drawCircle(Offset(dx, dy), 1.25, _fill(o, brown));
      }
      c.restore();
    }
  }

  // Flugzeug auf einem Bogen mit gestrichelter Spur und Wolken
  void _plane(Canvas c, double t) {
    for (final (y, sp, w) in [(30.0, 1.0, 22.0), (66.0, 2.0, 16.0)]) {
      final x = 110 - ((t * sp + y / 100) % 1) * 140;
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, w * .36), Radius.circular(w)), _fill(.3));
    }
    final arc = Path()..moveTo(6, 90)..quadraticBezierTo(40, 10, 96, 22);
    final m = arc.computeMetrics().first;
    final p = (t * 1.5) % 1;
    final now = m.length * p;
    for (double d = 0; d < now; d += 7) {
      c.drawPath(m.extractPath(d, math.min(d + 3.5, now)), _line(.3, 1.6, const Color(0xFFECEFF1)));
    }
    final tan = m.getTangentForOffset(now)!;
    c.save();
    c.translate(tan.position.dx, tan.position.dy);
    c.rotate(-tan.angle);
    final plane = Path()
      ..moveTo(9, 0)
      ..lineTo(-7, -2.2)
      ..lineTo(-9, -7)
      ..lineTo(-11, -7)
      ..lineTo(-10, -1.5)
      ..lineTo(-10, 1.5)
      ..lineTo(-11, 7)
      ..lineTo(-9, 7)
      ..lineTo(-7, 2.2)
      ..close()
      ..moveTo(1, -1.5)
      ..lineTo(-4, -11)
      ..lineTo(-1, -11)
      ..lineTo(5, -1.5)
      ..moveTo(1, 1.5)
      ..lineTo(-4, 11)
      ..lineTo(-1, 11)
      ..lineTo(5, 1.5);
    c.drawPath(plane, _fill(.5, const Color(0xFFFAFAFA)));
    if (solid) c.drawPath(plane, _line(.5, .8, const Color(0xFF1565C0)));
    c.restore();
  }

  // Blumen, die sich im Wind wiegen, Schmetterling
  void _garden(Canvas c, double t) {
    c.drawRect(const Rect.fromLTWH(0, 88, 100, 12), _fill(.12, const Color(0xFF66BB6A)));
    for (final (x, h, ph) in [(28.0, 40.0, 0.0), (52.0, 54.0, .3), (76.0, 34.0, .6)]) {
      final sway = 5 * _wave(t, 1, ph);
      final top = Offset(x + sway, 88 - h);
      c.drawPath(Path()..moveTo(x, 88)..quadraticBezierTo(x, 88 - h / 2, top.dx, top.dy), _line(.35, 2.2, const Color(0xFF43A047)));
      for (var i = 0; i < 5; i++) {
        final ang = i * 2 * math.pi / 5 + t * .6;
        c.drawCircle(top + Offset(math.cos(ang), math.sin(ang)) * 5.5, 4.2, _fill(.3, const [Color(0xFFFF6F91), Color(0xFFFFC75F), Color(0xFFBA68C8)][(x ~/ 24) % 3]));
      }
      c.drawCircle(top, 3.5, _fill(.55, const Color(0xFFFFEB3B)));
    }
    final bx = 50 + 34 * math.sin(t * 2 * math.pi), by = 22 + 8 * math.sin(t * 4 * math.pi);
    final flap = 2 + 3 * (.5 + .5 * _wave(t, 10));
    c.drawOval(Rect.fromCenter(center: Offset(bx - 3, by), width: 5, height: flap * 2), _fill(.45, const Color(0xFFFFA726)));
    c.drawOval(Rect.fromCenter(center: Offset(bx + 3, by), width: 5, height: flap * 2), _fill(.45, const Color(0xFFFFA726)));
  }

  // Einkaufswagen rollt hin und her, Sackerl hüpft
  void _cart(Canvas c, double t) {
    final x = 8 * _wave(t, 1);
    c.save();
    c.translate(x, 0);
    final cart = Path()
      ..moveTo(14, 40)
      ..lineTo(24, 40)
      ..lineTo(32, 72)
      ..lineTo(78, 72)
      ..moveTo(26, 48)
      ..lineTo(84, 48)
      ..lineTo(78, 66)
      ..lineTo(30, 66);
    c.drawPath(cart, _line(.45, 3, const Color(0xFF37474F)));
    for (final w in [const Offset(38, 82), const Offset(72, 82)]) {
      c.drawCircle(w, 5, _line(.45, 2.6, const Color(0xFF37474F)));
    }
    final hop = (_wave(t, 4).abs()) * 6;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(44, 30 - hop, 22, 18), const Radius.circular(3)), _fill(.3, const Color(0xFFFFB74D)));
    c.drawArc(Rect.fromLTWH(49, 24 - hop, 12, 12), math.pi, math.pi, false, _line(.35, 2, const Color(0xFF8D6E63)));
    c.restore();
  }

  // Standort-Pin hüpft, darunter Wellen
  void _pin(Canvas c, double t) {
    final hop = _wave(t, 2).abs() * 10;
    for (var i = 0; i < 2; i++) {
      final p = (t * 2 + i / 2) % 1;
      c.drawOval(Rect.fromCenter(center: const Offset(54, 84), width: 16 + p * 50, height: 5 + p * 16), _line(.3 * (1 - p), 2));
    }
    c.save();
    c.translate(54, 66 - hop);
    final pin = Path()
      ..moveTo(0, 16)
      ..cubicTo(-6, 8, -16, 0, -16, -10)
      ..arcToPoint(const Offset(16, -10), radius: const Radius.circular(16))
      ..cubicTo(16, 0, 6, 8, 0, 16)
      ..close()
      ..addOval(Rect.fromCircle(center: const Offset(0, -10), radius: 6));
    pin.fillType = PathFillType.evenOdd;
    c.drawPath(pin, _fill(.35, const Color(0xFFE53935)));
    c.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter o) => o.kind != kind || o.night != night || o.sky != sky;
}
