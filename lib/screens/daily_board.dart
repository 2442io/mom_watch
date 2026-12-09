import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/i18n.dart';
import '../services/models.dart';
import 'daily_checkin_screen.dart';
import 'daily_settings_screen.dart';
import 'emergency_screen.dart' show callNumber;
import 'help_screen.dart';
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
                style: FilledButton.styleFrom(backgroundColor: white, foregroundColor: alarm ? const Color(0xFFC0281F) : const Color(0xFF7A5600), minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 8)),
                onPressed: () => callNumber(person.phone),
                icon: const Icon(Icons.call_rounded, size: 20),
                label: Text(tr('Anrufen')),
              ),
            ),
          if (person.phone.isNotEmpty) const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: white.withValues(alpha: .22), foregroundColor: white, minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 8)),
              onPressed: () => run(() => Api.instance.dailyCare(l.id)),
              child: Text(tr('Ich kümmere mich'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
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


/// Übersicht: Check-in immer sichtbar. Oben, wer Hilfe braucht; darunter eine kompakte Zeile mit allen
/// (farbiger Punkt je Person) und „Melden“. Antippen öffnet den Reiter „Check-in“.
class DailyStrip extends StatelessWidget {
  final AppState state;
  final Future<void> Function(Future<AppState> Function()) run;
  /// null: alles; true: nur die dringenden Karten (Gelb/Rot/verpasst); false: nur die Zeile mit allen.
  final bool? urgentOnly;
  const DailyStrip({super.key, required this.state, required this.run, this.urgentOnly});

  /// Wann braucht der tägliche Check-in als Nächstes etwas von mir? (zum Reihen auf der Übersicht)
  static DateTime? nextAction(AppState s) {
    final mine = s.daily;
    if (mine?.open != null) return DateTime.fromMillisecondsSinceEpoch(0);
    return mine?.next;
  }

  static bool hasUrgent(AppState s) => s.dailyBoard.any((x) => !x.isMe && x.needsAttention);

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final board = state.dailyBoard;
    final mine = state.daily;
    final urgent = board.where((x) => !x.isMe && x.needsAttention).toList();
    final people = [...board.where((x) => !x.isMe), ...board.where((x) => x.isMe)];
    final open = mine?.open;
    final setUp = board.isNotEmpty || mine != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (urgentOnly != false)
        for (final x in urgent) _UrgentCard(person: x, run: run),
      if (urgentOnly != true)
      SoftCard(
        gradient: open != null ? p.brandGradient : null,
        onTap: () => homeTab.value = 1,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('🟢🟡🔴', style: TextStyle(fontSize: 18)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(open != null ? tr('Dein Check-in ist fällig') : tr('Täglicher Check-in'),
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: open != null ? Colors.white : null)),
            ),
            Icon(Icons.chevron_right_rounded, color: open != null ? Colors.white : p.muted),
          ]),
          const SizedBox(height: 12),
          if (!setUp)
            Text(tr('Zu festen Zeiten Grün, Gelb oder Rot melden, für dich oder z. B. für Mama. Ohne Meldung erfährt es das Netzwerk.'),
                style: TextStyle(color: p.muted, fontSize: 15))
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final x in people.take(8))
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: Column(children: [
                      Stack(clipBehavior: Clip.none, children: [
                        Avatar(x.isMe ? tr('Du') : x.name, size: 44),
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: x.latest == null || x.latest!.status == 'open' ? p.card : DailyColors.of(x.latest!.status),
                              border: Border.all(color: x.latest?.status == 'open' ? p.warn : p.card, width: 3),
                            ),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      Text(x.isMe ? tr('Du') : x.name.split(' ').first,
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: open != null ? Colors.white : null)),
                    ]),
                  ),
              ]),
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: open != null
                ? FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: p.brand, minimumSize: const Size(0, 48)),
                    onPressed: () => maybeShowDaily(Navigator.of(context), mine),
                    child: Text(tr('Jetzt melden')),
                  )
                : !setUp
                    ? BrandButton(
                        label: tr('Täglichen Check-in einrichten'),
                        icon: Icons.today_rounded,
                        height: 48,
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DailySettingsScreen())),
                      )
                    : OutlinedButton(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DailyCheckinScreen())),
                        child: Text(tr('Wie geht es mir? Jetzt melden')),
                      ),
          ),
        ]),
      ),
    ]);
  }
}

