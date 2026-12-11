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

/// Hintergrund der Statuskarte: Farben der Jahreszeit bzw. des Festes, vom Wetter eingefärbt
/// (Regen grauer, Hitze wärmer …), damit z. B. Weihnachten auch im Regen noch nach Weihnachten aussieht.
LinearGradient seasonGradient(Season s, [WeatherKind? w]) {
  final base = switch (s) {
    Season.spring => const [Color(0xFFE57A9E), Color(0xFFF7B267)],
    Season.summer => const [Color(0xFF1E88E5), Color(0xFF4FC3F7)],
    Season.autumn => const [Color(0xFFC0532B), Color(0xFFE9A23B)],
    Season.winter => const [Color(0xFF1F3A68), Color(0xFF4F7CAC)],
    Season.christmas => const [Color(0xFF7A1C2E), Color(0xFF173F5F)],
    Season.newYear => const [Color(0xFF1B1446), Color(0xFF5B2C83)],
    Season.easter => const [Color(0xFF7EC8A4), Color(0xFFF6D365)],
  };
  final (Color tone, double k) = switch (w) {
    WeatherKind.cloudy => (const Color(0xFF7F8C9A), .3),
    WeatherKind.fog => (const Color(0xFFA7B1BC), .62),
    WeatherKind.rain => (const Color(0xFF4A5A6A), .5),
    WeatherKind.heavyRain => (const Color(0xFF3A4756), .62),
    WeatherKind.storm => (const Color(0xFF23253A), .7),
    WeatherKind.snow => (const Color(0xFF8FB3D9), .45),
    WeatherKind.ice => (const Color(0xFF7FB3D5), .5),
    WeatherKind.heat => (const Color(0xFFF57C00), .4),
    WeatherKind.wind => (const Color(0xFF607D8B), .25),
    _ => (Colors.transparent, 0.0),
  };
  // Hitze: warme Farben (Blau mit Orange gemischt würde grau)
  if (w == WeatherKind.heat) {
    return LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
      Color.lerp(const Color(0xFFF4511E), base[0], .15)!,
      Color.lerp(const Color(0xFFFFB300), base[1], .15)!,
    ]);
  }
  return LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [for (final c in base) k == 0 ? c : Color.lerp(c, tone, k)!]);
}

/// Darf das Bild rechts Sonne bzw. Mond zeigen? Nicht bei Regen, Gewitter, Schnee oder Nebel.
bool clearSky(WeatherKind? w) => !(w == WeatherKind.rain || w == WeatherKind.heavyRain || w == WeatherKind.storm ||
    w == WeatherKind.snow || w == WeatherKind.fog);

/// Gezeichnete, bewegte Landschaft über die ganze Statuskarte: Hügel, Bäume, Sonne/Mond, Wolken, Vögel,
/// Schneemann, Christbaum, Skyline mit Feuerwerk, Osterhase … plus Blüten, Blätter, Schnee oder Regen.
/// Bei „Bewegung reduzieren“ steht sie still.
class SeasonLayer extends StatefulWidget {
  final DateTime? now;
  final WeatherKind? weather;
  /// false, wenn das Bild rechts schon Sonne oder Mond zeigt (Szene „zu Hause“).
  final bool sky;
  /// Haus rechts als fester Teil der Landschaft (Szene „zu Hause“).
  final bool house;
  const SeasonLayer({super.key, this.now, this.weather, this.sky = true, this.house = false});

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
            painter: _SeasonPainter(_c, currentSeason(now), widget.weather, night: now.hour < 6 || now.hour >= 19, sky: widget.sky, house: widget.house),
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
  final bool house;
  _SeasonPainter(this.a, this.season, this.weather, {required this.night, this.sky = true, this.house = false}) : super(repaint: a);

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

  bool get _fine => weather == null || weather == WeatherKind.clear || weather == WeatherKind.cloudy || weather == WeatherKind.heat;
  bool get _cold => season == Season.winter || season == Season.christmas || season == Season.newYear;

  /// Wie stark Bäume, Blumen und Schnee im Wind schwingen.
  double get _sway => weather == WeatherKind.wind ? 3.5 : (weather == WeatherKind.storm ? 2.5 : 1);

