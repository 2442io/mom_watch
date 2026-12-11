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

/// Leise Ebene über der ganzen Statuskarte: Blütenblätter, Sonnenfunkeln, Blätter, Schnee, Lichterkette,
/// Feuerwerk, Ostereier. Echtes Wetter (Regen, Schnee, Gewitter) geht vor. Bei „Bewegung reduzieren“ steht sie still.
class SeasonLayer extends StatefulWidget {
  final DateTime? now;
  final WeatherKind? weather;
  const SeasonLayer({super.key, this.now, this.weather});

  @override
  State<SeasonLayer> createState() => _SeasonLayerState();
}

class _SeasonLayerState extends State<SeasonLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 12));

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
    final season = seasonOverride ?? seasonFor(widget.now ?? DateTime.now());
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(painter: _SeasonPainter(_c, season, widget.weather), size: Size.infinite),
        ),
      ),
    );
  }
}

class _SeasonPainter extends CustomPainter {
  final Animation<double> a;
  final Season season;
  final WeatherKind? weather;
  _SeasonPainter(this.a, this.season, this.weather) : super(repaint: a);

  static final _rnd = math.Random(7);
  static final _seeds = List.generate(40, (_) => (_rnd.nextDouble(), _rnd.nextDouble(), _rnd.nextDouble()));

  Paint _fill(double o, [Color c = Colors.white]) => Paint()..color = c.withValues(alpha: o);
  Paint _line(double o, double w, [Color c = Colors.white]) => Paint()
    ..color = c.withValues(alpha: o)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  double _wave(double t, [double cycles = 1, double phase = 0]) => math.sin((t * cycles + phase) * 2 * math.pi);

  @override
  void paint(Canvas c, Size s) {
    final t = a.value;
    switch (weather) {
      case WeatherKind.rain || WeatherKind.heavyRain:
        _rain(c, s, t, weather == WeatherKind.heavyRain ? 34 : 20);
        return;
      case WeatherKind.storm:
        _rain(c, s, t, 30);
        _flash(c, s, t);
        return;
      case WeatherKind.snow || WeatherKind.ice:
        _snow(c, s, t, 30);
        return;
      default:
    }
    switch (season) {
      case Season.spring:
        _petals(c, s, t);
      case Season.summer:
        _sparkles(c, s, t);
      case Season.autumn:
        _leaves(c, s, t);
      case Season.winter:
        _snow(c, s, t, 22);
      case Season.christmas:
        _snow(c, s, t, 16);
        _lights(c, s, t);
      case Season.newYear:
        _fireworks(c, s, t);
      case Season.easter:
        _petals(c, s, t);
        _eggs(c, s, t);
    }
  }

  // Fallende Flocken, jede mit eigenem Tempo und leichtem Pendeln
  void _snow(Canvas c, Size s, double t, int n) {
    for (var i = 0; i < n; i++) {
      final (x, sp, r) = _seeds[i];
      final y = ((t * (1 + sp) + r) % 1) * (s.height + 20) - 10;
      final dx = 8 * _wave(t, 2 + sp * 2, r);
      c.drawCircle(Offset(x * s.width + dx, y), 1.4 + r * 2.2, _fill(.25 + .35 * r));
    }
  }

  void _rain(Canvas c, Size s, double t, int n) {
    for (var i = 0; i < n; i++) {
      final (x, sp, r) = _seeds[i];
      final y = ((t * (5 + sp * 3) + r) % 1) * (s.height + 40) - 20;
      final at = Offset(x * (s.width + 30) - 10, y);
      c.drawLine(at, at + const Offset(-4, 12), _line(.22 + .2 * r, 1.4));
    }
  }

  void _flash(Canvas c, Size s, double t) {
    final p = (t * 3) % 1;
    if (p < .04) c.drawRect(Offset.zero & s, _fill(.18 * (1 - p / .04)));
  }

