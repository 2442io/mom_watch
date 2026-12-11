import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/weather.dart';
import 'motion.dart';

/// Jahreszeit oder Fest für die Animationen auf der Statuskarte.
enum Season { spring, summer, autumn, winter, christmas, newYear, easter }

/// Ostersonntag (gregorianisch, Algorithmus nach Meeus/Jones/Butcher).
DateTime easterSunday(int y) {
  final a = y % 19, b = y ~/ 100, c = y % 100, d = b ~/ 4, e = b % 4;
  final f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3, h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final month = (h + l - 7 * m + 114) ~/ 31, day = ((h + l - 7 * m + 114) % 31) + 1;
  return DateTime(y, month, day);
}

/// Welche Stimmung heute? Feste gehen vor der Jahreszeit:
/// Weihnachten = Advent bis Stefanitag (1.–26.12.), Neujahr = 31.12.–2.1., Ostern = Gründonnerstag bis Ostermontag.
Season seasonFor(DateTime now) {
  final d = DateTime(now.year, now.month, now.day);
  if ((d.month == 12 && d.day == 31) || (d.month == 1 && d.day <= 2)) return Season.newYear;
  if (d.month == 12 && d.day <= 26) return Season.christmas;
  final easter = easterSunday(d.year);
  final diff = d.difference(easter).inDays;
  if (diff >= -3 && diff <= 1) return Season.easter;
  return switch (d.month) {
    3 || 4 || 5 => Season.spring,
    6 || 7 || 8 => Season.summer,
    9 || 10 || 11 => Season.autumn,
    _ => Season.winter,
  };
}

/// Zum Testen und für Bildschirmfotos: feste Jahreszeit statt Datum.
Season? seasonOverride;

Season currentSeason([DateTime? now]) => seasonOverride ?? seasonFor(now ?? DateTime.now());

/// Hintergrund der Statuskarte je nach Jahreszeit/Fest; echtes Wetter (Regen, Gewitter, Schnee) geht vor.
LinearGradient seasonGradient(Season s, [WeatherKind? w]) {
  List<Color> c;
  switch (w) {
    case WeatherKind.rain || WeatherKind.heavyRain:
      c = const [Color(0xFF3D5A80), Color(0xFF6C8EAD)];
    case WeatherKind.storm:
      c = const [Color(0xFF2B2D42), Color(0xFF5C5F7A)];
    case WeatherKind.snow || WeatherKind.ice:
      c = const [Color(0xFF4A78B5), Color(0xFF9CC3E6)];
    default:
      c = switch (s) {
        Season.spring => const [Color(0xFFE57A9E), Color(0xFFF7B267)],
        Season.summer => const [Color(0xFF1E88E5), Color(0xFF4FC3F7)],
        Season.autumn => const [Color(0xFFC0532B), Color(0xFFE9A23B)],
        Season.winter => const [Color(0xFF1F3A68), Color(0xFF4F7CAC)],
        Season.christmas => const [Color(0xFF7A1C2E), Color(0xFF173F5F)],
        Season.newYear => const [Color(0xFF1B1446), Color(0xFF5B2C83)],
        Season.easter => const [Color(0xFF7EC8A4), Color(0xFFF6D365)],
      };
  }
  return LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c);
}

/// Gezeichnete, bewegte Landschaft über die ganze Statuskarte: Hügel, Bäume, Sonne/Mond, Wolken, Vögel,
/// Schneemann, Christbaum, Skyline mit Feuerwerk, Osterhase … plus Blüten, Blätter, Schnee oder Regen.
/// Bei „Bewegung reduzieren“ steht sie still.
class SeasonLayer extends StatefulWidget {
  final DateTime? now;
  final WeatherKind? weather;
  /// false, wenn das Bild rechts schon Sonne oder Mond zeigt (Szene „zu Hause“).
  final bool sky;
  const SeasonLayer({super.key, this.now, this.weather, this.sky = true});

  @override
  State<SeasonLayer> createState() => _SeasonLayerState();
}

