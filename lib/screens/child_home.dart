import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/location_service.dart';
import '../services/models.dart';
import '../services/trip_share.dart';
import 'emergency_screen.dart';
import 'trip_new_screen.dart';
import 'networks_screen.dart';
import 'trip_progress.dart';
import 'motion.dart';
import 'scenes.dart';
import 'palette.dart';
import 'ui.dart';
import 'loud_alarm_screen.dart';
import 'daily_board.dart';
import 'offline_banner.dart';
import 'loc_mode.dart';
import '../services/outbox.dart';
import '../services/fall_detector.dart';
import 'help_screen.dart';
import 'trip_map.dart';
import 'stats_screen.dart';
import 'history_screen.dart';
import 'steps_screen.dart';
import 'season.dart';
import 'weather_card.dart';
import '../services/visible_timer.dart';
import '../services/weather.dart';
import '../services/updater.dart';
import '../services/notification_service.dart';
import '../services/i18n.dart';

/// Ansicht für alle mit eigenem Konto: selbst unterwegs melden, die Meldungen
/// der Netzwerke sehen, bestätigen, kümmern, anrufen.
class ChildHome extends StatefulWidget {
  final VoidCallback onUnpair;
  const ChildHome({super.key, required this.onUnpair});

  @override
  State<ChildHome> createState() => _ChildHomeState();
}

