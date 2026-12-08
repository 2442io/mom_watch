import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/models.dart';
import 'emergency_screen.dart';
import 'trip_new_screen.dart';
import 'networks_screen.dart';
import 'trip_progress.dart';
import 'motion.dart';
import 'palette.dart';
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
  Timer? _poll;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _s = api.last;
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
    // Countdown bis zum Alarm ans Netzwerk sekundengenau anzeigen
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && (_s?.open.any((c) => c.status == 'due') ?? false)) setState(() {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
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

  Future<void> _refresh() async {
    try {
      final s = await api.state();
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

  Future<void> _do(Future<AppState> Function() f) async {
    try {
      final s = await f();
      if (mounted) setState(() => _s = s);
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
    final r = await askReason(context, extend: true);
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

  Future<void> _finish(Checkin c) async {
    await cancelLocalReminders(c.id);
    await _do(() => api.finish(c.id));
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      floatingActionButton: s == null || s.checkin != null || s.networks.isEmpty
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.hiking_rounded),
              label: Text(tr('Ich bin unterwegs')),
              onPressed: () => _newTrip(s),
            ),
      appBar: AppBar(
        title: Text(s == null || s.myName.isEmpty ? 'Mom Watch' : tr('Hallo {name}', {'name': s.myName.split(' ').first})),
      ),
      body: s == null
          ? Center(
              child: _error != null
                  ? Text(_error!)
                  : const CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (_error != null)
                    Card(
                        color: Pal.of(context).warnSoft,
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text('⚠️ $_error'))),
                  UpdateBanner(update: s.update),
                  if (!s.push)
                    Card(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                            tr('Push ist am Server noch nicht eingerichtet. Meldungen kommen bis dahin über ntfy.')),
                      ),
                    ),
                  for (final inv in s.invites)
                    Card(
                      color: Pal.of(context).okSoft,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(inv.by.isEmpty ? tr('Einladung') : tr('Einladung von {by}', {'by': inv.by}),
                              style: const TextStyle(fontSize: 13)),
                          const SizedBox(height: 4),
                          Text(tr('„{n}“ beitreten?', {'n': inv.network}),
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(tr('Du siehst dann, wenn jemand aus diesem Netzwerk unterwegs ist, und bekommst einen Alarm, wenn sich jemand nicht rechtzeitig zurückmeldet.')),
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(
                              child: FilledButton.icon(
                                icon: const Icon(Icons.check_rounded),
                                label: Text(tr('Beitreten')),
                                onPressed: () => _answerInvite(inv, true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () => _answerInvite(inv, false),
                              child: Text(tr('Ablehnen')),
                            ),
                          ]),
                        ]),
                      ),
                    ),
                  if (s.networks.isEmpty && s.invites.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(tr('Du bist noch in keinem Netzwerk. Leg eins an, z. B. „Familie“, oder nimm eine Einladung an.')),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            icon: const Icon(Icons.group_add_rounded),
                            label: Text(tr('Netzwerk anlegen')),
                            onPressed: _openNetworks,
                          ),
                          const SizedBox(height: 8),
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
                  if (s.checkin != null)
                    _MyTripCard(
                      checkin: s.checkin!,
                      onFinish: () => _finish(s.checkin!),
                      onExtend: () => _extend(s.checkin!),
                      onCancel: () => _cancel(s.checkin!),
                    ),
                  if (s.open.isEmpty)
                    Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(tr('✅ Aus deinen Netzwerken ist gerade niemand unterwegs.'),
                            style: TextStyle(fontSize: 18)),
                      ),
                    ),
                  for (final c in s.open)
                    _OpenCard(
                      checkin: c,
                      myId: s.myId,
                      onAck: () => _do(() => api.ack(c.id)),
                      onCare: () => _do(() => api.care(c.id)),
                      onClose: () => _do(() => api.close(c.id)),
                    ),
                  if (s.recent.isNotEmpty) ...[
                    Padding(
                      padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
                      child: Text(tr('Verlauf'),
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                    for (final c in s.recent) _HistoryTile(checkin: c),
                  ],
                ],
              ),
            ),
    );
  }
}

