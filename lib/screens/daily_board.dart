import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api.dart';
import '../services/i18n.dart';
import '../services/models.dart';
import 'daily_checkin_screen.dart';
import 'daily_settings_screen.dart';
import 'emergency_screen.dart' show callNumber;
import 'palette.dart';
import 'ui.dart';

String _hm(DateTime t) => DateFormat('H:mm').format(t);

/// Zeile unter dem Namen: „09:02 · nächster 20:00“, „fällig 10:00“, „„Rücken““ …
String dailySubtitle(DailyPerson p) {
  final l = p.latest;
  final parts = <String>[];
  if (l == null) {
    parts.add(tr('heute noch kein Check-in'));
  } else if (l.status == 'open') {
    parts.add(tr('fällig {time}', {'time': _hm(l.due)}));
    if (l.missed) parts.add(tr('noch nicht gemeldet'));
  } else {
    parts.add(_hm(l.when));
    if ((l.note ?? '').isNotEmpty) parts.add('„${l.note}“');
  }
  if (l?.handledBy != null) parts.add(tr('{name} kümmert sich', {'name': l!.handledBy!}));
  if (p.paused) {
    parts.add(tr('pausiert'));
  } else if (p.next != null && (l == null || l.status != 'open')) {
    parts.add(tr('nächster {time}', {'time': _hm(p.next!)}));
  }
  return parts.join(' · ');
}

/// Übersicht: Hinweis-Karte (wer braucht Hilfe?), Liste „Check-in heute“ und 7-Tage-Verlauf.
class DailyBoardSection extends StatelessWidget {
  final AppState state;
  final Future<void> Function(Future<AppState> Function()) run;
  const DailyBoardSection({super.key, required this.state, required this.run});

  @override
  Widget build(BuildContext context) {
    final board = state.dailyBoard;
    final mine = state.daily;
    if (board.isEmpty && mine == null) return const _DailyHint();
    final urgent = board.where((p) => !p.isMe && p.needsAttention).toList();
    final others = board.where((p) => !p.isMe).toList();
    final me = board.where((p) => p.isMe).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final p in urgent) _UrgentCard(person: p, run: run),
      if (mine?.open != null)
        SoftCard(
          gradient: Pal.of(context).brandGradient,
          onTap: () => maybeShowDaily(Navigator.of(context), mine),
          child: Row(children: [
            const Text('🟢🟡🔴', style: TextStyle(fontSize: 22)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(tr('Dein Check-in ist fällig. Jetzt melden'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white),
          ]),
        ),
      SectionTitle(
        tr('Check-in heute'),
        trailing: TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DailySettingsScreen())),
          child: Text(tr('Einstellen')),
        ),
      ),
      SoftCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          for (final (k, p) in [...others, ?me].indexed) ...[
            if (k > 0) const Divider(indent: 72, endIndent: 18),
            _PersonTile(person: p),
          ],
          if (others.isEmpty && me == null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr('Noch niemand hat einen täglichen Check-in.'), style: TextStyle(color: Pal.of(context).muted)),
            ),
        ]),
      ),
      if (others.isNotEmpty) ...[
        SectionTitle(tr('Letzte 7 Tage')),
        SoftCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(children: [
            for (final p in others) WeekRow(person: p, showName: others.length > 1),
          ]),
        ),
      ],
    ]);
  }
}

class _PersonTile extends StatelessWidget {
  final DailyPerson person;
  const _PersonTile({required this.person});

  @override
  Widget build(BuildContext context) {
    final l = person.latest;
    final code = l?.status ?? 'none';
    final color = l == null ? Pal.of(context).muted : DailyColors.of(code);
    return ListTile(
      leading: Avatar(person.isMe ? tr('Du') : person.name, size: 42),
      title: Text(person.isMe ? tr('Du') : person.name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(dailySubtitle(person), maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: l == null
          ? null
          : Pill('${DailyColors.emoji(code)} ${DailyColors.label(code)}',
              color: code == 'open' ? Pal.of(context).muted : (code == 'problem' ? const Color(0xFF9A6A00) : color)),
      onTap: person.isMe ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DailyCheckinScreen())) : null,
    );
  }
}

/// Punkte der letzten 7 Tage (je Termin ein Punkt; gestrichelt = kommt heute noch).
class WeekRow extends StatelessWidget {
  final DailyPerson person;
  final bool showName;
  const WeekRow({super.key, required this.person, this.showName = true});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (showName)
          SizedBox(width: 70, child: Padding(padding: const EdgeInsets.only(top: 20), child: Text(person.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)))),
        for (final (k, (day, codes)) in person.week.indexed)
          Expanded(
            child: Column(children: [
              Text(DateFormat('E', I18n.locale).format(DateTime.tryParse(day) ?? DateTime.now()).replaceAll('.', ''),
                  style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: k == person.week.length - 1 ? FontWeight.w800 : FontWeight.w500)),
              const SizedBox(height: 6),
              if (codes.isEmpty) _dot(null, p),
              for (final c in codes.take(4)) Padding(padding: const EdgeInsets.only(bottom: 3), child: _dot(c, p)),
            ]),
          ),
      ]),
    );
  }

  Widget _dot(String? code, Pal p) => Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: code == null || code == 'later' || code == 'open' ? null : DailyColors.of(code),
          border: code == null || code == 'later' || code == 'open' ? Border.all(color: p.muted.withValues(alpha: .6), width: 2) : null,
        ),
      );
}