class _ChildHomeState extends State<ChildHome> with WidgetsBindingObserver {
  final api = Api.instance;
  AppState? _s;
  String? _error;
  VisibleTimer? _poll;
  VisibleTimer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _s = api.last;
    Outbox.items.addListener(_onOutbox);
    _refresh();
    _poll = VisibleTimer(const Duration(seconds: 20), _refresh, catchUp: false, onHidden: () => _refresh(hidden: true));
    // Countdown bis zum Alarm ans Netzwerk sekundengenau anzeigen
    _tick = VisibleTimer(const Duration(seconds: 1), () {
      if (mounted && (_s?.open.any((c) => c.status == 'due') ?? false)) setState(() {});
    });
  }

  /// Postausgang geändert: Karte neu zeichnen; alles gesendet → neuen Stand holen.
  void _onOutbox() {
    if (!mounted) return;
    if (Outbox.items.value.isEmpty) {
      _refresh();
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    Outbox.items.removeListener(_onOutbox);
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      LiveLocation.nudge();
    }
  }

  Future<void> _answerInvite(PendingInvite inv, bool accept) async {
    try {
      final r = await Api.instance.answerInvite(inv.id, accept);
      if (mounted && r['msg'] != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${r['msg']}')));
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    _refresh();
  }

  /// [hidden]: Bildschirm aus, nur das Nötigste (siehe Api.backgroundTick).
  Future<void> _refresh({bool hidden = false}) async {
    if (!hidden) WeatherService.refresh();
    try {
      final s = hidden ? await api.backgroundTick() : await api.state();
      initPush();
      if (mounted) setState(() {
        _s = s;
        _error = null;
      });
    } on ApiException catch (e) {
      if (e.status == 401) {
        await api.unpair();
        widget.onUnpair();
        return;
      }
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _nudge(Checkin c) async {
    await _do(() => api.nudge(c.id));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Erinnerung mit Ton an dein Netzwerk geschickt.'))));
    }
  }

  Future<void> _do(Future<AppState> Function() f) async {
    try {
      final s = await f();
      if (mounted) setState(() => _s = s);
    } on QueuedOffline {
      if (mounted) {
        showQueuedSnack(context);
        setState(() {}); // Karte zeigt „wartet auf Netz“
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _openNetworks() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const NetworksScreen()));
    _refresh();
  }

  Future<void> _newTrip(AppState s) async {
    final r = await Navigator.push<AppState>(context,
        MaterialPageRoute(builder: (_) => TripNewScreen(networks: s.networks)));
    if (r != null && mounted) {
      setState(() => _s = r);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Gemeldet. Dein Netzwerk ist informiert.'))));
    }
  }

  Future<void> _extend(Checkin c) async {
    final r = await askReason(context, extend: true, deadline: c.deadline);
    if (r == null) return;
    await _do(() => api.extend(c.id, r.$1, r.$2));
    final mine = _s?.checkin;
    if (mine != null) {
      await scheduleLocalSoonReminder(mine.id, mine.deadline);
      await scheduleLocalDueAlarm(mine.id, mine.deadline);
    }
  }

  Future<void> _cancel(Checkin c) async {
    final r = await askReason(context, extend: false);
    if (r == null) return;
    await cancelLocalReminders(c.id);
    await _do(() => api.cancel(c.id, r.$2));
  }

  Future<void> _locMode(Checkin c) async {
    final m = await pickLocMode(context, c.locEvery);
    if (m == null || m == c.locEvery) return;
    await _do(() => api.setLocMode(c, m));
  }

  Future<void> _finish(Checkin c) async {
    await cancelLocalReminders(c.id);
    await _do(() => api.finish(c.id, label: c.finishLabel));
  }

  /// Karten der Übersicht nach Dringlichkeit: eigene Tour, Touren der anderen, täglicher Check-in.
  List<({DateTime at, String? title, Widget child})> _blocks(AppState s) {
    final zero = DateTime.fromMillisecondsSinceEpoch(0);
    DateTime due(Checkin c) => c.isAlarm ? zero : (c.isPlanned ? c.startedAt : c.deadline);
    final items = <({DateTime at, String kind, Widget child})>[
      if (s.checkin != null)
        (
          at: due(s.checkin!),
          kind: 'me',
          child: _MyTripCard(
            checkin: s.checkin!,
            onFinish: () => _finish(s.checkin!),
            onExtend: () => _extend(s.checkin!),
            onCancel: () => _cancel(s.checkin!),
            onLocMode: () => _locMode(s.checkin!),
            onNudge: () => _nudge(s.checkin!),
          ),
        ),
      for (final c in s.open)
        (
          at: due(c),
          kind: 'open',
          child: _OpenCard(
            key: ValueKey(c.id),
            checkin: c,
            myId: s.myId,
            onAck: () => _do(() => api.ack(c.id)),
            onCare: () => _do(() => api.care(c.id)),
            onClose: () => _do(() => api.close(c.id)),
            onFinish: () => _finish(c),
            onExtend: () => _extend(c),
          ),
        ),
      (
        at: DailyStrip.nextAction(s) ?? DateTime(9999),
        kind: 'daily',
        child: DailyStrip(state: s, run: _do, urgentOnly: false),
      ),
    ];
    // stabil sortieren (bei Gleichstand bleibt die Reihenfolge oben)
    final sorted = [for (final (k, x) in items.indexed) (k, x)]
      ..sort((a, b) {
        final c = a.$2.at.compareTo(b.$2.at);
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    String? prev;
    final out = <({DateTime at, String? title, Widget child})>[];
    for (final (_, x) in sorted) {
      final title = x.kind == prev
          ? null
          : switch (x.kind) {
              'me' => tr('Du'),
              'open' => tr('Unterwegs in deinen Netzwerken'),
              _ => null,
            };
      prev = x.kind;
      out.add((at: x.at, title: title, child: x.child));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final p = Pal.of(context);
    final showCta = s != null && s.checkin == null && s.networks.isNotEmpty;
    var i = 0; // Reihenfolge fürs gestaffelte Einblenden
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: AnimatedSwitcher(
        duration: Motion.move,
        transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Motion.out), child: FadeTransition(opacity: a, child: c)),
        child: !showCta
            ? const SizedBox.shrink()
            : Padding(
                key: const ValueKey('cta'),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: BrandButton(
                  label: tr('Ich bin unterwegs'),
                  icon: Icons.hiking_rounded,
                  height: 62,
                  onPressed: () => _newTrip(s),
                ),
              ),
      ),
      body: s == null
          ? Center(child: _error != null ? Padding(padding: const EdgeInsets.all(24), child: Text(_error!)) : const CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 12, 16, 110),
                children: [
                  FadeSlideIn(index: i++, child: _Header(name: s.myName)),
                  const SizedBox(height: 14),
                  const OfflineBanner(),
                  if (_error != null && Outbox.online.value)
                    SoftCard(tint: p.warnSoft, child: Row(children: [
                      Icon(Icons.wifi_off_rounded, color: p.warn),
                      const SizedBox(width: 12),
                      Expanded(child: Text(_error!)),
                    ])),
                  UpdateBanner(update: s.update),
                  const LoudAlarmBanner(),
                  FadeSlideIn(index: i++, child: _StatusHero(state: s)),
                  const WeatherCard(),
                  if (!s.push)
                    SoftCard(
                      child: Row(children: [
                        Icon(Icons.notifications_paused_rounded, color: p.muted),
                        const SizedBox(width: 12),
                        Expanded(child: Text(tr('Push ist am Server noch nicht eingerichtet. Meldungen kommen bis dahin über ntfy.'))),
                      ]),
                    ),
                  for (final (name, level) in s.lowBattery)
                    FadeSlideIn(
                      index: i++,
                      child: SoftCard(
                        tint: Colors.orange.withValues(alpha: .12),
                        child: Row(children: [
                          Icon(Icons.battery_alert_rounded, color: Colors.orange.shade800, size: 30),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(tr('{name}: Akku nur noch {n} %', {'name': name, 'n': level}),
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          ),
                        ]),
                      ),
                    ),
                  if (DailyStrip.hasUrgent(s)) FadeSlideIn(index: i++, child: DailyStrip(state: s, run: _do, urgentOnly: true)),
                  for (final inv in s.invites)
                    FadeSlideIn(index: i++, child: _InviteCard(invite: inv, onAnswer: (ok) => _answerInvite(inv, ok))),
                  if (s.networks.isEmpty && s.invites.isEmpty)
                    FadeSlideIn(
                      index: i++,
                      child: EmptyState(
                        emoji: '👋',
                        title: tr('Willkommen!'),
                        text: tr('Du bist noch in keinem Netzwerk. Leg eins an, z. B. „Familie“, oder nimm eine Einladung an.'),
                        action: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          BrandButton(label: tr('Netzwerk anlegen'), icon: Icons.group_add_rounded, height: 54, onPressed: _openNetworks),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.mark_email_read_rounded),
                            label: Text(tr('Einladung annehmen')),
                            onPressed: () async {
                              if (await acceptInviteDialog(context)) _refresh();
                            },
                          ),
                        ]),
                      ),
                    ),
                  // Gereiht nach dem, was als Nächstes etwas braucht: Alarm/fällig zuerst, dann die nächste Frist
                  for (final b in _blocks(s)) ...[
                    if (b.title != null) SectionTitle(b.title!),
                    FadeSlideIn(index: i++, child: b.child),
                  ],
                  const StepsTodayCard(),
                  if (s.recent.isNotEmpty) ...[
                    SectionTitle(tr('Verlauf'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          TextButton(
                            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StatsScreen())),
                            child: Text(tr('Statistik')),
                          ),
                          TextButton(
                            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
                            child: Text(tr('Alle')),
                          ),
                        ])),
                    FadeSlideIn(
                      index: i++,
                      child: SoftCard(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(children: [
                          for (final (k, c) in s.recent.take(5).indexed) ...[
                            if (k > 0) const Divider(indent: 72, endIndent: 18),
                            HistoryTile(checkin: c),
                          ],
                        ]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

/// Kopf: Datum klein, Begrüßung groß.
class _Header extends StatelessWidget {
  final String name;
  const _Header({required this.name});

  @override
  Widget build(BuildContext context) {
    final first = name.trim().isEmpty ? '' : name.trim().split(' ').first;
    final h = DateTime.now().hour;
    final hello = h < 11 ? tr('Guten Morgen') : (h < 18 ? tr('Hallo') : tr('Guten Abend'));
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(DateFormat('EEEE, d. MMMM', I18n.locale).format(DateTime.now()),
                  style: TextStyle(color: Pal.of(context).muted, fontWeight: FontWeight.w600, fontSize: 14)),
              const WeatherChip(),
            ]),
            const SizedBox(height: 2),
            Text(first.isEmpty ? 'Mom Watch' : '$hello, $first',
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1.15)),
          ]),
        ),
        const HelpButton(),
        const SizedBox(width: 4),
        Avatar(name.isEmpty ? '?' : name, size: 46),
      ]),
    );
  }
}

