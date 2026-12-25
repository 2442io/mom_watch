
import 'package:flutter/material.dart';

import 'palette.dart';

import '../services/models.dart';
import '../services/i18n.dart';
import '../services/visible_timer.dart';

/// Fortschrittsbalken für das Zeitfenster einer Meldung (wie im Web):
/// füllt sich vom Start bis zur Rückkehrzeit, läuft flüssig weiter,
/// wird orange in den letzten 15 Minuten und rot bei Alarm.
class TripProgress extends StatefulWidget {
  final Checkin checkin;
  final double height;
  const TripProgress({super.key, required this.checkin, this.height = 10});

  @override
  State<TripProgress> createState() => _TripProgressState();
}

class _TripProgressState extends State<TripProgress> {
  VisibleTimer? _t;

  @override
  void initState() {
    super.initState();
    _t = VisibleTimer(const Duration(seconds: 1), () {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.checkin;
    final now = DateTime.now();
    final total = c.deadline.difference(c.startedAt).inSeconds;
    final done = now.difference(c.startedAt).inSeconds;
    final value = total <= 0 ? 1.0 : (done / total).clamp(0.0, 1.0);
    final left = c.deadline.difference(now);
    final scheme = Theme.of(context).colorScheme;
    final Color color = switch (c.status) {
      'sos' || 'escalated' => Pal.of(context).danger,
      'due' => Pal.of(context).warn,
      _ => left.inMinutes < 15 ? Pal.of(context).warn : Pal.of(context).brand,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(
        height: widget.height,
        child: Stack(children: [
          Positioned.fill(child: ColoredBox(color: scheme.surfaceContainerHighest)),
          TweenAnimationBuilder<double>(
            tween: Tween(end: c.isPlanned ? 0 : value),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => FractionallySizedBox(
              widthFactor: v,
              heightFactor: 1,
              alignment: Alignment.centerLeft,
              child: DecoratedBox(
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// „09:48–10:00 · noch 4 Min.“ – Zeile unter dem Balken.
String tripWindowText(Checkin c, String Function(DateTime) hm) {
  final left = c.deadline.difference(DateTime.now()).inMinutes;
  final rest = c.isPlanned
      ? tr('startet um {t}', {'t': hm(c.startedAt)})
      : left >= 0
          ? (left < 60 ? tr('noch {m} Min.', {'m': left}) : tr('noch {h} Std. {m} Min.', {'h': left ~/ 60, 'm': left % 60}))
          : tr('seit {m} Min. überfällig', {'m': -left});
  return '${hm(c.startedAt)}–${hm(c.deadline)} · $rest'
      '${c.extensions > 0 ? tr(' · {n}× verlängert', {'n': c.extensions}) : ''}';
}
