import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'i18n.dart';
import 'models.dart';

/// Teilen-Knopf: eine Unterwegs-Meldung als fertigen Text über das Teilen-Menü
/// von Android verschicken (WhatsApp, Signal, SMS, E-Mail …). Kostenlos, ohne
/// Konto, ohne Server: die App gibt nur den Text weiter, man sieht ihn vor dem
/// Senden in WhatsApp bzw. Signal und wählt dort selbst, an wen er geht.
///
/// Beispiel: „Ich bin unterwegs: 🥾 Wandern – Rax-Runde.
/// Seit 13:00, zurück um ca. 16:00.
/// Tour: https://…“
String tripShareText(Checkin c, {String myId = '', bool? own, DateTime? now}) {
  now ??= DateTime.now();
  final a = c.act;
  own ??= c.travelerId.isNotEmpty && c.travelerId == myId;
  final today = _sameDay(now, c.deadline) ? '' : '${DateFormat('d.M.', I18n.locale).format(c.deadline)} ';
  final hm = DateFormat.Hm(I18n.locale);
  String at(DateTime d) => '${_sameDay(now!, d) ? '' : '${DateFormat('d.M.', I18n.locale).format(d)} '}${hm.format(d)}';

  final what = '${a.emoji} ${a.label}${c.title.isNotEmpty && c.title != a.label ? ' – ${c.title}' : ''}';
  final others = c.companions.where((x) => x.$1 != myId).map((x) => x.$2).toList();
  final withWho = others.join(', ');
  final planned = c.startedAt.isAfter(now);
  final back = '$today${hm.format(c.deadline)}';

  final lines = <String>[];
  switch (c.status) {
    case 'sos':
      lines.add(own
          ? tr('🆘 Ich brauche Hilfe: {r}', {'r': c.sosReason ?? tr('Notfall')})
          : tr('🆘 {name} hat Hilfe gerufen: {r}', {'name': c.traveler, 'r': c.sosReason ?? tr('Notfall')}));
      lines.add(what);
    case 'due' || 'escalated' when !own:
      lines.add(tr('⚠️ {name} wollte um {t} zurück sein und hat sich noch nicht gemeldet.', {'name': c.traveler, 't': back}));
      lines.add(what);
    default:
      final head = own
          ? (planned
              ? (withWho.isEmpty ? tr('Ich bin ab {t} unterwegs:', {'t': at(c.startedAt)}) : tr('Ich bin ab {t} mit {who} unterwegs:', {'t': at(c.startedAt), 'who': withWho}))
              : (withWho.isEmpty ? tr('Ich bin unterwegs:') : tr('Ich bin mit {who} unterwegs:', {'who': withWho})))
          : (planned
              ? (withWho.isEmpty
                  ? tr('{name} ist ab {t} unterwegs:', {'name': c.traveler, 't': at(c.startedAt)})
                  : tr('{name} ist ab {t} mit {who} unterwegs:', {'name': c.traveler, 't': at(c.startedAt), 'who': withWho}))
              : (withWho.isEmpty ? tr('{name} ist unterwegs:', {'name': c.traveler}) : tr('{name} ist mit {who} unterwegs:', {'name': c.traveler, 'who': withWho})));
      lines.add('$head $what.');
      final end = c.roundTrip ? tr('zurück um ca. {t}', {'t': back}) : tr('Ankunft ca. {t}', {'t': back});
      lines.add(planned ? '${end[0].toUpperCase()}${end.substring(1)}.' : '${tr('Seit {t}', {'t': at(c.startedAt)})}, $end.');
  }
  final link = c.link;
  if (link != null && RegExp(r'^https?://', caseSensitive: false).hasMatch(link)) {
    lines.add(tr('Tour: {url}', {'url': link}));
  }
  // Nur im Notfall den letzten Standort mitschicken, z. B. an Nachbarn ohne App
  if (c.isAlarm && c.mapUrl != null) {
    lines.add(c.locAt != null ? tr('Letzter Standort ({t}): {url}', {'t': at(c.locAt!), 'url': c.mapUrl}) : tr('Letzter Standort: {url}', {'url': c.mapUrl}));
  }
  return lines.join('\n');
}

/// Öffnet das Teilen-Menü (WhatsApp, Signal, SMS …) mit dem fertigen Text.
Future<void> shareTrip(Checkin c, {String myId = '', bool? own}) async {
  final text = tripShareText(c, myId: myId, own: own);
  await SharePlus.instance.share(ShareParams(text: text, subject: tr('Unterwegs-Meldung')));
}

bool _sameDay(DateTime a, DateTime b) {
  final x = a.toLocal(), y = b.toLocal();
  return x.year == y.year && x.month == y.month && x.day == y.day;
}