/// Große Statuskarte oben: alles ruhig, jemand unterwegs oder Alarm.
class _StatusHero extends StatelessWidget {
  final AppState state;
  const _StatusHero({required this.state});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final alarm = state.open.where((c) => c.isAlarm).toList();
    final out = state.open;
    final (Gradient g, String scene, String title, String sub) = alarm.isNotEmpty
        ? (
            p.dangerGradient,
            'alarm',
            alarm.first.status == 'sos' ? tr('{name} braucht Hilfe', {'name': alarm.first.traveler}) : tr('{name} hat sich nicht gemeldet', {'name': alarm.first.traveler}),
            tr('Bitte kurz nachsehen oder anrufen.'),
          )
        : out.isNotEmpty
            ? (
                p.brandGradient,
                'out',
                state.checkin != null
                    ? (out.length == 1
                        ? tr('Du und {name} seid unterwegs', {'name': out.first.traveler})
                        : tr('Du und {n} weitere seid unterwegs', {'n': out.length}))
                    : out.length == 1
                        ? tr('{name} ist unterwegs', {'name': out.first.traveler})
                        : tr('{n} sind unterwegs', {'n': out.length}),
                tr('Alles im Zeitplan. Du wirst informiert, falls nicht.'),
              )
            : state.checkin != null
                ? (
                    p.brandGradient,
                    'out',
                    tr('Du bist unterwegs'),
                    state.networks.isEmpty
                        ? tr('Sonst ist niemand unterwegs.')
                        : tr('Sonst ist niemand aus {n} unterwegs.', {'n': state.networks.map((n) => n.name).join(', ')}),
                  )
                : (
                p.brandGradient,
                'home',
                tr('Alle sind zu Hause'),
                state.networks.isEmpty
                    ? tr('Sobald du in einem Netzwerk bist, siehst du hier, wer unterwegs ist.')
                    : tr('Niemand aus {n} ist gerade unterwegs.', {'n': state.networks.map((n) => n.name).join(', ')}),
              );
    return ValueListenableBuilder<Weather?>(
      valueListenable: weatherNow,
      builder: (context, w, _) {
        // Ruhig oder unterwegs: Farben und Bild der Jahreszeit; Alarm bleibt rot und schlicht
        final Gradient bg = scene == 'alarm' ? g : seasonGradient(currentSeason(), w?.now);
        return AnimatedContainer(
      duration: Motion.move,
      curve: Motion.out,
      margin: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        gradient: bg,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [BoxShadow(color: bg.colors.first.withValues(alpha: .16), blurRadius: 20, offset: const Offset(0, 2))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        if (scene != 'alarm') Positioned.fill(child: SeasonLayer(weather: w?.now, house: scene == 'home')),
        // Bei Alarm die Glocke; sonst zeigt die Landschaft der Jahreszeit das Bild (Haus zu Hause, kein Aktivitäts-Symbol)
        if (scene == 'alarm') const Positioned(right: -10, bottom: -8, child: StatusScene(kind: 'alarm', size: 140)),
        Padding(
          // Unten ein Streifen für die Landschaft der Jahreszeit (nicht bei Alarm)
          padding: EdgeInsets.fromLTRB(22, scene == 'alarm' ? 20 : 30, 64, scene == 'alarm' ? 22 : 66),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              PulseDot(color: Colors.white, size: 9),
              const SizedBox(width: 4),
              Text(alarm.isNotEmpty ? tr('ALARM') : (out.isNotEmpty || state.checkin != null ? tr('LIVE') : tr('RUHIG')),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 1.4)),
            ]),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -.6, height: 1.15)),
            const SizedBox(height: 6),
            Text(sub, style: TextStyle(color: Colors.white.withValues(alpha: .88), fontSize: 15.5, height: 1.35)),
            if (out.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(children: [
                SizedBox(
                  height: 34,
                  width: 34 + (out.length.clamp(1, 4) - 1) * 22.0,
                  child: Stack(children: [
                    for (final (k, c) in out.take(4).indexed)
                      Positioned(
                        left: k * 22.0,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: Avatar(c.traveler, size: 30),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(out.map((c) => '${c.act.emoji} ${c.whoWith(state.myId)}').join('   '),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              ]),
            ],
          ]),
        ),
      ]),
    );
      },
    );
  }
}

