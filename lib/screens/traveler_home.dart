import 'dart:async';

import 'package:flutter/material.dart';

import 'palette.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/updater.dart';
import '../services/weather.dart';
import 'weather_card.dart';
import '../services/location_service.dart';
import 'trip_new_screen.dart' show pickDuration;
import '../services/models.dart';
import '../services/trip_share.dart';
import '../services/notification_service.dart';
import 'emergency_screen.dart';
import 'daily_board.dart';
import 'help_screen.dart';
import 'trip_progress.dart';
import 'settings_screen.dart';
import '../services/i18n.dart';
import '../services/outbox.dart';
import 'offline_banner.dart';
import '../services/visible_timer.dart';
import 'loud_alarm_screen.dart';
import 'child_home.dart' show NudgeBox;

/// Startseite für Mama: sehr groß, wenige Knöpfe.
class TravelerHome extends StatefulWidget {
  final VoidCallback onUnpair;
  const TravelerHome({super.key, required this.onUnpair});

  @override
  State<TravelerHome> createState() => _TravelerHomeState();
}

class _TravelerHomeState extends State<TravelerHome> with WidgetsBindingObserver {
  final api = Api.instance;
  AppState? _s;
  String? _error;
  VisibleTimer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _s = api.last;
    _refresh();
    _poll = VisibleTimer(const Duration(seconds: 20), _refresh, catchUp: false, onHidden: () => _refresh(hidden: true));
    // Standort während der Meldung: LiveLocation (über Api._state)
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      LiveLocation.nudge();
    }
  }

  /// [hidden]: Bildschirm aus, nur das Nötigste (siehe Api.backgroundTick).
  Future<void> _refresh({bool hidden = false}) async {
    if (!hidden) WeatherService.refresh();
    try {
      final s = hidden ? await api.backgroundTick() : await api.state();
      if (s != null) _apply(s);
      initPush();
    } on ApiException catch (e) {
      if (e.status == 401) {
        await api.unpair();
        widget.onUnpair();
        return;
      }
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Neuer Stand: lokalen Wecker passend stellen bzw. abstellen.
  void _apply(AppState s) {
    final old = _s?.checkin;
    final c = s.checkin;
    if (c == null) {
      if (old != null) cancelLocal(notificationIdFor(old.id));
    } else if (c.status == 'active') {
      scheduleLocalDueAlarm(c.id, c.deadline).catchError((Object e) => debugPrint('Wecker nicht gestellt: $e'));
    }
    if (mounted) {
      setState(() {
        _s = s;
        _error = null;
      });
    }
  }

  Future<void> _do(Future<AppState> Function() f) async {
    try {
      _apply(await f());
    } on QueuedOffline catch (q) {
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: const Color(0xFFB26A00),
          duration: const Duration(seconds: 8),
          content: Text(
              q.item.kind == 'sos'
                  ? tr('Kein Netz! Der Notruf wird gesendet, sobald wieder Netz da ist. Wenn möglich 112 anrufen, das geht oft auch ohne eigenes Netz.')
                  : tr('Kein Netz. Gespeichert – wird automatisch gesendet, sobald wieder Netz da ist.'),
              style: const TextStyle(fontSize: 18))));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('$e', style: const TextStyle(fontSize: 18))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final c = s?.checkin;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Hallo {name}', {'name': s?.myName ?? ''})),
        actions: [
          const HelpButton(),
          IconButton(
            icon: const Icon(Icons.settings_rounded),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => SettingsScreen(onUnpair: widget.onUnpair))),
          ),
        ],
      ),
      body: SafeArea(
        child: s == null
            ? Center(
                child: _error != null
                    ? Text(_error!, style: const TextStyle(fontSize: 20))
                    : const CircularProgressIndicator())
            : Column(children: [
                const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: OfflineBanner(big: true)),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: UpdateBanner(update: s.update)),
                const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: LoudAlarmBanner(big: true)),
                const Padding(padding: EdgeInsets.fromLTRB(16, 6, 16, 0), child: WeatherCard(big: true)),
                if (_error != null && Outbox.online.value)
                  Container(
                    width: double.infinity,
                    color: Pal.of(context).warnSoft,
                    padding: const EdgeInsets.all(8),
                    child: Text('⚠️ $_error', textAlign: TextAlign.center),
                  ),
                if (s.daily != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: DailyMamaCard(daily: s.daily!),
                  ),
                Expanded(
                  child: c == null
                      ? _ActivityPicker(onStart: (a, m) => _do(() async {
                            final st = await api.start(a, m);
                            return st;
                          }))
                      : _ActiveCheckin(
                          checkin: c,
                          onDone: () => _do(() async {
                            await cancelLocal(notificationIdFor(c.id));
                            return api.finish(c.id);
                          }),
                          onExtend: (m) => _do(() async {
                            await cancelLocal(notificationIdFor(c.id));
                            return api.extend(c.id, m);
                          }),
                          onNudge: () => _do(() => api.nudge(c.id)),
                        ),
                ),
              ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SizedBox(
            height: 72,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Pal.of(context).danger, foregroundColor: Colors.white),
              icon: const Icon(Icons.sos_rounded, size: 36),
              label: Text(tr('NOTRUF / HILFE'), style: TextStyle(fontSize: 26)),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => EmergencyScreen(
                        family: s?.family ?? [], onSos: (r) => _do(() => api.sos(r)))),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActivityPicker extends StatelessWidget {
  final void Function(String activity, int minutes) onStart;
  const _ActivityPicker({required this.onStart});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Wohin gehst du?'),
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.15,
              children: [
                for (final a in seniorActivities)
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20))),
                    onPressed: () async {
                      final m = await Navigator.push<int>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => _DurationPicker(activity: a)));
                      if (m != null) onStart(a.key, m);
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(a.emoji, style: const TextStyle(fontSize: 48, fontFamilyFallback: ['NotoColorEmoji'])),
                        const SizedBox(height: 6),
                        FittedBox(fit: BoxFit.scaleDown, child: Text(a.label, maxLines: 1, style: const TextStyle(fontSize: 24))),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DurationPicker extends StatelessWidget {
  final Activity activity;
  const _DurationPicker({required this.activity});

  static String label(int m) => m < 60
      ? tr('{m} Minuten', {'m': m})
      : m % 60 == 0
          ? (m == 60 ? tr('1 Stunde') : tr('{h} Stunden', {'h': m ~/ 60}))
          : tr('{h}½ Stunden', {'h': m ~/ 60});

  @override
  Widget build(BuildContext context) {
    const options = [15, 30, 60, 90, 120, 180];
    return Scaffold(
      appBar: AppBar(title: Text('${activity.emoji} ${activity.label}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(tr('Wie lange ungefähr?'),
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            for (final m in options)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: SizedBox(
                  height: 76,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, m),
                    child: Text(label(m), style: const TextStyle(fontSize: 28)),
                  ),
                ),
              ),
            // Dauer frei wählen
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: SizedBox(
                height: 76,
                child: OutlinedButton(
                  onPressed: () async {
                    final d = await pickDuration(context, const Duration(hours: 4));
                    if (d != null && context.mounted) Navigator.pop(context, d.inMinutes);
                  },
                  child: Text(tr('Andere Dauer …'), style: const TextStyle(fontSize: 26)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveCheckin extends StatelessWidget {
  final Checkin checkin;
  final VoidCallback onDone;
  final void Function(int minutes) onExtend;
  final VoidCallback onNudge;
  const _ActiveCheckin(
      {required this.checkin, required this.onDone, required this.onExtend, required this.onNudge});

  @override
  Widget build(BuildContext context) {
    final c = checkin;
    final a = c.act;
    final left = c.deadline.difference(DateTime.now()).inMinutes;
    final overdue = c.isAlarm || left < 0;
    final hm = DateFormat.Hm(I18n.locale);
    final acked = c.acks.map((x) => x.name).where((n) => n.isNotEmpty).toList();

    final headline = switch (c.status) {
      'sos' => tr('Hilfe wurde gerufen.\nDie Familie ist informiert.'),
      'escalated' => tr('Die Familie wurde alarmiert.\nBitte melde dich!'),
      _ when overdue => tr('Zeit ist um!\nIst alles in Ordnung?'),
      _ => '${a.emoji} ${a.label}\n${tr('zurück bis ca. {t}', {'t': hm.format(c.deadline)})}',
    };

    return Container(
      color: overdue ? Pal.of(context).dangerSoft : null,
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Text(headline,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: overdue ? Pal.of(context).danger : null)),
          if (!overdue)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: TripProgress(checkin: c, height: 16),
            ),
          if (!overdue)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr('noch ca. {m} Min.', {'m': left}),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22)),
            ),
          const SizedBox(height: 8),
          // Noch niemand hat gesehen: großer Kasten mit „Nochmal erinnern“ statt nur Text
          if (acked.isEmpty && c.status == 'active' && !overdue)
            NudgeBox(checkin: c, onNudge: onNudge, big: true)
          else
          Text(
            acked.isEmpty
                ? tr('Noch niemand hat es gesehen.')
                : tr('Gesehen von: {who} ✓', {'who': acked.join(', ')}),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18),
          ),
          if (c.handledBy != null)
            Text(tr('{name} kümmert sich.', {'name': c.handledBy}),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          SizedBox(
            height: 96,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Pal.of(context).brand),
              icon: const Icon(Icons.home_rounded, size: 40),
              label: Text(tr('Bin zurück'), style: TextStyle(fontSize: 32)),
              onPressed: onDone,
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            for (final m in [15, 30]) ...[
              if (m == 30) const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 80,
                  child: FilledButton.tonal(
                    onPressed: () => onExtend(m),
                    child: Text('+$m Min', style: const TextStyle(fontSize: 26)),
                  ),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 14),
          // Teilen: Mama kann z. B. der Nachbarin per WhatsApp schreiben, wohin sie geht
          SizedBox(
            height: 72,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.share_rounded, size: 30),
              label: Text(tr('Teilen'), style: const TextStyle(fontSize: 24)),
              onPressed: () => shareTrip(c, own: true),
            ),
          ),
        ],
      ),
    );
  }
}