  /// Boden: weiß bei Schnee/Glätte oder im Winter (außer es regnet oder ist heiß), sonst je nach Jahreszeit.
  bool get _snowGround => _snowy || (_cold && !_wet && weather != WeatherKind.heat);

  @override
  void paint(Canvas c, Size s) {
    final t = a.value;
    // 1) Himmel: das Wetter bestimmt Sonne/Mond, Wolken, Nebel
    _sky(c, s, t);
    // 2) Motiv der Jahreszeit bzw. des Festes, bleibt bei jedem Wetter
    _motif(c, s, t);
    if (house && season != Season.newYear) _house(c, s, t); // Neujahr: die Skyline ist das Bild
    // 3) Wetter im Vordergrund, sonst Teilchen der Jahreszeit
    switch (weather) {
      case WeatherKind.storm:
        _rain(c, s, t, 40);
        _flash(c, s, t);
      case WeatherKind.heavyRain:
        _rain(c, s, t, 44);
        _puddles(c, s, t);
      case WeatherKind.rain:
        _rain(c, s, t, 24);
        _puddles(c, s, t);
      case WeatherKind.snow:
        _snow(c, s, t, 40);
      case WeatherKind.ice:
        _icicles(c, s, t);
        _glints(c, s, t);
      case WeatherKind.fog:
        _fog(c, s, t);
      case WeatherKind.wind:
        _wind(c, s, t, strong: true);
        _blownLeaves(c, s, t);
      case WeatherKind.heat:
        _shimmer(c, s, t);
      case WeatherKind.clear || WeatherKind.cloudy || null:
        switch (season) {
          case Season.spring || Season.easter:
            _petals(c, s, t);
          case Season.summer:
            _sparkles(c, s, t);
          case Season.autumn:
            _leaves(c, s, t);
          case Season.winter || Season.christmas:
            // Bei bekanntem klarem Wetter kein Schneefall, nur ein paar glitzernde Flocken in der Luft
            weather == null ? _snow(c, s, t, season == Season.winter ? 28 : 22) : _snow(c, s, t, 6);
          case Season.newYear:
            break;
        }
    }
    if (season == Season.christmas) _lights(c, s, t);
  }

  void _sky(Canvas c, Size s, double t) {
    final dark = night || season == Season.newYear || season == Season.christmas;
    final sunAt = Offset(s.width * .62, s.height * .22);
    if (sky) {
      switch (weather) {
        case WeatherKind.rain || WeatherKind.heavyRain || WeatherKind.storm || WeatherKind.snow:
          break;
        case WeatherKind.fog:
          if (!dark) c.drawCircle(sunAt, 14, _fill(.35, const Color(0xFFFFF8E1)));
        case WeatherKind.heat:
          dark ? _moonStars(c, s, t) : _sun(c, sunAt, 22, t, hot: true);
        default:
          dark ? _moonStars(c, s, t) : _sun(c, sunAt, season == Season.summer ? 17 : 13, t);
      }
    }
    // Wolken: Anzahl, Farbe und Tempo je nach Wetter
    final (int n, double o, Color col, double speed) = switch (weather) {
      WeatherKind.cloudy => (4, .5, _w, .6),
      WeatherKind.rain || WeatherKind.heavyRain => (6, .55, const Color(0xFFCFD8DC), .6),
      WeatherKind.storm => (6, .6, const Color(0xFF90A4AE), .9),
      WeatherKind.snow => (5, .55, _w, .4),
      WeatherKind.wind => (3, .4, _w, 2.4),
      WeatherKind.fog || WeatherKind.heat => (0, 0.0, _w, 0.0),
      _ => (season == Season.summer || season == Season.newYear ? 1 : 2, .22, _w, .6),
    };
    for (var i = 0; i < n; i++) {
      final (_, sp, r) = _seeds[30 + i];
      final x = ((t * (speed + sp * .5) + r) % 1) * (s.width + 140) - 70;
      _cloud(c, Offset(x, s.height * (.1 + ((r + i * .17) % 1) * .25)), 36 + sp * 28, o, col);
    }
    if (_fine && weather != WeatherKind.heat || weather == null) {
      if (season == Season.spring || season == Season.summer) _birds(c, s, t);
    }
  }