class _InviteCard extends StatelessWidget {
  final PendingInvite invite;
  final void Function(bool) onAnswer;
  const _InviteCard({required this.invite, required this.onAnswer});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Avatar(invite.network, size: 46, icon: Icons.mail_rounded),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(invite.by.isEmpty ? tr('Einladung') : tr('Einladung von {by}', {'by': invite.by}),
                  style: TextStyle(fontSize: 13.5, color: p.muted, fontWeight: FontWeight.w600)),
              Text(tr('„{n}“ beitreten?', {'n': invite.network}), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Text(tr('Du siehst dann, wenn jemand aus diesem Netzwerk unterwegs ist, und bekommst einen Alarm, wenn sich jemand nicht rechtzeitig zurückmeldet.'),
            style: TextStyle(color: p.muted, height: 1.4)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: BrandButton(label: tr('Beitreten'), icon: Icons.check_rounded, height: 50, onPressed: () => onAnswer(true))),
          const SizedBox(width: 10),
          TextButton(onPressed: () => onAnswer(false), child: Text(tr('Ablehnen'))),
        ]),
      ]),
    );
  }
}

/// Restzeit kurz: „1:34“ (Std:Min) oder „12 Min“.
String _leftShort(Checkin c) {
  final d = c.deadline.difference(DateTime.now());
  if (d.isNegative) return '0';
  if (d.inMinutes < 60) return '${d.inMinutes}';
  return '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}';
}

String _leftUnit(Checkin c) => c.deadline.difference(DateTime.now()).inMinutes < 60 ? tr('Min.') : tr('Std.');

double _progress(Checkin c) {
  final total = c.deadline.difference(c.startedAt).inSeconds;
  if (c.isPlanned || total <= 0) return 0;
  return (DateTime.now().difference(c.startedAt).inSeconds / total).clamp(0.0, 1.0);
}

Color _tone(BuildContext context, Checkin c) {
  final p = Pal.of(context);
  if (c.status == 'sos' || c.status == 'escalated') return p.danger;
  if (c.status == 'due' || c.deadline.difference(DateTime.now()).inMinutes < 15) return p.warn;
  return p.brand;
}

class _OpenCard extends StatelessWidget {
  final Checkin checkin;
  final String myId;
  final VoidCallback onAck;
  final VoidCallback onCare;
  final VoidCallback onClose;
  final VoidCallback? onFinish; // gemeinsame Tour: auch Mitreisende beenden
  final VoidCallback? onExtend;
  const _OpenCard({
    super.key,
    required this.checkin,
    required this.myId,
    required this.onAck,
    required this.onCare,
    required this.onClose,
    this.onFinish,
    this.onExtend,
  });

