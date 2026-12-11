import 'package:flutter/material.dart';

import '../services/weather.dart';
import 'palette.dart';
import 'ui.dart';

/// Wetter-Hinweis auf der Übersicht: nur wenn etwas kommt (Regen, Schnee, Glätte, Gewitter, Hitze).
class WeatherCard extends StatelessWidget {
  final bool big; // Mama: größere Schrift
  const WeatherCard({super.key, this.big = false});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Weather?>(
        valueListenable: weatherNow,
        builder: (context, w, _) {
          final hint = w?.hint;
          if (w == null || hint == null) return const SizedBox.shrink();
          final p = Pal.of(context);
          final serious = w.level >= 2;
          final emoji = switch (w.warn) {
            WeatherKind.ice => '🧊',
            WeatherKind.storm => '⛈️',
            WeatherKind.snow => '❄️',
            WeatherKind.heavyRain || WeatherKind.rain => '☂️',
            WeatherKind.heat => '🥤',
            WeatherKind.wind => '💨',
            WeatherKind.fog => '🌫️',
            _ => w.emoji,
          };
          return SoftCard(
            tint: serious ? p.warnSoft : p.brand.withValues(alpha: .08),
            padding: EdgeInsets.all(big ? 18 : 14),
            child: Row(children: [
              Text(emoji, style: TextStyle(fontSize: big ? 38 : 30)),
              SizedBox(width: big ? 14 : 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(hint, style: TextStyle(fontSize: big ? 21 : 16, fontWeight: FontWeight.w700, height: 1.25)),
                  const SizedBox(height: 2),
                  Text('${w.emoji} ${w.temp.round()} °C · ${w.minTemp.round()}–${w.maxTemp.round()} °C',
                      style: TextStyle(color: p.muted, fontSize: big ? 17 : 13.5)),
                ]),
              ),
            ]),
          );
        },
      );
}

/// Kleine Wetteranzeige neben dem Datum („☀️ 4 °C“).
class WeatherChip extends StatelessWidget {
  const WeatherChip({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Weather?>(
        valueListenable: weatherNow,
        builder: (context, w, _) => w == null
            ? const SizedBox.shrink()
            : Text(' · ${w.emoji} ${w.temp.round()} °C',
                style: TextStyle(color: Pal.of(context).muted, fontWeight: FontWeight.w600, fontSize: 14)),
      );
}