  // Blütenblätter (zartrosa) treiben schräg nach unten
  void _petals(Canvas c, Size s, double t) {
    const pink = Color(0xFFFFE4EE);
    for (var i = 0; i < 14; i++) {
      final (x, sp, r) = _seeds[i];
      final p = (t * (1 + sp) + r) % 1;
      final at = Offset((x + p * .3) % 1 * s.width, p * (s.height + 20) - 10);
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(t * 2 * math.pi * (1 + sp) + r * 6);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 7, height: 4), _fill(.55, pink));
      c.restore();
    }
  }

  // Sommer: funkelnde Lichtpunkte und aufsteigende Pollen
  void _sparkles(Canvas c, Size s, double t) {
    for (var i = 0; i < 12; i++) {
      final (x, sp, r) = _seeds[i];
      final o = .1 + .45 * (.5 + .5 * _wave(t, 3 + sp * 3, r));
      final at = Offset(x * s.width, r * s.height * .7);
      final len = 2.5 + 3 * o;
      c.drawLine(at - Offset(len, 0), at + Offset(len, 0), _line(o, 1.3));
      c.drawLine(at - Offset(0, len), at + Offset(0, len), _line(o, 1.3));
    }
    for (var i = 12; i < 20; i++) {
      final (x, sp, r) = _seeds[i];
      final p = (t * (.6 + sp) + r) % 1;
      c.drawCircle(Offset(x * s.width + 6 * _wave(p, 2), s.height * (1 - p)), 1.6, _fill(.35 * (1 - p)));
    }
  }

  // Herbst: Blätter in Orange und Gelb, trudeln
  void _leaves(Canvas c, Size s, double t) {
    const colors = [Color(0xFFFFC46B), Color(0xFFFF9A52), Color(0xFFFFE08A)];
    for (var i = 0; i < 12; i++) {
      final (x, sp, r) = _seeds[i];
      final p = (t * (.8 + sp * .8) + r) % 1;
      final at = Offset(x * s.width + 18 * _wave(p, 1.5, r), p * (s.height + 24) - 12);
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(_wave(t, 2, r) * 1.2 + r * 6);
      final leaf = Path()
        ..moveTo(0, -6)
        ..quadraticBezierTo(5, 0, 0, 6)
        ..quadraticBezierTo(-5, 0, 0, -6)
        ..close();
      c.drawPath(leaf, _fill(.6, colors[i % 3]));
      c.drawLine(const Offset(0, -5), const Offset(0, 7), _line(.4, .8, const Color(0xFF8A4B12)));
      c.restore();
    }
  }

  // Weihnachten: Lichterkette oben am Rand, Birnen leuchten abwechselnd
  void _lights(Canvas c, Size s, double t) {
    const colors = [Color(0xFFFFD54F), Color(0xFFFF8A80), Color(0xFF80D8FF), Color(0xFFB9F6CA)];
    const sag = 14.0, span = 4;
    final w = s.width / span;
    var n = 0;
    for (var k = 0; k < span; k++) {
      final x0 = k * w, x1 = x0 + w;
      final wire = Path()..moveTo(x0, 2)..quadraticBezierTo(x0 + w / 2, 2 + sag * 2, x1, 2);
      c.drawPath(wire, _line(.35, 1.2));
      for (var j = 1; j < 5; j++) {
        final u = j / 5;
        final y = 2 + 2 * sag * 2 * u * (1 - u);
        final at = Offset(x0 + u * w, y + 4);
        final on = .35 + .65 * (.5 + .5 * _wave(t, 4, n * .37));
        final col = colors[n % colors.length];
        c.drawCircle(at, 7, _fill(.18 * on, col));
        c.drawOval(Rect.fromCenter(center: at, width: 5, height: 7), _fill(.5 + .45 * on, col));
        n++;
      }
    }
  }

  // Neujahr: Raketen-Sterne platzen nacheinander
  void _fireworks(Canvas c, Size s, double t) {
    const colors = [Color(0xFFFFD54F), Color(0xFFFF8A80), Color(0xFF80D8FF), Colors.white];
    for (var i = 0; i < 4; i++) {
      final (x, _, r) = _seeds[i];
      final p = (t * 2 + i / 4) % 1;
      final center = Offset((.15 + x * .7) * s.width, (.12 + r * .35) * s.height);
      final col = colors[i % colors.length];
      if (p < .25) {
        // Rakete steigt auf
        final y = s.height - (s.height - center.dy) * (p / .25);
        c.drawLine(Offset(center.dx, y), Offset(center.dx, y + 8), _line(.5, 1.6, col));
        continue;
      }
      final q = (p - .25) / .75;
      final radius = 6 + 26 * Curves.easeOut.transform(q);
      final o = .7 * (1 - q);
      for (var k = 0; k < 12; k++) {
        final ang = k * math.pi / 6 + r;
        final d = Offset(math.cos(ang), math.sin(ang));
        c.drawLine(center + d * (radius * .55), center + d * radius + Offset(0, q * 6), _line(o, 1.6, col));
      }
    }
  }

  // Ostern: zwei bemalte Eier, die hüpfen
  void _eggs(Canvas c, Size s, double t) {
    const colors = [Color(0xFFFFE08A), Color(0xFFB9F6CA)];
    for (var i = 0; i < 2; i++) {
      final hop = _wave(t, 3, i * .5).abs() * 6;
      final at = Offset(s.width * (.5 + i * .09), s.height - 16 - hop);
      final egg = Rect.fromCenter(center: at, width: 16, height: 21);
      c.drawOval(egg, _fill(.8, colors[i]));
      c.save();
      c.clipPath(Path()..addOval(egg));
      final zig = Path()..moveTo(egg.left, at.dy);
      for (var k = 0; k <= 6; k++) {
        zig.lineTo(egg.left + k * egg.width / 6, at.dy + (k.isEven ? -2.5 : 2.5));
      }
      c.drawPath(zig, _line(.8, 1.6, const Color(0xFFE57373)));
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_SeasonPainter o) => o.season != season || o.weather != weather;
}