  void _motif(Canvas c, Size s, double t) {
    final g = _snowGround ? _w : null;
    switch (season) {
      case Season.spring:
        _hills(c, s, g ?? const Color(0xFFB8F2C8), .35, .78);
        _tulips(c, s, t);
        _hills(c, s, g ?? const Color(0xFFDFFFE6), .25, .88, phase: 1.3);
      case Season.summer:
        _hills(c, s, g ?? (weather == WeatherKind.heat ? const Color(0xFFFFE082) : const Color(0xFFFFF3B0)), .3, .80);
        _roundTree(c, Offset(s.width * .30, s.height - 30), 34, const Color(0xFFB9F6CA), t);
        _hills(c, s, g ?? _w, .18, .9, phase: 1.3);
        if (_fine) _butterfly(c, s, t);
      case Season.autumn:
        _hills(c, s, g ?? const Color(0xFFFFD08A), .3, .80);
        _roundTree(c, Offset(s.width * .30, s.height - 28), 34, const Color(0xFFFFB74D), t);
        _roundTree(c, Offset(s.width * .46, s.height - 18), 24, const Color(0xFFFF8A65), t + .3);
        _hills(c, s, g ?? const Color(0xFFFFE0B2), .22, .9, phase: 1.3);
        if (_fine) _wind(c, s, t);
      case Season.winter:
        _hills(c, s, g ?? const Color(0xFFB0BEC5), .35, .78);
        _pine(c, Offset(s.width * .24, s.height - 26), 44, snow: _snowGround);
        _pine(c, Offset(s.width * .32, s.height - 16), 30, snow: _snowGround);
        if (_snowGround) _snowman(c, Offset(s.width * .46, s.height - 10), 1, t);
        _hills(c, s, g ?? const Color(0xFFCFD8DC), .5, .92, phase: 1.3);
      case Season.christmas:
        if (!_wet) _sleigh(c, s, t);
        _hills(c, s, g ?? const Color(0xFF9CB8A6), .32, .80);
        _xmasTree(c, Offset(s.width * .3, s.height - 14), 58, t);
        _gifts(c, Offset(s.width * .38, s.height - 8));
        if (_wet) _umbrella(c, Offset(s.width * .3, s.height - 74), t);
        _hills(c, s, g ?? const Color(0xFFB7CBBE), .5, .93, phase: 1.3);
      case Season.newYear:
        if (!_wet && weather != WeatherKind.fog) _fireworks(c, s, t);
        _skyline(c, s, t);
        if (_snowGround) c.drawRect(Rect.fromLTWH(0, s.height - 5, s.width, 5), _fill(.8));
      case Season.easter:
        _hills(c, s, g ?? const Color(0xFFB9F6CA), .4, .80);
        _tulips(c, s, t);
        _eggs(c, s, t);
        _bunny(c, s, t);
        if (_wet) _umbrella(c, Offset(s.width * .05 + s.width * .45 * ((t * 1.5) % 1) + 6, s.height - 62), t, small: true);
        _hills(c, s, g ?? _w, .25, .92, phase: 1.3);
    }
  }