  @override
  Widget build(BuildContext context) {
    final c = checkin;
    final p = Pal.of(context);
    final a = c.act;
    final t = DateFormat.Hm(I18n.locale);
    final left = c.deadline.difference(DateTime.now()).inMinutes;
    final iAcked = c.acks.any((x) => x.id == myId);
    final tone = _tone(context, c);
    final acked = c.acks.map((x) => x.name).join(', ');

    final (String pill, IconData pillIcon) = switch (c.status) {
      'sos' => (tr('SOS'), Icons.sos_rounded),
      'escalated' => (tr('Keine Rückmeldung'), Icons.warning_rounded),
      'due' => (tr('Zeit um'), Icons.alarm_rounded),
      _ => left >= 0 ? (tr('noch {m} Min.', {'m': left}), Icons.schedule_rounded) : (tr('überfällig'), Icons.alarm_rounded),
    };

    return SoftCard(
      tint: c.isAlarm ? (c.status == 'due' ? p.warnSoft : p.dangerSoft) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(clipBehavior: Clip.none, children: [
            Avatar(c.traveler, size: 50),
            Positioned(
              right: -4,
              bottom: -4,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: p.card, shape: BoxShape.circle),
                child: Text(a.emoji, style: const TextStyle(fontSize: 15)),
              ),
            ),
          ]),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.whoWith(myId), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -.3)),
              if (c.withMe(myId))
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 2),
                  child: Pill(tr('Du bist dabei'), color: p.brand, icon: Icons.hiking_rounded),
                ),
              Text(c.title.isNotEmpty ? c.title : a.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted)),
            ]),
          ),
          const SizedBox(width: 8),
          Pill(pill, color: tone, icon: pillIcon, solid: c.isAlarm),
        ]),
        if (c.note != null && c.note!.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('„${c.note}“', style: const TextStyle(fontStyle: FontStyle.italic)),
        ],
        const SizedBox(height: 14),
        TripProgress(checkin: c, height: 8),
        const SizedBox(height: 8),
        Row(children: [
          Text(t.format(c.startedAt), style: TextStyle(color: p.muted, fontSize: 13.5, fontWeight: FontWeight.w600)),
          const Spacer(),
          Text(tr('zurück {t}', {'t': t.format(c.deadline)}), style: TextStyle(color: p.muted, fontSize: 13.5, fontWeight: FontWeight.w600)),
        ]),
        if (c.status == 'due') ...[
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.timer_outlined, color: p.warn, size: 20),
            const SizedBox(width: 6),
            Text(tr('Alarm ans Netzwerk in '), style: const TextStyle(fontWeight: FontWeight.w600)),
            RollingText(_mmss(c.escalateAt), falling: true, style: TextStyle(fontWeight: FontWeight.w800, color: p.warn, fontSize: 17)),
          ]),
        ],
        if (c.status == 'escalated')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(tr('🚨 Keine Rückmeldung seit {t}!', {'t': t.format(c.deadline)}), style: TextStyle(fontWeight: FontWeight.w700, color: p.danger)),
          ),
        if (c.status == 'sos')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(tr('🆘 HILFE: {r}', {'r': c.sosReason ?? tr('Notfall')}), style: TextStyle(fontWeight: FontWeight.w700, color: p.danger)),
          ),
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 4, children: [
          _Meta(icon: acked.isNotEmpty ? Icons.done_all_rounded : Icons.visibility_off_outlined, text: acked.isNotEmpty ? tr('Gesehen: {who}', {'who': acked}) : tr('Noch nicht gesehen')),
          if (c.networks.isNotEmpty) _Meta(icon: Icons.groups_rounded, text: c.networks.join(', ')),
          if (c.extensions > 0) _Meta(icon: Icons.more_time_rounded, text: tr('{n}× verlängert', {'n': c.extensions})),
          if (c.locAt != null) _Meta(icon: Icons.my_location_rounded, text: tr('Standort von {t}', {'t': t.format(c.locAt!)})),
          if (c.locEvery != 0) _Meta(icon: c.locEvery < 0 ? Icons.location_off_rounded : Icons.timer_outlined, text: c.locLabel),
          // Akku und Schritte unterwegs (nur Android-App der Person)
          if (c.batteryEnd != null)
            _Meta(
                icon: (c.batteryEnd ?? 100) <= 20 ? Icons.battery_alert_rounded : Icons.battery_5_bar_rounded,
                text: tr('Akku {n} %', {'n': c.batteryEnd}) + ((c.batteryUsed ?? 0) > 0 ? ' (−${c.batteryUsed})' : '')),
          if (c.steps != null && c.steps! > 0) _Meta(icon: Icons.directions_walk_rounded, text: tr('{n} Schritte', {'n': stepsFmt(c.steps!)})),
        ]),
        // Karte mit Route direkt in der App (OpenStreetMap), antippen = große Karte
        if (c.locAt != null && c.locEvery >= 0) ...[
          const SizedBox(height: 12),
          TripMapPreview(checkin: c),
        ],
        if (c.handledBy != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Pill(tr('{name} kümmert sich', {'name': c.handledBy}), color: p.brand, icon: Icons.directions_run_rounded),
          ),
        const SizedBox(height: 14),
        Row(children: [
          if (c.isAlarm && c.handledBy == null)
            Expanded(
              child: BrandButton(label: tr('Ich kümmere mich'), icon: Icons.directions_run_rounded, height: 50, gradient: p.dangerGradient, onPressed: onCare),
            )
          else if (c.acks.isEmpty && !iAcked)
            Expanded(child: BrandButton(label: tr('Gesehen'), icon: Icons.thumb_up_rounded, height: 50, onPressed: onAck))
          else
            const Spacer(),
          if (c.travelerPhone.isNotEmpty) ...[
            const SizedBox(width: 8),
            _RoundAction(icon: Icons.call_rounded, tip: tr('{name} anrufen', {'name': c.traveler}), onTap: () => callNumber(c.travelerPhone)),
          ],
          if (c.link != null && c.link!.isNotEmpty) ...[
            const SizedBox(width: 8),
            _RoundAction(icon: Icons.route_rounded, tip: tr('Tour'), onTap: () => launchUrl(Uri.parse(c.link!), mode: LaunchMode.externalApplication)),
          ],
          if (c.mapUrl != null || c.locAt != null) ...[
            const SizedBox(width: 8),
            _RoundAction(icon: Icons.map_rounded, tip: tr('Karte'), onTap: () => openTripMap(context, c)),
          ],
          // Teilen: fertiger Text für WhatsApp, Signal, SMS … (z. B. an jemanden ohne App)
          const SizedBox(width: 8),
          _RoundAction(icon: Icons.share_rounded, tip: tr('Teilen (WhatsApp, Signal …)'), onTap: () => shareTrip(c, myId: myId)),
        ]),
        if (c.withMe(myId) && onFinish != null) ...[
          const SizedBox(height: 12),
          BrandButton(label: c.finishLabel, icon: c.roundTrip ? Icons.home_rounded : Icons.where_to_vote_rounded, height: 50, onPressed: onFinish),
          const SizedBox(height: 8),
          OutlinedButton.icon(icon: const Icon(Icons.more_time_rounded), label: Text(tr('Verlängern')), onPressed: onExtend),
        ],
        if (c.isAlarm)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    content: Text(tr('Ist {name} wohlauf? Dann wird der Alarm beendet.', {'name': c.traveler})),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Nein'))),
                      FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Ja, alles ok'))),
                    ],
                  ),
                );
                if (ok == true) onClose();
              },
              child: Text(tr('Alles ok, beenden')),
            ),
          ),
      ]),
    );
  }
}