/// Reiter „Check-in“: mein Check-in mit Slider, wer Hilfe braucht, alle von heute, 7 Tage, Einrichten.
class DailyHomeScreen extends StatefulWidget {
  const DailyHomeScreen({super.key});

  @override
  State<DailyHomeScreen> createState() => _DailyHomeScreenState();
}

class _DailyHomeScreenState extends State<DailyHomeScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    if (appState.value == null) _refresh();
  }

  Future<void> _refresh() async {
    try {
      await Api.instance.state();
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _run(Future<AppState> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  void _settings() => Navigator.push(context, MaterialPageRoute(builder: (_) => const DailySettingsScreen())).then((_) => _refresh());

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Check-in')),
        actions: [
          IconButton(tooltip: tr('Einrichten'), onPressed: _settings, icon: const Icon(Icons.tune_rounded)),
          const HelpButton(),
        ],
      ),
      body: ValueListenableBuilder<AppState?>(
        valueListenable: appState,
        builder: (context, s, _) {
          if (s == null) {
            return Center(child: _error != null ? Padding(padding: const EdgeInsets.all(24), child: Text(_error!)) : const CircularProgressIndicator());
          }
          final mine = s.daily;
          final others = s.dailyBoard.where((x) => !x.isMe).toList();
          final urgent = others.where((x) => x.needsAttention).toList();
          final open = mine?.open;
          final last = mine?.last;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
              for (final x in urgent) _UrgentCard(person: x, run: _run),
              // Mein Check-in: direkt hier per Slider melden
              Container(
                margin: const EdgeInsets.symmetric(vertical: 7),
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const RadialGradient(center: Alignment(0, -1.4), radius: 1.6, colors: [Color(0xFF1E6B55), Color(0xFF0D2A22)]),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(open != null ? tr('● DEIN CHECK-IN IST FÄLLIG') : tr('● DU'),
                      style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 1.3)),
                  const SizedBox(height: 8),
                  Text(tr('Wie geht es dir?'), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -.6)),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (open != null) tr('fällig {time}', {'time': _hm(open.due)}),
                      if (open == null && last != null) tr('Zuletzt: {code} um {time}', {'code': DailyColors.label(last.status), 'time': _hm(last.when)}),
                      if (open == null && mine?.next != null) tr('nächster {time}', {'time': _hm(mine!.next!)}),
                      if (mine == null || !mine.hasPlan) tr('Du kannst dich jederzeit melden.'),
                    ].join(' · '),
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                  const SizedBox(height: 16),
                  CodeSlider(
                    height: 72,
                    onPicked: (code) => Navigator.push(
                        context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => DailyCheckinScreen(slot: open, autoPick: code))),
                  ),
                ]),
              ),
              if (mine == null || !mine.hasPlan)
                SoftCard(
                  onTap: _settings,
                  child: Row(children: [
                    Icon(Icons.alarm_add_rounded, color: p.brand, size: 28),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('Feste Zeiten einrichten'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
                        Text(tr('Für dich oder z. B. für Mama. Die Erinnerung läutet, bis ein Code kommt.'), style: TextStyle(color: p.muted)),
                      ]),
                    ),
                    Icon(Icons.chevron_right_rounded, color: p.muted),
                  ]),
                ),
              SectionTitle(tr('Heute im Netzwerk'), trailing: TextButton(onPressed: _settings, child: Text(tr('Einrichten')))),
              SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: others.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(tr('Noch niemand aus deinen Netzwerken hat einen täglichen Check-in. Tippe auf „Einrichten“, z. B. für Mama.'),
                            style: TextStyle(color: p.muted)),
                      )
                    : Column(children: [
                        for (final (k, x) in others.indexed) ...[
                          if (k > 0) const Divider(indent: 72, endIndent: 18),
                          _PersonTile(person: x),
                        ],
                      ]),
              ),
              if (others.isNotEmpty) ...[
                SectionTitle(tr('Letzte 7 Tage')),
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Column(children: [for (final x in others) WeekRow(person: x, showName: others.length > 1)]),
                ),
              ],
            ]),
          );
        },
      ),
    );
  }
}

/// Zahl für das Abzeichen am Reiter: wer Hilfe braucht, plus mein fälliger Check-in.
int dailyBadge(AppState? s) =>
    s == null ? 0 : s.dailyBoard.where((x) => !x.isMe && x.needsAttention).length + (s.daily?.open != null ? 1 : 0);