  // Haus: Wände, Dach, Kamin mit Rauch, Fenster mit warmem Licht (abends/dunkel), Schnee am Dach im Winter
  void _house(Canvas c, Size s, double t) {
    final w = 74.0, h = 46.0;
    final base = Offset(s.width - 18 - w / 2, s.height - 8);
    final left = base.dx - w / 2, top = base.dy - h;
    final dark = night || season == Season.newYear || season == Season.christmas || season == Season.winter;
    const wall = Color(0xFFFFF3E0), roof = Color(0xFFC62828), wood = Color(0xFF6D4C41);
    // Kamin und Rauch
    c.drawRect(Rect.fromLTWH(left + w * .66, top - 30, 10, 22), _fill(1, const Color(0xFF8D6E63)));
    for (var i = 0; i < 4; i++) {
      final p = (t * 4 + i / 4) % 1;
      final drift = weather == WeatherKind.wind ? 30.0 : 8.0;
      c.drawCircle(Offset(left + w * .66 + 5 + p * drift + 3 * _wave(p, 1), top - 32 - p * 26), 3 + p * 5, _fill(.4 * (1 - p)));
    }
    // Wände
    c.drawRect(Rect.fromLTWH(left, top, w, h), _fill(1, wall));
    // Dach
    final r = Path()..moveTo(left - 8, top + 2)..lineTo(base.dx, top - 30)..lineTo(left + w + 8, top + 2)..close();
    c.drawPath(r, _fill(1, roof));
    if (_snowGround) {
      final snow = Path()
        ..moveTo(left - 8, top + 2)
        ..lineTo(base.dx, top - 30)
        ..lineTo(left + w + 8, top + 2)
        ..lineTo(left + w + 2, top - 2)
        ..quadraticBezierTo(base.dx + 10, top - 16, base.dx, top - 22)
        ..quadraticBezierTo(base.dx - 10, top - 14, left - 2, top - 2)
        ..close();
      c.drawPath(snow, _fill(1));
    }
    // Fenster und Tür
    final glow = dark ? .75 + .25 * (.5 + .5 * _wave(t, 2)) : 0.0;
    final glass = dark ? Color.lerp(const Color(0xFFFFE082), const Color(0xFFFFB74D), .3 * glow)! : const Color(0xFF90CAF9);
    for (final x in [left + 8, left + w - 24]) {
      final win = Rect.fromLTWH(x, top + 10, 16, 14);
      if (dark) c.drawCircle(win.center, 14, _fill(.25 * glow, const Color(0xFFFFE082)));
      c.drawRect(win, _fill(1, glass));
      c.drawLine(Offset(win.center.dx, win.top), Offset(win.center.dx, win.bottom), _line(1, 1.4, wood));
      c.drawLine(Offset(win.left, win.center.dy), Offset(win.right, win.center.dy), _line(1, 1.4, wood));
      c.drawRect(win, _line(1, 1.6, wood));
    }
    final door = RRect.fromRectAndCorners(Rect.fromLTWH(base.dx - 7, base.dy - 22, 14, 22), topLeft: const Radius.circular(7), topRight: const Radius.circular(7));
    c.drawRRect(door, _fill(1, wood));
    c.drawCircle(Offset(base.dx + 3, base.dy - 10), 1.3, _fill(1, const Color(0xFFFFD54F)));
    // Advent: Kranz an der Tür
    if (season == Season.christmas) {
      c.drawCircle(Offset(base.dx, base.dy - 15), 4.5, _line(1, 2.4, const Color(0xFF2E7D32)));
      c.drawCircle(Offset(base.dx, base.dy - 11), 1.4, _fill(1, const Color(0xFFE53935)));
    }
  }

  // ───────── Wetter ─────────

  // Regenschirm über dem Motiv (Christbaum im Regen, Hase mit Schirm)
  void _umbrella(Canvas c, Offset top, double t, {bool small = false}) {
    final k = small ? .6 : 1.0;
    c.save();
    c.translate(top.dx, top.dy);
    c.rotate(.08 * _wave(t, 3));
    c.scale(k);
    final canopy = Path()
      ..moveTo(-26, 0)
      ..quadraticBezierTo(0, -26, 26, 0)
      ..quadraticBezierTo(19.5, -4, 13, 0)
      ..quadraticBezierTo(6.5, -4, 0, 0)
      ..quadraticBezierTo(-6.5, -4, -13, 0)
      ..quadraticBezierTo(-19.5, -4, -26, 0)
      ..close();
    c.drawPath(canopy, _fill(.95, const Color(0xFFFF5252)));
    c.drawLine(const Offset(0, 0), const Offset(0, 22), _line(.9, 2, const Color(0xFF424242)));
    c.drawArc(const Rect.fromLTWH(-6, 18, 6, 8), 0, math.pi, false, _line(.9, 2, const Color(0xFF424242)));
    c.restore();
  }

  void _puddles(Canvas c, Size s, double t) {
    for (var i = 0; i < 3; i++) {
      final (x, _, r) = _seeds[20 + i];
      final p = (t * 6 + r) % 1;
      final at = Offset(s.width * (.1 + x * .55), s.height - 6 - r * 8);
      c.drawOval(Rect.fromCenter(center: at, width: 8 + p * 22, height: 2 + p * 6), _line(.5 * (1 - p), 1.2));
    }
  }