/// Leiste „Standort wird live geteilt ●“ (pulsiert) bzw. „Standort wird nicht geteilt“.
class _LocShareBar extends StatelessWidget {
  final Checkin checkin;
  final VoidCallback onTap;
  const _LocShareBar({required this.checkin, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = checkin;
    final off = c.locEvery < 0;
    final planned = c.isPlanned;
    final color = off ? p.muted : p.brand;
    final text = off
        ? tr('Standort wird nicht geteilt')
        : planned
            ? tr('Standort wird ab dem Start geteilt ({m})', {'m': locModeLabel(c.locEvery)})
            : c.locEvery == 0
                ? tr('Dein Standort wird live geteilt')
                : tr('Dein Standort wird alle {n} Min. geteilt', {'n': c.locEvery});
    return Material(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            Icon(off ? Icons.location_off_rounded : Icons.my_location_rounded, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 14))),
            if (!off && !planned) ...[PulseDot(color: color, size: 8), const SizedBox(width: 8)],
            Text(tr('Ändern'), style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Meta({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final m = Pal.of(context).muted;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 16, color: m),
      const SizedBox(width: 5),
      Flexible(child: Text(text, style: TextStyle(fontSize: 13.5, color: m, fontWeight: FontWeight.w500))),
    ]);
  }
}

class _RoundAction extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  const _RoundAction({required this.icon, required this.tip, required this.onTap});

  @override
  Widget build(BuildContext context) => Pressable(
        child: IconButton.filledTonal(
          tooltip: tip,
          style: IconButton.styleFrom(minimumSize: const Size(50, 50)),
          onPressed: onTap,
          icon: Icon(icon),
        ),
      );
}