class _SeasonLayerState extends State<SeasonLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 16));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.stop();
      _c.value = .4;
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
    final now = widget.now ?? DateTime.now();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _SeasonPainter(_c, currentSeason(now), widget.weather, night: now.hour < 6 || now.hour >= 19, sky: widget.sky),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _SeasonPainter extends CustomPainter {
  final Animation<double> a;
  final Season season;
  final WeatherKind? weather;
  final bool night;
  final bool sky;
  _SeasonPainter(this.a, this.season, this.weather, {required this.night, this.sky = true}) : super(repaint: a);

  static final _rnd = math.Random(7);
  static final _seeds = List.generate(40, (_) => (_rnd.nextDouble(), _rnd.nextDouble(), _rnd.nextDouble()));
  static const _w = Colors.white;

  Paint _fill(double o, [Color c = _w]) => Paint()..color = c.withValues(alpha: o);
  Paint _line(double o, double w, [Color c = _w]) => Paint()
    ..color = c.withValues(alpha: o)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  double _wave(double t, [double cycles = 1, double phase = 0]) => math.sin((t * cycles + phase) * 2 * math.pi);

  bool get _wet => weather == WeatherKind.rain || weather == WeatherKind.heavyRain || weather == WeatherKind.storm;
  bool get _snowy => weather == WeatherKind.snow || weather == WeatherKind.ice;

  @override
  void paint(Canvas c, Size s) {
    final t = a.value;
    // Himmel: Sonne oder Mond (nicht bei Regen)
    if (!_wet && sky) {
      final dark = night || season == Season.newYear || season == Season.christmas || season == Season.winter && night;
      if (dark) {
        _moonStars(c, s, t);
      } else if (!_snowy) {
        _sun(c, Offset(s.width * .62, s.height * .22), season == Season.summer ? 17 : 13, t);
      }
    }
    // Wolken ziehen
    final clouds = _wet ? 4 : (season == Season.summer || season == Season.newYear ? 1 : 2);
    for (var i = 0; i < clouds; i++) {
      final (_, sp, r) = _seeds[30 + i];
      final x = ((t * (.5 + sp * .5) + r) % 1) * (s.width + 120) - 60;
      _cloud(c, Offset(x, s.height * (.12 + r * .22)), 34 + sp * 22, _wet ? .32 : .22);
    }
    switch (season) {
      case Season.spring:
        if (!_wet && !_snowy) _birds(c, s, t);
        _hills(c, s, const Color(0xFFB8F2C8), .35, .78);
        _tulips(c, s, t);
        _hills(c, s, const Color(0xFFDFFFE6), .25, .88, phase: 1.3);
      case Season.summer:
        if (!_wet && !_snowy) _birds(c, s, t);
        _hills(c, s, const Color(0xFFFFF3B0), .3, .80);
        _roundTree(c, Offset(s.width * .30, s.height - 30), 34, const Color(0xFFB9F6CA), t);
        _hills(c, s, const Color(0xFFFFFFFF), .18, .9, phase: 1.3);
        if (!_wet && !_snowy) _butterfly(c, s, t);
      case Season.autumn:
        _hills(c, s, const Color(0xFFFFD08A), .3, .80);
        _roundTree(c, Offset(s.width * .30, s.height - 28), 34, const Color(0xFFFFB74D), t);
        _roundTree(c, Offset(s.width * .46, s.height - 18), 24, const Color(0xFFFF8A65), t + .3);
        _hills(c, s, const Color(0xFFFFE0B2), .22, .9, phase: 1.3);
        _wind(c, s, t);
      case Season.winter:
        _hills(c, s, _w, .35, .78);
        _pine(c, Offset(s.width * .24, s.height - 26), 44, snow: true);
        _pine(c, Offset(s.width * .32, s.height - 16), 30, snow: true);
        _snowman(c, Offset(s.width * .46, s.height - 10), 1, t);
        _hills(c, s, _w, .5, .92, phase: 1.3);
      case Season.christmas:
        _sleigh(c, s, t);
        _hills(c, s, _w, .3, .80);
        _xmasTree(c, Offset(s.width * .3, s.height - 14), 58, t);
        _gifts(c, Offset(s.width * .38, s.height - 8));
        _hills(c, s, _w, .5, .93, phase: 1.3);
        _lights(c, s, t);
      case Season.newYear:
        _fireworks(c, s, t);
        _skyline(c, s, t);
      case Season.easter:
        _hills(c, s, const Color(0xFFB9F6CA), .4, .80);
        _tulips(c, s, t);
        _eggs(c, s, t);
        _bunny(c, s, t);
        _hills(c, s, _w, .25, .92, phase: 1.3);
    }
    // Niederschlag und fliegende Teilchen zuletzt
    if (weather == WeatherKind.storm) {
      _rain(c, s, t, 34);
      _flash(c, s, t);
    } else if (_wet) {
      _rain(c, s, t, weather == WeatherKind.heavyRain ? 40 : 24);
    } else if (_snowy) {
      _snow(c, s, t, 36);
    } else {
      switch (season) {
        case Season.spring || Season.easter:
          _petals(c, s, t);
        case Season.summer:
          _sparkles(c, s, t);
        case Season.autumn:
          _leaves(c, s, t);
        case Season.winter:
          _snow(c, s, t, 28);
        case Season.christmas:
          _snow(c, s, t, 22);
        case Season.newYear:
          break;
      }
    }
  }

  // ───────── Himmel ─────────

  void _sun(Canvas c, Offset m, double r, double t) {
    c.drawCircle(m, r * 2.1, _fill(.08, const Color(0xFFFFF59D)));
    c.drawCircle(m, r, _fill(.95, const Color(0xFFFFEE58)));
    c.save();
    c.translate(m.dx, m.dy);
    c.rotate(t * 2 * math.pi / 2);
    for (var i = 0; i < 10; i++) {
      c.rotate(math.pi / 5);
      final len = r * (.45 + .15 * (.5 + .5 * _wave(t, 4, i / 10)));
      c.drawLine(Offset(r + 4, 0), Offset(r + 4 + len, 0), _line(.55, 2.4, const Color(0xFFFFF59D)));
    }
    c.restore();
  }

  void _moonStars(Canvas c, Size s, double t) {
    final m = Offset(s.width * .6, s.height * .2);
    c.drawCircle(m, 24, _fill(.06));
    final moon = Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: m, radius: 12)),
        Path()..addOval(Rect.fromCircle(center: m + const Offset(6, -5), radius: 11)));
    c.drawPath(moon, _fill(.85, const Color(0xFFFFF8E1)));
    for (var i = 0; i < 16; i++) {
      final (x, y, ph) = _seeds[i];
      final o = .15 + .6 * (.5 + .5 * _wave(t, 3, ph));
      final at = Offset(x * s.width, y * s.height * .5);
      c.drawCircle(at, 1 + ph, _fill(o));
      if (ph > .8) {
        c.drawLine(at - const Offset(4, 0), at + const Offset(4, 0), _line(o * .7, .8));
        c.drawLine(at - const Offset(0, 4), at + const Offset(0, 4), _line(o * .7, .8));
      }
    }
    // Sternschnuppe ab und zu
    final p = (t * 2) % 1;
    if (p < .18) {
      final q = p / .18;
      final start = Offset(s.width * .15, s.height * .08);
      final at = start + Offset(q * s.width * .35, q * s.height * .2);
      c.drawLine(at, at - const Offset(22, 12), _line(.7 * (1 - q), 1.6));
    }
  }

  void _cloud(Canvas c, Offset m, double w, double o) {
    final p = _fill(o);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: m, width: w, height: w * .32), Radius.circular(w)), p);
    c.drawCircle(m + Offset(-w * .15, -w * .14), w * .2, p);
    c.drawCircle(m + Offset(w * .12, -w * .18), w * .25, p);
  }

  void _birds(Canvas c, Size s, double t) {
    for (var i = 0; i < 3; i++) {
      final p = (t * 1.2 + i * .08) % 1;
      final at = Offset(p * (s.width + 60) - 30 + i * 14, s.height * (.18 + .05 * i) + 6 * _wave(p, 2, i * .3));
      final flap = 4 * _wave(t, 18, i * .2);
      final b = Path()
        ..moveTo(at.dx - 7, at.dy - flap)
        ..quadraticBezierTo(at.dx - 3, at.dy - 2, at.dx, at.dy)
        ..quadraticBezierTo(at.dx + 3, at.dy - 2, at.dx + 7, at.dy - flap);
      c.drawPath(b, _line(.6, 1.6));
    }
  }

  // ───────── Landschaft ─────────

  /// base: Anteil von unten gemessen wie früher (.78 = höher, .93 = ganz unten), aber in Pixeln vom unteren Rand,
  /// damit die Landschaft in einem eigenen Streifen unter dem Text bleibt.
  void _hills(Canvas c, Size s, Color col, double o, double base, {double phase = 0}) {
    final y = s.height - (1 - base) * 200;
    final p = Path()..moveTo(0, s.height);
    p.lineTo(0, y + 6 * math.sin(phase));
    const n = 4;
    for (var i = 0; i < n; i++) {
      final x0 = s.width * i / n, x1 = s.width * (i + 1) / n;
      final peak = y - 14 - 10 * math.sin(i * 1.7 + phase);
      p.quadraticBezierTo((x0 + x1) / 2, peak, x1, y + 6 * math.sin(i + 1 + phase));
    }
    p.lineTo(s.width, s.height);
    p.close();
    c.drawPath(p, _fill(o, col));
  }

  void _roundTree(Canvas c, Offset base, double h, Color leaves, double t) {
    final sway = 2 * _wave(t, 2);
    c.drawLine(base, base - Offset(0, h * .55), _line(.6, 4, const Color(0xFF8D6E63)));
    final top = base - Offset(-sway, h * .85);
    c.drawCircle(top, h * .38, _fill(.75, leaves));
    c.drawCircle(top + Offset(-h * .25, h * .12), h * .28, _fill(.75, leaves));
    c.drawCircle(top + Offset(h * .25, h * .12), h * .28, _fill(.75, leaves));
  }

  void _pine(Canvas c, Offset base, double h, {bool snow = false}) {
    c.drawRect(Rect.fromCenter(center: base - Offset(0, h * .06), width: h * .1, height: h * .14), _fill(.6, const Color(0xFF8D6E63)));
    for (var i = 0; i < 3; i++) {
      final y = base.dy - h * (.12 + i * .26);
      final w = h * (.62 - i * .14);
      final tri = Path()..moveTo(base.dx - w / 2, y)..lineTo(base.dx, y - h * .36)..lineTo(base.dx + w / 2, y)..close();
      c.drawPath(tri, _fill(.8, const Color(0xFF2E7D5B)));
      if (snow) {
        final cap = Path()
          ..moveTo(base.dx - w * .22, y - h * .2)
          ..lineTo(base.dx, y - h * .36)
          ..lineTo(base.dx + w * .22, y - h * .2)
          ..quadraticBezierTo(base.dx, y - h * .16, base.dx - w * .22, y - h * .2);
        c.drawPath(cap, _fill(.95));
      }
    }
  }

  void _xmasTree(Canvas c, Offset base, double h, double t) {
    _pine(c, base, h);
    const colors = [Color(0xFFFFD54F), Color(0xFFFF5252), Color(0xFF40C4FF), Color(0xFFFFFFFF)];
    var n = 0;
    for (var i = 0; i < 3; i++) {
      final y = base.dy - h * (.16 + i * .26);
      final w = h * (.5 - i * .13);
      for (var k = 0; k < 4 - i; k++) {
        final x = base.dx - w / 2 + (k + .5) * w / (4 - i);
        final on = .4 + .6 * (.5 + .5 * _wave(t, 6, n * .23));
        c.drawCircle(Offset(x, y - 2), 4.5, _fill(.25 * on, colors[n % 4]));
        c.drawCircle(Offset(x, y - 2), 2.2, _fill(.6 + .4 * on, colors[n % 4]));
        n++;
      }
    }
    // Stern an der Spitze, funkelt
    final top = base - Offset(0, h * .9);
    final glow = .6 + .4 * (.5 + .5 * _wave(t, 3));
    c.drawCircle(top, 9, _fill(.25 * glow, const Color(0xFFFFE082)));
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 7.0 : 3.0;
      final ang = -math.pi / 2 + i * math.pi / 5;
      final p = top + Offset(math.cos(ang), math.sin(ang)) * r;
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    c.drawPath(star, _fill(glow, const Color(0xFFFFD54F)));
  }

  void _gifts(Canvas c, Offset at) {
    for (final (dx, w, h, col) in [(0.0, 16.0, 13.0, const Color(0xFFFF5252)), (17.0, 12.0, 17.0, const Color(0xFF40C4FF))]) {
      final r = Rect.fromLTWH(at.dx + dx, at.dy - h, w, h);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(2)), _fill(.9, col));
      c.drawLine(Offset(r.center.dx, r.top), Offset(r.center.dx, r.bottom), _line(.95, 2, const Color(0xFFFFD54F)));
      c.drawLine(Offset(r.left, r.center.dy), Offset(r.right, r.center.dy), _line(.95, 2, const Color(0xFFFFD54F)));
      c.drawCircle(Offset(r.center.dx - 3, r.top - 2), 2.5, _line(.95, 1.5, const Color(0xFFFFD54F)));
      c.drawCircle(Offset(r.center.dx + 3, r.top - 2), 2.5, _line(.95, 1.5, const Color(0xFFFFD54F)));
    }
  }

  void _snowman(Canvas c, Offset base, double k, double t) {
    final body = _fill(.95);
    c.drawCircle(base - Offset(0, 11 * k), 12 * k, body);
    c.drawCircle(base - Offset(0, 28 * k), 8.5 * k, body);
    final head = base - Offset(0, 28 * k);
    c.drawCircle(head + Offset(-3 * k, -2 * k), 1.3 * k, _fill(.9, const Color(0xFF263238)));
    c.drawCircle(head + Offset(3 * k, -2 * k), 1.3 * k, _fill(.9, const Color(0xFF263238)));
    c.drawPath(Path()..moveTo(head.dx, head.dy)..lineTo(head.dx + 8 * k, head.dy + 1.5 * k)..lineTo(head.dx, head.dy + 2.5 * k)..close(),
        _fill(.95, const Color(0xFFFF9800)));
    // Hut und Schal
    c.drawRect(Rect.fromCenter(center: head - Offset(0, 9 * k), width: 14 * k, height: 2.4 * k), _fill(.9, const Color(0xFF263238)));
    c.drawRect(Rect.fromCenter(center: head - Offset(0, 14 * k), width: 9 * k, height: 9 * k), _fill(.9, const Color(0xFF263238)));
    final wave = 2 * _wave(t, 3);
    c.drawLine(head + Offset(-7 * k, 7 * k), head + Offset(7 * k, 7 * k), _line(.95, 3 * k, const Color(0xFFE53935)));
    c.drawLine(head + Offset(5 * k, 7 * k), head + Offset(8 * k + wave, 15 * k), _line(.95, 3 * k, const Color(0xFFE53935)));
    // Arm winkt
    final arm = base - Offset(-10 * k, 18 * k);
    c.drawLine(arm, arm + Offset(10 * k, -8 * k + 4 * _wave(t, 4)), _line(.8, 1.6, const Color(0xFF6D4C41)));
    c.drawLine(base - Offset(10 * k, 18 * k), base - Offset(20 * k, 22 * k), _line(.8, 1.6, const Color(0xFF6D4C41)));
  }

  void _tulips(Canvas c, Size s, double t) {
    const colors = [Color(0xFFFF6F91), Color(0xFFFFC75F), Color(0xFFF9F871), Color(0xFFD65DB1)];
    for (var i = 0; i < 7; i++) {
      final x = s.width * (.06 + i * .085);
      final base = Offset(x, s.height - 6);
      final sway = 3 * _wave(t, 2, i * .15);
      final top = base - Offset(-sway, 18 + (i % 3) * 5);
      c.drawLine(base, top, _line(.7, 1.6, const Color(0xFFB9F6CA)));
      final cup = Path()
        ..moveTo(top.dx - 4, top.dy)
        ..lineTo(top.dx - 4, top.dy - 7)
        ..lineTo(top.dx - 1.5, top.dy - 4.5)
        ..lineTo(top.dx, top.dy - 8)
        ..lineTo(top.dx + 1.5, top.dy - 4.5)
        ..lineTo(top.dx + 4, top.dy - 7)
        ..lineTo(top.dx + 4, top.dy)
        ..quadraticBezierTo(top.dx, top.dy + 3, top.dx - 4, top.dy)
        ..close();
      c.drawPath(cup, _fill(.9, colors[i % 4]));
    }
  }

  void _butterfly(Canvas c, Size s, double t) {
    final at = Offset(s.width * (.2 + .25 * (.5 + .5 * _wave(t, 1))), s.height * (.55 + .08 * _wave(t, 3)));
    final flap = .4 + .6 * (.5 + .5 * _wave(t, 24));
    for (final sign in [-1.0, 1.0]) {
      c.drawOval(Rect.fromCenter(center: at + Offset(sign * 4 * flap, -2), width: 7 * flap, height: 8), _fill(.85, const Color(0xFFFFB74D)));
      c.drawOval(Rect.fromCenter(center: at + Offset(sign * 3 * flap, 4), width: 5 * flap, height: 5), _fill(.85, const Color(0xFFFF8A65)));
    }
  }

  void _wind(Canvas c, Size s, double t) {
    for (var i = 0; i < 3; i++) {
      final p = (t * 2 + i / 3) % 1;
      final x = p * (s.width + 80) - 40, y = s.height * (.4 + i * .1);
      final w = Path()..moveTo(x, y)..quadraticBezierTo(x + 20, y - 6, x + 40, y)..quadraticBezierTo(x + 50, y + 4, x + 44, y + 8);
      c.drawPath(w, _line(.35 * math.sin(p * math.pi), 1.4));
    }
  }

  void _sleigh(Canvas c, Size s, double t) {
    final p = (t * 1.0) % 1;
    final x = p * (s.width + 160) - 120, y = 30 - 14 * math.sin(p * math.pi);
    final o = .75;
    // Rentier
    for (var i = 0; i < 2; i++) {
      final rx = x + 70 + i * 22, ry = y - 4 + 2 * _wave(t, 16, i * .5);
      c.drawOval(Rect.fromCenter(center: Offset(rx, ry), width: 16, height: 7), _fill(o));
      c.drawCircle(Offset(rx + 9, ry - 5), 3, _fill(o));
      c.drawLine(Offset(rx + 9, ry - 8), Offset(rx + 7, ry - 13), _line(o, 1));
      c.drawLine(Offset(rx + 10, ry - 8), Offset(rx + 13, ry - 13), _line(o, 1));
      final leg = 3 * _wave(t, 16, i * .5);
      c.drawLine(Offset(rx - 5, ry + 3), Offset(rx - 7 + leg, ry + 9), _line(o, 1.2));
      c.drawLine(Offset(rx + 5, ry + 3), Offset(rx + 7 - leg, ry + 9), _line(o, 1.2));
      if (i == 1) c.drawCircle(Offset(rx + 11.5, ry - 4.5), 1.6, _fill(1, const Color(0xFFFF5252)));
    }
    c.drawLine(Offset(x + 34, y), Offset(x + 62, y - 3), _line(.5, 1));
    // Schlitten
    final sl = Path()
      ..moveTo(x, y - 10)
      ..lineTo(x + 32, y - 10)
      ..lineTo(x + 30, y + 2)
      ..lineTo(x + 4, y + 2)
      ..close();
    c.drawPath(sl, _fill(.85, const Color(0xFFFF5252)));
    c.drawPath(Path()..moveTo(x - 2, y + 6)..lineTo(x + 34, y + 6)..quadraticBezierTo(x + 40, y + 6, x + 38, y), _line(o, 1.4));
    c.drawCircle(Offset(x + 12, y - 14), 4.5, _fill(.9, const Color(0xFFFF5252)));
    c.drawCircle(Offset(x + 12, y - 19), 2, _fill(.95));
    // Glitzerspur
    for (var i = 1; i < 6; i++) {
      c.drawCircle(Offset(x - i * 9, y + 4 * math.sin(i + t * 20)), 1.4, _fill(.5 * (1 - i / 6), const Color(0xFFFFE082)));
    }
  }

  void _skyline(Canvas c, Size s, double t) {
    final base = s.height;
    final p = Path()..moveTo(0, base);
    final rnd = math.Random(3);
    final windows = <Rect>[];
    var x = 0.0;
    while (x < s.width) {
      final w = 18 + rnd.nextDouble() * 22, h = 18 + rnd.nextDouble() * 34;
      p.lineTo(x, base - h);
      p.lineTo(x + w, base - h);
      for (var wy = base - h + 6; wy < base - 6; wy += 9) {
        for (var wx = x + 4; wx < x + w - 5; wx += 8) {
          if (rnd.nextDouble() > .5) windows.add(Rect.fromLTWH(wx, wy, 3.5, 4.5));
        }
      }
      x += w;
    }
    p.lineTo(s.width, base);
    p.close();
    c.drawPath(p, _fill(.85, const Color(0xFF120C2E)));
    for (final (i, r) in windows.indexed) {
      final on = _wave(t, 2, i * .137) > -.6;
      if (on) c.drawRect(r, _fill(.75, const Color(0xFFFFE082)));
    }
  }

  void _bunny(Canvas c, Size s, double t) {
    final p = (t * 1.5) % 1;
    final x = s.width * (.05 + .45 * p);
    final hop = (_wave(p, 6).abs()) * 14;
    final at = Offset(x, s.height - 16 - hop);
    final w = _fill(.95);
    c.drawOval(Rect.fromCenter(center: at, width: 20, height: 14), w);
    c.drawCircle(at + const Offset(10, -7), 6.5, w);
    c.drawOval(Rect.fromCenter(center: at + const Offset(9, -18), width: 4.5, height: 14), w);
    c.drawOval(Rect.fromCenter(center: at + const Offset(13, -17), width: 4.5, height: 13), w);
    c.drawOval(Rect.fromCenter(center: at + const Offset(13, -17), width: 2, height: 9), _fill(.8, const Color(0xFFFFAFC5)));
    c.drawCircle(at + const Offset(12.5, -8), 1.2, _fill(.9, const Color(0xFF263238)));
    c.drawCircle(at + const Offset(-10, -1), 3.5, w);
  }

  // ───────── Teilchen ─────────

  void _snow(Canvas c, Size s, double t, int n) {
    for (var i = 0; i < n; i++) {
      final (x, sp, r) = _seeds[i];
      final y = ((t * (2 + sp * 2) + r) % 1) * (s.height + 20) - 10;
      final dx = 10 * _wave(t, 3 + sp * 3, r);
      c.drawCircle(Offset(x * s.width + dx, y), 1.4 + r * 2.4, _fill(.35 + .45 * r));
    }
  }

  void _rain(Canvas c, Size s, double t, int n) {
    for (var i = 0; i < n; i++) {
      final (x, sp, r) = _seeds[i % 40];
      final y = ((t * (10 + sp * 5) + r) % 1) * (s.height + 40) - 20;
      final at = Offset(x * (s.width + 30) - 10 + (i ~/ 40) * 7, y);
      c.drawLine(at, at + const Offset(-4, 13), _line(.35 + .3 * r, 1.5));
    }
  }

  void _flash(Canvas c, Size s, double t) {
    final p = (t * 4) % 1;
    if (p < .05) {
      c.drawRect(Offset.zero & s, _fill(.25 * (1 - p / .05)));
      final bolt = Path()
        ..moveTo(s.width * .55, 0)
        ..lineTo(s.width * .5, s.height * .3)
        ..lineTo(s.width * .56, s.height * .3)
        ..lineTo(s.width * .49, s.height * .62);
      c.drawPath(bolt, _line(.9, 2.4, const Color(0xFFFFF59D)));
    }
  }

  void _petals(Canvas c, Size s, double t) {
    const pink = Color(0xFFFFE4EE);
    for (var i = 0; i < 18; i++) {
      final (x, sp, r) = _seeds[i];
      final p = (t * (2 + sp) + r) % 1;
      final at = Offset((x + p * .3) % 1 * s.width, p * (s.height + 20) - 10);
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(t * 2 * math.pi * (2 + sp) + r * 6);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 8, height: 4.5), _fill(.8, pink));
      c.restore();
    }
  }

  void _sparkles(Canvas c, Size s, double t) {
    for (var i = 0; i < 10; i++) {
      final (x, sp, r) = _seeds[i];
      final o = .1 + .55 * (.5 + .5 * _wave(t, 5 + sp * 4, r));
      final at = Offset(x * s.width, r * s.height * .6);
      final len = 2.5 + 3 * o;
      c.drawLine(at - Offset(len, 0), at + Offset(len, 0), _line(o, 1.3));
      c.drawLine(at - Offset(0, len), at + Offset(0, len), _line(o, 1.3));
    }
  }

  void _leaves(Canvas c, Size s, double t) {
    const colors = [Color(0xFFFFC46B), Color(0xFFFF7043), Color(0xFFFFE08A), Color(0xFFD84315)];
    for (var i = 0; i < 16; i++) {
      final (x, sp, r) = _seeds[i];
      final p = (t * (1.6 + sp) + r) % 1;
      final at = Offset(x * s.width + 22 * _wave(p, 1.5, r), p * (s.height + 24) - 12);
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(_wave(t, 4, r) * 1.4 + r * 6);
      final leaf = Path()
        ..moveTo(0, -7)
        ..quadraticBezierTo(6, 0, 0, 7)
        ..quadraticBezierTo(-6, 0, 0, -7)
        ..close();
      c.drawPath(leaf, _fill(.9, colors[i % 4]));
      c.drawLine(const Offset(0, -6), const Offset(0, 8), _line(.5, .8, const Color(0xFF6D3A12)));
      c.restore();
    }
  }

  void _lights(Canvas c, Size s, double t) {
    const colors = [Color(0xFFFFD54F), Color(0xFFFF5252), Color(0xFF40C4FF), Color(0xFF69F0AE)];
    const sag = 12.0, span = 4;
    final w = s.width / span;
    var n = 0;
    for (var k = 0; k < span; k++) {
      final x0 = k * w, x1 = x0 + w;
      c.drawPath(Path()..moveTo(x0, 0)..quadraticBezierTo(x0 + w / 2, sag * 2, x1, 0), _line(.5, 1.2, const Color(0xFF1B5E20)));
      for (var j = 1; j < 5; j++) {
        final u = j / 5;
        final at = Offset(x0 + u * w, 2 * sag * 2 * u * (1 - u) + 4);
        final on = .3 + .7 * (.5 + .5 * _wave(t, 8, n * .37));
        final col = colors[n % colors.length];
        c.drawCircle(at, 8, _fill(.22 * on, col));
        c.drawOval(Rect.fromCenter(center: at, width: 5, height: 7.5), _fill(.55 + .45 * on, col));
        n++;
      }
    }
  }

  void _fireworks(Canvas c, Size s, double t) {
    const colors = [Color(0xFFFFD54F), Color(0xFFFF5252), Color(0xFF40C4FF), Color(0xFF69F0AE), Color(0xFFE040FB)];
    for (var i = 0; i < 5; i++) {
      final (x, _, r) = _seeds[i];
      final p = (t * 4 + i / 5) % 1;
      final center = Offset((.08 + x * .84) * s.width, (.12 + r * .3) * s.height);
      final col = colors[i % colors.length];
      if (p < .25) {
        final y = s.height - (s.height - center.dy) * (p / .25);
        c.drawLine(Offset(center.dx, y), Offset(center.dx, y + 10), _line(.8, 1.8, col));
        continue;
      }
      final q = (p - .25) / .75;
      final radius = 6 + 34 * Curves.easeOut.transform(q);
      final o = .95 * (1 - q);
      c.drawCircle(center, radius * .5, _fill(.08 * (1 - q), col));
      for (var k = 0; k < 14; k++) {
        final ang = k * math.pi / 7 + r;
        final d = Offset(math.cos(ang), math.sin(ang));
        final tip = center + d * radius + Offset(0, q * q * 10);
        c.drawLine(center + d * (radius * .55), tip, _line(o, 1.8, col));
        c.drawCircle(tip, 1.6, _fill(o, Colors.white));
      }
    }
  }

  void _eggs(Canvas c, Size s, double t) {
    const colors = [Color(0xFFFFE08A), Color(0xFF80D8FF), Color(0xFFFF8A80)];
    for (var i = 0; i < 3; i++) {
      final wob = .15 * _wave(t, 3, i * .33);
      final at = Offset(s.width * (.58 + i * .07), s.height - 6);
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(wob);
      final egg = Rect.fromCenter(center: const Offset(0, -10), width: 15, height: 20);
      c.drawOval(egg, _fill(.95, colors[i]));
      c.clipPath(Path()..addOval(egg));
      final zig = Path()..moveTo(egg.left, -10);
      for (var k = 0; k <= 6; k++) {
        zig.lineTo(egg.left + k * egg.width / 6, -10 + (k.isEven ? -2.5 : 2.5));
      }
      c.drawPath(zig, _line(.9, 1.6, const Color(0xFFE57373)));
      c.drawCircle(const Offset(-3, -15), 1.5, _fill(.9));
      c.drawCircle(const Offset(3, -5), 1.5, _fill(.9));
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_SeasonPainter o) => o.season != season || o.weather != weather || o.night != night;
}