/// Große Karte oben: Gelb, Rot oder verpasst – mit Anrufen und „Ich kümmere mich“.
class _UrgentCard extends StatelessWidget {
  final DailyPerson person;
  final Future<void> Function(Future<AppState> Function()) run;
  const _UrgentCard({required this.person, required this.run});

  @override
  Widget build(BuildContext context) {
    final l = person.latest!;
    final alarm = l.status == 'alarm';
    final problem = l.status == 'problem';
    final gradient = alarm
        ? Pal.of(context).dangerGradient
        : problem
            ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFB8860B), Color(0xFFE7B416)])
            : Pal.of(context).warnGradient;
    final title = alarm
        ? tr('{name} hat ALARM gemeldet', {'name': person.name})
        : problem
            ? tr('{name} meldet ein Problem', {'name': person.name})
            : tr('{name} hat sich noch nicht gemeldet', {'name': person.name});
    final sub = alarm || problem
        ? '${(l.note ?? '').isNotEmpty ? '„${l.note}“ · ' : ''}${_hm(l.when)}'
        : tr('Check-in war um {time} fällig.', {'time': _hm(l.due)});
    const white = Colors.white;
    return SoftCard(
      gradient: gradient,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('● CHECK-IN HEUTE'), style: TextStyle(color: white.withValues(alpha: .9), fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 1.3)),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(color: white, fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -.5, height: 1.15)),
        const SizedBox(height: 4),
        Text(sub, style: const TextStyle(color: white, fontSize: 15.5)),
        if (alarm) ...[
          const SizedBox(height: 4),
          Text(tr('Details und Standort siehe Alarm oben.'), style: TextStyle(color: white.withValues(alpha: .85), fontSize: 14)),
        ],
        const SizedBox(height: 14),
        Row(children: [
          if (person.phone.isNotEmpty)
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: white, foregroundColor: alarm ? const Color(0xFFC0281F) : const Color(0xFF7A5600), minimumSize: const Size(0, 46)),
                onPressed: () => callNumber(person.phone),
                icon: const Icon(Icons.call_rounded, size: 20),
                label: Text(tr('Anrufen')),
              ),
            ),
          if (person.phone.isNotEmpty) const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: white.withValues(alpha: .22), foregroundColor: white, minimumSize: const Size(0, 46)),
              onPressed: () => run(() => Api.instance.dailyCare(l.id)),
              child: FittedBox(child: Text(tr('Ich kümmere mich'))),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// Für Mama: großer Knopf „Wie geht es mir?“ und was zuletzt gemeldet wurde.
class DailyMamaCard extends StatelessWidget {
  final DailyMine daily;
  const DailyMamaCard({super.key, required this.daily});

  @override
  Widget build(BuildContext context) {
    final last = daily.last;
    final open = daily.open;
    return SoftCard(
      onTap: () => open != null ? maybeShowDaily(Navigator.of(context), daily) : Navigator.push(context, MaterialPageRoute(builder: (_) => const DailyCheckinScreen())),
      tint: open != null ? const Color(0xFFFFF4D6) : null,
      child: Row(children: [
        Text(open != null ? '⏰' : (last != null ? DailyColors.emoji(last.status) : '🟢'), style: const TextStyle(fontSize: 40)),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(open != null ? tr('Check-in jetzt melden') : tr('Täglicher Check-in'),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              [
                if (last != null && open == null) tr('Zuletzt: {code} um {time}', {'code': DailyColors.label(last.status), 'time': _hm(last.when)}),
                if (daily.next != null && open == null) tr('nächster {time}', {'time': _hm(daily.next!)}),
                if (open != null) tr('fällig {time}', {'time': _hm(open.due)}),
              ].join(' · '),
              style: TextStyle(fontSize: 17, color: Pal.of(context).muted),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Noch niemand hat einen täglichen Check-in: Karte, damit man das Feature findet (ausblendbar).
class _DailyHint extends StatefulWidget {
  const _DailyHint();

  @override
  State<_DailyHint> createState() => _DailyHintState();
}

class _DailyHintState extends State<_DailyHint> {
  static const _key = 'daily_hint_hidden';
  bool _hidden = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _hidden = p.getBool(_key) ?? false);
    });
  }

  Future<void> _hide() async {
    setState(() => _hidden = true);
    (await SharedPreferences.getInstance()).setBool(_key, true);
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final p = Pal.of(context);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('🟢🟡🔴', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Neu: Täglicher Check-in'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              const SizedBox(height: 4),
              Text(tr('Zu festen Zeiten Grün, Gelb oder Rot melden, für dich oder z. B. für Mama. Ohne Meldung erfährt es das Netzwerk.'),
                  style: TextStyle(color: p.muted, fontSize: 15)),
            ]),
          ),
          IconButton(tooltip: tr('Ausblenden'), onPressed: _hide, icon: Icon(Icons.close_rounded, color: p.muted, size: 20)),
        ]),
        const SizedBox(height: 10),
        BrandButton(
          label: tr('Täglichen Check-in einrichten'),
          icon: Icons.today_rounded,
          height: 50,
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DailySettingsScreen())),
        ),
      ]),
    );
  }
}