String _mmss(DateTime t) {
  final d = t.difference(DateTime.now());
  if (d.isNegative) return '0:00';
  return '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

/// Die eigene Meldung: Ring mit Restzeit, zurück, verlängern (mit Grund), abbrechen (mit Grund).
class _MyTripCard extends StatefulWidget {
  final Checkin checkin;
  final VoidCallback onFinish;
  final VoidCallback onExtend;
  final VoidCallback onCancel;
  final VoidCallback onLocMode;
  final VoidCallback onNudge;
  const _MyTripCard({
    required this.checkin,
    required this.onFinish,
    required this.onExtend,
    required this.onCancel,
    required this.onLocMode,
    required this.onNudge,
  });

  @override
  State<_MyTripCard> createState() => _MyTripCardState();
}

class _MyTripCardState extends State<_MyTripCard> {
  VisibleTimer? _t;

  @override
  void initState() {
    super.initState();
    _t = VisibleTimer(const Duration(seconds: 20), () {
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
    final p = Pal.of(context);
    final a = c.act;
    final t = DateFormat.Hm(I18n.locale);
    final tone = _tone(context, c);
    final acked = c.acks.map((x) => x.name).join(', ');
    final pending = Outbox.pendingFor(c.id);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          CountdownRing(
            value: _progress(c),
            color: tone,
            size: 96,
            center: Column(mainAxisSize: MainAxisSize.min, children: [
              c.isPlanned
                  ? Text(t.format(c.startedAt), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))
                  : RollingText(_leftShort(c), falling: true, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: tone, letterSpacing: -.5)),
              Text(c.isPlanned ? tr('Start') : _leftUnit(c), style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
            ]),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Pill(c.isAlarm ? tr('Zeit ist um') : (c.isPlanned ? tr('geplant') : tr('unterwegs')), color: tone, icon: c.isAlarm ? Icons.alarm_rounded : null),
              const SizedBox(height: 8),
              Text('${a.emoji}  ${c.title.isNotEmpty ? c.title : a.label}',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -.3, height: 1.2)),
              const SizedBox(height: 4),
              Text(c.isAlarm ? tr('Bitte melde dich zurück.') : tripWindowText(c, t.format), style: TextStyle(color: p.muted, fontSize: 14)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 14, runSpacing: 4, children: [
          _Meta(icon: acked.isNotEmpty ? Icons.done_all_rounded : Icons.visibility_off_outlined, text: acked.isNotEmpty ? tr('Gesehen von {who}', {'who': acked}) : tr('Noch nicht gesehen')),
          if (c.networks.isNotEmpty) _Meta(icon: Icons.groups_rounded, text: c.networks.join(', ')),
          if (c.companions.isNotEmpty) _Meta(icon: Icons.hiking_rounded, text: tr('Mit dabei: {who}', {'who': c.companions.map((x) => x.$2).join(', ')})),
          if (FallDetector.running.value) _Meta(icon: Icons.personal_injury_rounded, text: tr('Sturzerkennung an')),
        ]),
        if (c.acks.isEmpty && c.status == 'active' && !c.isPlanned) ...[
          const SizedBox(height: 12),
          NudgeBox(checkin: c, onNudge: widget.onNudge),
        ],
        const SizedBox(height: 12),
        // Deutlich sichtbar, ob und wie der Standort gerade geteilt wird; antippen zum Ändern
        _LocShareBar(checkin: c, onTap: widget.onLocMode),
        // So sieht dein Netzwerk deinen Weg
        if (c.locAt != null && c.locEvery >= 0 && !c.isPlanned) ...[
          const SizedBox(height: 10),
          TripMapPreview(checkin: c, height: 150),
        ],
        const SizedBox(height: 16),
        if (pending != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFB26A00).withValues(alpha: .14), borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              const Icon(Icons.cloud_upload_rounded, color: Color(0xFFB26A00)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(tr('„{what}“ um {t} gespeichert. Wird gesendet, sobald wieder Netz da ist.', {'what': pending.label, 't': t.format(pending.at)}),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
          const SizedBox(height: 10),
        ],
        BrandButton(label: c.finishLabel, icon: c.roundTrip ? Icons.home_rounded : Icons.where_to_vote_rounded, onPressed: widget.onFinish),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.more_time_rounded), label: Text(tr('Verlängern')), onPressed: widget.onExtend)),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.close_rounded), label: Text(tr('Abbrechen')), onPressed: widget.onCancel)),
        ]),
        const SizedBox(height: 4),
        // Teilen: „Ich bin unterwegs …“ per WhatsApp, Signal, SMS an wen man will (kostenlos, über das Teilen-Menü)
        TextButton.icon(
          icon: const Icon(Icons.share_rounded),
          label: Text(tr('Teilen (WhatsApp, Signal …)')),
          onPressed: () => shareTrip(c, own: true),
        ),
      ]),
    );
  }
}

/// Eigene Tour, noch niemand hat „Gesehen“ getippt: Knopf „Nochmal erinnern“ (die anderen bekommen eine Meldung mit Ton).
/// Erst 3 Minuten nach dem Melden, danach höchstens alle 5 Minuten (der Server gibt den Zeitpunkt vor).
class NudgeBox extends StatelessWidget {
  final Checkin checkin;
  final VoidCallback onNudge;
  final bool big;
  const NudgeBox({super.key, required this.checkin, required this.onNudge, this.big = false});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final at = checkin.nudgeAt;
    final ready = at == null || !DateTime.now().isBefore(at);
    final hm = DateFormat.Hm(I18n.locale);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: p.warnSoft, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.visibility_off_rounded, color: p.warn, size: big ? 28 : 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(tr('Noch hat niemand bestätigt.'),
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: big ? 20 : 15)),
          ),
        ]),
        const SizedBox(height: 10),
        // Mindesthöhe statt fester Höhe: in der großen Schrift (einfache App) bricht der Text sonst abgeschnitten um
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: big ? 64 : 48),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: p.warn,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10)),
            icon: Icon(Icons.notifications_active_rounded, size: big ? 28 : 22),
            label: Text(ready ? tr('Nochmal erinnern') : tr('Nochmal erinnern ab {t}', {'t': hm.format(at)}),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: big ? 21 : 16, fontWeight: FontWeight.w700, height: 1.15)),
            onPressed: ready ? onNudge : null,
          ),
        ),
        const SizedBox(height: 6),
        Text(tr('Alle, die noch nicht bestätigt haben, bekommen eine Meldung mit Ton, auch bei Lautlos.'),
            style: TextStyle(color: p.muted, fontSize: big ? 16 : 13, height: 1.3)),
      ]),
    );
  }
}

