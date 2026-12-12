import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/i18n.dart';
import '../services/outbox.dart';
import 'motion.dart';
import 'ui.dart';

/// Hinweis oben auf der Seite, wenn kein Netz da ist oder Meldungen auf dem Handy warten.
/// Grün, sobald sie nachträglich gesendet wurden („Nachträglich gesendet: …“).
class OfflineBanner extends StatelessWidget {
  /// Für Mama: größere Schrift.
  final bool big;
  const OfflineBanner({super.key, this.big = false});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Outbox.items, Outbox.online, Outbox.sentLater, Api.cachedAt]),
        builder: (context, _) {
          final items = Outbox.items.value;
          final online = Outbox.online.value;
          final sent = Outbox.sentLater.value;
          final showSent = sent != null && DateTime.now().difference(sent.$1).inMinutes < 10;
          Widget child;
          final cached = Api.cachedAt.value;
          if (items.isEmpty && !online && cached != null) {
            // Server nicht erreichbar: die Seite zeigt den zuletzt geladenen Stand
            child = _Box(
              key: const ValueKey('cached'),
              big: big,
              color: const Color(0xFFB26A00),
              icon: Icons.cloud_off_rounded,
              title: tr('Keine Verbindung · Stand von {t}', {'t': _when(cached)}),
              text: tr('Das sind die zuletzt geladenen Daten. Meldungen werden gesendet, sobald der Server wieder erreichbar ist.'),
              pulse: true,
            );
          } else if (items.isNotEmpty || !online) {
            child = _Box(
              key: const ValueKey('offline'),
              big: big,
              color: const Color(0xFFB26A00),
              icon: items.isEmpty ? Icons.wifi_off_rounded : Icons.cloud_upload_rounded,
              title: items.isEmpty
                  ? tr('Kein Netz')
                  : items.length == 1
                      ? tr('Kein Netz · 1 Meldung wartet')
                      : tr('Kein Netz · {n} Meldungen warten', {'n': items.length}),
              text: items.isEmpty
                  ? tr('Was du jetzt meldest, bleibt auf dem Handy und wird automatisch gesendet, sobald wieder Netz da ist.')
                  : tr('Gespeichert auf dem Handy, wird automatisch gesendet, sobald wieder Netz da ist. Dein Netzwerk sieht es erst dann.'),
              lines: [for (final i in items) '${DateFormat('HH:mm').format(i.at)} · ${i.label}'],
              action: items.isEmpty ? null : (tr('Jetzt versuchen'), Outbox.flush),
              pulse: true,
            );
          } else if (showSent) {
            child = _Box(
              key: const ValueKey('sent'),
              big: big,
              color: const Color(0xFF0E7A5A),
              icon: Icons.cloud_done_rounded,
              title: tr('Wieder Netz · nachträglich gesendet'),
              text: tr('Dein Netzwerk hat jetzt alles bekommen.'),
              lines: [for (final i in sent.$2) '${DateFormat('HH:mm').format(i.at)} · ${i.label}'],
              action: (tr('OK'), () => Outbox.sentLater.value = null),
            );
          } else {
            child = const SizedBox.shrink(key: ValueKey('none'));
          }
          return AnimatedSwitcher(duration: Motion.move, child: child);
        },
      );
}

/// „14:05“ heute, sonst „11.12. 14:05“.
String _when(DateTime t) {
  final now = DateTime.now();
  final today = t.year == now.year && t.month == now.month && t.day == now.day;
  return DateFormat(today ? 'HH:mm' : 'd.M. HH:mm').format(t);
}

class _Box extends StatelessWidget {
  final bool big;
  final Color color;
  final IconData icon;
  final String title;
  final String text;
  final List<String> lines;
  final (String, VoidCallback)? action;
  final bool pulse;
  const _Box({super.key, required this.big, required this.color, required this.icon, required this.title, required this.text,
      this.lines = const [], this.action, this.pulse = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: SoftCard(
          tint: color.withValues(alpha: .14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, color: color, size: big ? 34 : 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: big ? 21 : 16.5, color: color)),
              ),
              if (pulse) PulseDot(color: color, size: 9),
            ]),
            const SizedBox(height: 6),
            Text(text, style: TextStyle(fontSize: big ? 18 : 14.5, height: 1.35)),
            for (final l in lines.take(5))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  Icon(pulse ? Icons.schedule_rounded : Icons.check_rounded, size: big ? 20 : 16, color: color),
                  const SizedBox(width: 6),
                  Expanded(child: Text(l, style: TextStyle(fontWeight: FontWeight.w600, fontSize: big ? 18 : 14.5), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ),
            if (action != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: action!.$2, child: Text(action!.$1)),
              ),
          ]),
        ),
      );
}

/// Kurzer Hinweis nach einer Aktion ohne Netz.
void showQueuedSnack(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    backgroundColor: const Color(0xFFB26A00),
    content: Row(children: [
      const Icon(Icons.cloud_upload_rounded, color: Colors.white),
      const SizedBox(width: 10),
      Expanded(child: Text(tr('Kein Netz. Gespeichert – wird automatisch gesendet, sobald wieder Netz da ist.'))),
    ]),
  ));
}