  void _fog(Canvas c, Size s, double t) {
    // Weiche Nebelschwaden: senkrecht verlaufend, damit keine harten Kanten entstehen
    for (var i = 0; i < 5; i++) {
      final y = s.height * (.22 + i * .16);
      final h = 34.0 + i * 6;
      final dx = 50 * _wave(t, 1, i * .2);
      final r = Rect.fromLTWH(-80 + dx, y - h / 2, s.width + 160, h);
      final o = .22 + i * .06;
      final p = Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
          _w.withValues(alpha: 0),
          _w.withValues(alpha: o),
          _w.withValues(alpha: 0),
        ]).createShader(r);
      c.drawRect(r, p);
    }
  }

  void _icicles(Canvas c, Size s, double t) {
    final n = (s.width / 22).floor();
    for (var i = 0; i < n; i++) {
      final x = 8 + i * 22.0 + (i.isEven ? 0 : 5);
      final len = 8 + (i * 7 % 13).toDouble();
      final tip = Path()..moveTo(x - 4, 0)..lineTo(x + 4, 0)..lineTo(x, len)..close();
      c.drawPath(tip, _fill(.75, const Color(0xFFE1F5FE)));
      // Tropfen fällt ab und zu
      final p = (t * 3 + i * .23) % 1;
      if (p < .3) c.drawCircle(Offset(x, len + p * 60), 1.3, _fill(.7 * (1 - p / .3), const Color(0xFFE1F5FE)));
    }
  }

  void _glints(Canvas c, Size s, double t) {
    c.drawRect(Rect.fromLTWH(0, s.height - 7, s.width, 7), _fill(.45, const Color(0xFFE1F5FE)));
    for (var i = 0; i < 10; i++) {
      final (x, sp, r) = _seeds[i];
      final o = .9 * math.max(0, _wave(t, 4 + sp * 3, r));
      final at = Offset(x * s.width, s.height - 4 - r * 26);
      c.drawLine(at - Offset(4 * o, 0), at + Offset(4 * o, 0), _line(o, 1.2));
      c.drawLine(at - Offset(0, 4 * o), at + Offset(0, 4 * o), _line(o, 1.2));
    }
  }

  void _shimmer(Canvas c, Size s, double t) {
    for (var i = 0; i < 4; i++) {
      final y = s.height * (.55 + i * .1);
      final p = Path()..moveTo(0, y);
      for (double x = 0; x <= s.width; x += 8) {
        p.lineTo(x, y + 2.5 * math.sin(x / 14 + t * 2 * math.pi * 3 + i));
      }
      c.drawPath(p, _line(.1, 1.2, const Color(0xFFFFF3E0)));
    }
  }

  void _blownLeaves(Canvas c, Size s, double t) {
    const colors = [Color(0xFFFFC46B), Color(0xFFFF7043), Color(0xFFB9F6CA)];
    for (var i = 0; i < 10; i++) {
      final (x, sp, r) = _seeds[i];
      final p = (t * (4 + sp * 2) + r) % 1;
      final at = Offset(p * (s.width + 40) - 20, s.height * (.25 + x * .6) + 10 * _wave(p, 2, r));
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(t * 20 + r * 6);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 9, height: 4.5), _fill(.85, colors[i % 3]));
      c.restore();
    }
  }

  // ───────── Himmel ─────────

  void _sun(Canvas c, Offset m, double r, double t, {bool hot = false}) {
    c.drawCircle(m, r * 2.1, _fill(hot ? .2 : .08, const Color(0xFFFFF59D)));
    if (hot) c.drawCircle(m, r * 3, _fill(.08 * (1 + _wave(t, 2)), const Color(0xFFFFCC80)));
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

  void _cloud(Canvas c, Offset m, double w, double o, [Color col = _w]) {
    final p = _fill(o, col);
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
    final sway = 2 * _sway * _wave(t, 2 + _sway);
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
      final sway = 3 * _sway * _wave(t, 2 + _sway, i * .15);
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

  void _wind(Canvas c, Size s, double t, {bool strong = false}) {
    for (var i = 0; i < (strong ? 6 : 3); i++) {
      final p = (t * (strong ? 5 : 2) + i / (strong ? 6 : 3)) % 1;
      final x = p * (s.width + 80) - 40, y = s.height * (.3 + (i % 4) * .12);
      final w = Path()..moveTo(x, y)..quadraticBezierTo(x + 20, y - 6, x + 40, y)..quadraticBezierTo(x + 50, y + 4, x + 44, y + 8);
      c.drawPath(w, _line((strong ? .6 : .35) * math.sin(p * math.pi), strong ? 1.8 : 1.4));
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