/// Aus einer Meldung („Anna ist unterwegs“, „Bitte bestätigen“, Alarm) geöffnet: genau diese Tour mit
/// „Gesehen“ bzw. „Ich kümmere mich“ ganz oben, ohne erst suchen zu müssen.
class TripConfirmScreen extends StatefulWidget {
  final String checkinId;
  const TripConfirmScreen({super.key, required this.checkinId});

  @override
  State<TripConfirmScreen> createState() => _TripConfirmScreenState();
}

class _TripConfirmScreenState extends State<TripConfirmScreen> {
  final api = Api.instance;
  AppState? _s;
  String? _error;
  bool _loading = true;
  bool _justAcked = false;

  @override
  void initState() {
    super.initState();
    _s = api.last;
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final s = await api.state();
      if (!mounted) return;
      // Doch die eigene Tour (z. B. „Zeit ist um“): dort sind „Bin zurück“ und „Verlängern“
      if (s.checkin?.id == widget.checkinId) return _toOverview();
      setState(() => _s = s);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _do(Future<AppState> Function() f, {bool ack = false}) async {
    try {
      final s = await f();
      if (mounted) {
        setState(() {
          _s = s;
          _justAcked = ack;
        });
      }
    } on QueuedOffline {
      if (mounted) {
        showQueuedSnack(context);
        setState(() => _justAcked = ack);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  void _toOverview() {
    homeTab.value = 0;
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final p = Pal.of(context);
    final c = s?.open.where((x) => x.id == widget.checkinId).firstOrNull;
    final iAcked = c != null && c.acks.any((x) => x.id == s!.myId);
    final String head;
    final String sub;
    if (c == null) {
      head = _loading ? tr('Einen Moment …') : tr('Schon erledigt');
      sub = _loading ? '' : tr('Diese Meldung ist schon beendet. In der Übersicht siehst du alles, was gerade los ist.');
    } else if (c.isAlarm) {
      head = c.status == 'sos' ? tr('{name} braucht Hilfe!', {'name': c.traveler}) : tr('{name} hat sich nicht gemeldet', {'name': c.traveler});
      sub = c.handledBy != null
          ? tr('{name} kümmert sich schon.', {'name': c.handledBy})
          : tr('Bitte anrufen und „Ich kümmere mich“ tippen, damit die anderen Bescheid wissen.');
    } else if (_justAcked || iAcked) {
      head = tr('Danke!');
      sub = tr('{name} sieht jetzt, dass du es gesehen hast.', {'name': c.traveler});
    } else if (c.acks.isNotEmpty) {
      head = tr('{name} ist unterwegs', {'name': c.traveler});
      sub = tr('Schon bestätigt von {who}. Du musst nichts mehr tun.', {'who': c.acks.map((x) => x.name).join(', ')});
    } else {
      head = tr('{name} ist unterwegs', {'name': c.traveler});
      sub = tr('Bitte tippe auf „Gesehen“, damit {name} weiß, dass es jemand bemerkt hat.', {'name': c.traveler});
    }
    final done = c != null && !c.isAlarm && (_justAcked || iAcked || c.acks.isNotEmpty);
    return Scaffold(
      appBar: AppBar(title: Text(c != null && c.isAlarm ? tr('Alarm') : tr('Bitte bestätigen')), actions: const [HelpButton()]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            const OfflineBanner(),
            Row(children: [
              Icon(
                  c == null
                      ? Icons.check_circle_rounded
                      : c.isAlarm
                          ? Icons.warning_rounded
                          : (done ? Icons.check_circle_rounded : Icons.hiking_rounded),
                  size: 34,
                  color: c != null && c.isAlarm ? p.danger : p.brand),
              const SizedBox(width: 12),
              Expanded(child: Text(head, style: Theme.of(context).textTheme.headlineSmall)),
            ]),
            if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6, bottom: 8), child: Text(sub, style: TextStyle(color: p.muted, fontSize: 16))),
            if (_error != null && c == null) Text(_error!, style: TextStyle(color: p.danger)),
            if (c != null) ...[
              const SizedBox(height: 6),
              _OpenCard(
                checkin: c,
                myId: s!.myId,
                onAck: () => _do(() => api.ack(c.id), ack: true),
                onCare: () => _do(() => api.care(c.id)),
                onClose: () => _do(() => api.close(c.id)),
              ),
            ],
            if (c == null || done) ...[
              const SizedBox(height: 18),
              BrandButton(label: tr('Zur Übersicht'), icon: Icons.home_rounded, height: 56, onPressed: _toOverview),
            ],
          ],
        ),
      ),
    );
  }
}