class _OpenCard extends StatelessWidget {
  final Checkin checkin;
  final String myId;
  final VoidCallback onAck;
  final VoidCallback onCare;
  final VoidCallback onClose;
  const _OpenCard({
    required this.checkin,
    required this.myId,
    required this.onAck,
    required this.onCare,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final c = checkin;
    final a = activityByKey(c.activity);
    final t = DateFormat.Hm(I18n.locale);
    final left = c.deadline.difference(DateTime.now()).inMinutes;
    final iAcked = c.acks.any((x) => x.id == myId);

    final (Color color, String status) = switch (c.status) {
      'sos' => (Pal.of(context).dangerSoft, tr('🆘 HILFE: {r}', {'r': c.sosReason ?? tr('Notfall')})),
      'escalated' => (Pal.of(context).dangerSoft, tr('🚨 Keine Rückmeldung seit {t}!', {'t': t.format(c.deadline)})),
      'due' => (Pal.of(context).warnSoft, tr('⏰ Zeit um – Alarm ans Netzwerk in {t}', {'t': _mmss(c.escalateAt)})),
      _ => (
          Pal.of(context).okSoft,
          left >= 0
              ? tr('Zurück bis ca. {t} (noch {m} Min.)', {'t': t.format(c.deadline), 'm': left})
              : tr('Zeit gerade abgelaufen')
        ),
    };
    final acked = c.acks.map((x) => x.name).join(', ');

    return Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${a.emoji} ${c.traveler}',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            Text(c.title.isNotEmpty ? c.title : a.label, style: const TextStyle(fontSize: 17)),
            if (c.note != null && c.note!.isNotEmpty) Text('„${c.note}“'),
            const SizedBox(height: 10),
            TripProgress(checkin: c),
            const SizedBox(height: 6),
            if (c.status == 'due')
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(tr('⏰ Zeit um – Alarm ans Netzwerk in '), style: TextStyle(fontSize: 18)),
                RollingText(_mmss(c.escalateAt),
                    falling: true, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ])
            else
              Text(status, style: const TextStyle(fontSize: 18)),
            Text(tr('Los um {t}', {'t': t.format(c.startedAt)}) +
                (c.extensions > 0 ? tr(' · {n}× verlängert', {'n': c.extensions}) : '')),
            Text(acked.isNotEmpty ? tr('Gesehen: {who}', {'who': acked}) : tr('Noch nicht gesehen')),
            if (c.networks.isNotEmpty) Text(tr('Netzwerk: {n}', {'n': c.networks.join(', ')})),
            if (c.handledBy != null)
              Text(tr('👉 {name} kümmert sich', {'name': c.handledBy}),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            if (c.locAt != null) Text(tr('Standort von {t}', {'t': t.format(c.locAt!)})),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (c.acks.isEmpty && !iAcked)
                FilledButton.icon(
                    icon: const Icon(Icons.thumb_up_rounded),
                    label: Text(tr('Gesehen')),
                    onPressed: onAck),
              if (c.isAlarm && c.handledBy == null)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Pal.of(context).danger, foregroundColor: Colors.white),
                  icon: const Icon(Icons.directions_run_rounded),
                  label: Text(tr('Ich kümmere mich')),
                  onPressed: onCare,
                ),
              if (c.travelerPhone.isNotEmpty)
                OutlinedButton.icon(
                  icon: const Icon(Icons.call_rounded),
                  label: Text(tr('{name} anrufen', {'name': c.traveler})),
                  onPressed: () => callNumber(c.travelerPhone),
                ),
              if (c.link != null && c.link!.isNotEmpty)
                OutlinedButton.icon(
                  icon: const Icon(Icons.route_rounded),
                  label: Text(tr('Tour')),
                  onPressed: () => launchUrl(Uri.parse(c.link!),
                      mode: LaunchMode.externalApplication),
                ),
              if (c.mapUrl != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.map_rounded),
                  label: Text(tr('Karte')),
                  onPressed: () => launchUrl(Uri.parse(c.mapUrl!),
                      mode: LaunchMode.externalApplication),
                ),
              if (c.isAlarm)
                TextButton(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        content: Text(
                            tr('Ist {name} wohlauf? Dann wird der Alarm beendet.', {'name': c.traveler})),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(d, false),
                              child: Text(tr('Nein'))),
                          FilledButton(
                              onPressed: () => Navigator.pop(d, true),
                              child: Text(tr('Ja, alles ok'))),
                        ],
                      ),
                    );
                    if (ok == true) onClose();
                  },
                  child: Text(tr('Alles ok, beenden')),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

String _mmss(DateTime t) {
  final d = t.difference(DateTime.now());
  if (d.isNegative) return '0:00';
  return '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

/// Die eigene Meldung: zurück, verlängern (mit Grund), abbrechen (mit Grund).
class _MyTripCard extends StatelessWidget {
  final Checkin checkin;
  final VoidCallback onFinish;
  final VoidCallback onExtend;
  final VoidCallback onCancel;
  const _MyTripCard({
    required this.checkin,
    required this.onFinish,
    required this.onExtend,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final c = checkin;
    final a = activityByKey(c.activity);
    final t = DateFormat.Hm(I18n.locale);
    final left = c.deadline.difference(DateTime.now()).inMinutes;
    final soon = left <= 15;
    final acked = c.acks.map((x) => x.name).join(', ');
    return Card(
      color: c.isAlarm || soon ? Pal.of(context).warnSoft : Pal.of(context).okSoft,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.isPlanned ? '${a.emoji} ${tr('Du bist ab {t} unterwegs', {'t': t.format(c.startedAt)})}' : '${a.emoji} ${tr('Du bist unterwegs')}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          Text(c.title.isNotEmpty ? c.title : a.label, style: const TextStyle(fontSize: 17)),
          const SizedBox(height: 12),
          TripProgress(checkin: c),
          const SizedBox(height: 6),
          Text(c.isAlarm ? tr('Zeit ist um! Bitte melde dich zurück.') : tripWindowText(c, t.format)),
          Text(acked.isNotEmpty ? tr('Gesehen von {who}', {'who': acked}) : tr('Noch nicht gesehen')),
          if (c.networks.isNotEmpty) Text(tr('Netzwerk: {n}', {'n': c.networks.join(', ')})),
          const SizedBox(height: 12),
          Pressable(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              icon: const Icon(Icons.home_rounded),
              label: Text(tr('Bin zurück'), style: TextStyle(fontSize: 20)),
              onPressed: onFinish,
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: OutlinedButton.icon(
                    icon: const Icon(Icons.more_time_rounded),
                    label: Text(tr('Verlängern')),
                    onPressed: onExtend)),
            const SizedBox(width: 8),
            Expanded(
                child: OutlinedButton.icon(
                    icon: const Icon(Icons.close_rounded),
                    label: Text(tr('Abbrechen')),
                    onPressed: onCancel)),
          ]),
        ]),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final Checkin checkin;
  const _HistoryTile({required this.checkin});

  @override
  Widget build(BuildContext context) {
    final c = checkin;
    final a = activityByKey(c.activity);
    final d = DateFormat('E d.M. HH:mm', I18n.locale);
    final t = DateFormat.Hm(I18n.locale);
    return ListTile(
      dense: true,
      leading: Text(a.emoji, style: const TextStyle(fontSize: 24)),
      title: Text('${c.traveler}: ${c.title.isNotEmpty ? c.title : a.label}'),
      subtitle: Text('${d.format(c.startedAt)}'
          '${c.endedAt != null ? ' – ${t.format(c.endedAt!)}' : ''}'
          '${c.sosReason != null ? ' · SOS' : ''}'
          '${c.endKind == 'cancel' ? tr(' · abgebrochen') : ''}'),
    );
  }
}
