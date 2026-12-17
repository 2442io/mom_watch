import 'package:flutter/material.dart';

import '../services/i18n.dart';
import '../services/loud_alarm.dart';
import '../services/notification_service.dart';
import 'help_screen.dart';
import 'palette.dart';
import 'ui.dart';

/// Einstellungen › Lauter Alarm: prüft Schritt für Schritt, ob ein Alarm auch bei Lautlos laut klingelt,
/// und öffnet für jeden offenen Punkt direkt die passende Android-Einstellung.
class LoudAlarmScreen extends StatefulWidget {
  const LoudAlarmScreen({super.key});

  @override
  State<LoudAlarmScreen> createState() => _LoudAlarmScreenState();
}

class _LoudAlarmScreenState extends State<LoudAlarmScreen> with WidgetsBindingObserver {
  AlarmSetup? _s;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Zurück aus den Android-Einstellungen: neu prüfen
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    var s = await AlarmSetup.check();
    // Freigabe „Nicht stören“ frisch erteilt: Kanal neu anlegen, damit Android sie übernimmt
    if (s != null && s.dndAccess && !s.channelBypassDnd && AlarmSetup.debugOverride == null) {
      try {
        await refreshAlarmChannel();
        s = await AlarmSetup.check();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _s = s;
      _loaded = true;
    });
    loudAlarmState.value = s;
  }

  Future<void> _louder() async {
    await AlarmSetup.ensureVolume(1);
    await _load();
  }

  Future<void> _test() async {
    await showLocal(
        id: 4242,
        title: tr('🔔 Test-Alarm'),
        body: tr('So klingt ein Alarm. Antippen zum Beenden.'),
        alarm: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final s = _s;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Lauter Alarm')), actions: const [HelpButton()]),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : s == null
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(tr('Lauter Alarm trotz Lautlos geht nur in der Android-App. Auf dem iPhone (ntfy) klingelt ein Alarm nur, wenn das Handy nicht stumm ist.')),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                    _Hero(s: s),
                    const SizedBox(height: 6),
                    _Step(
                      ok: s.notifications,
                      icon: Icons.notifications_active_rounded,
                      title: tr('Benachrichtigungen erlaubt'),
                      text: tr('Ohne sie kommt gar kein Alarm an.'),
                      action: tr('Erlauben'),
                      onFix: () async {
                        await requestAndroidPermissions(mama: false);
                        if (!(await AlarmSetup.check())!.notifications) await AlarmSetup.openSettings('notifications');
                        _load();
                      },
                      onOpen: () => AlarmSetup.openSettings('notifications'),
                      okHint: tr('Benachrichtigungen von Mom Watch in Android'),
                    ),
                    _Step(
                      ok: s.channelLoud,
                      icon: Icons.campaign_rounded,
                      title: tr('Alarm-Meldungen eingeschaltet'),
                      text: tr('Die Meldungsart „Alarm“ muss eingeschaltet sein und als Pop-up erscheinen. Den Ton spielt die App selbst wie ein Wecker, er klingt auch bei Lautlos.'),
                      action: tr('Öffnen'),
                      onFix: () => AlarmSetup.openSettings('channel'),
                      okHint: tr('Meldungsart „Alarm“ in Android'),
                    ),
                    _Step(
                      ok: s.fullScreen,
                      icon: Icons.fullscreen_rounded,
                      title: tr('Vollbild-Alarm'),
                      text: tr('Der Alarm erscheint groß über dem Sperrbildschirm, wie ein Wecker.'),
                      action: tr('Erlauben'),
                      onFix: () => AlarmSetup.openSettings('fullScreen'),
                      okHint: tr('Vollbild-Meldungen in Android'),
                    ),
                    _VolumeStep(s: s, onLouder: _louder, onOpen: () => AlarmSetup.openSettings('sound')),
                    _Step(
                      ok: s.battery,
                      icon: Icons.battery_charging_full_rounded,
                      title: tr('Akku: nicht eingeschränkt'),
                      text: s.samsung
                          ? tr('Sonst legt Samsung die App schlafen und der Alarm kommt zu spät oder gar nicht. Im Fenster „Zulassen“ tippen.')
                          : tr('Sonst legt Android die App schlafen und der Alarm kommt zu spät oder gar nicht. Im Fenster „Zulassen“ tippen.'),
                      action: tr('Einstellen'),
                      onFix: () => AlarmSetup.openSettings('battery'),
                      // Schon erlaubt: das Freigabe-Fenster käme nicht mehr, daher die App-Info (dort „Akku“)
                      onOpen: () => AlarmSetup.openSettings('app'),
                      okHint: s.samsung ? tr('App-Info › Akku in Android') : tr('App-Info in Android, dort Akku'),
                    ),
                    _Step(
                      ok: s.dndOk,
                      optional: true,
                      icon: Icons.do_not_disturb_on_rounded,
                      title: tr('„Nicht stören“ überschreiben'),
                      text: !s.dndAccess
                          ? tr('Empfohlen. Dann klingelt der Alarm auch, wenn „Nicht stören“ an ist und dort Wecker ausgeschaltet sind. In der Liste „Mom Watch“ erlauben.')
                          : tr('Freigabe ist da. Jetzt noch bei der Meldungsart „Alarm“ den Schalter „Nicht stören ignorieren“ einschalten.'),
                      action: !s.dndAccess ? tr('Erlauben') : tr('Öffnen'),
                      onFix: () => AlarmSetup.openSettings(!s.dndAccess ? 'dnd' : 'channel'),
                      okHint: tr('Meldungsart „Alarm“ › Nicht stören ignorieren'),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(Icons.touch_app_rounded, size: 18, color: p.muted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tr('Die Haken zeigen, was Android erlaubt. Tippe auf eine Zeile, um die passende Android-Einstellung zu öffnen. Schaltest du dort etwas aus, klingelt der Alarm bei Lautlos vielleicht nicht mehr.'),
                            style: TextStyle(color: p.muted, fontSize: 13.5, height: 1.4),
                          ),
                        ),
                      ]),
                    ),
                    if (s.samsung)
                      SoftCard(
                        tint: p.warnSoft,
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(Icons.info_rounded, color: p.warn),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Text(
                            tr('Samsung: Zusätzlich unter Einstellungen › Akku › Hintergrundnutzungslimits prüfen, dass Mom Watch nicht bei „Apps im Standby“ oder „Apps im Tiefschlaf“ steht.'),
                            style: const TextStyle(height: 1.35),
                          )),
                        ]),
                      ),
                    const SizedBox(height: 14),
                    BrandButton(label: tr('Jetzt testen'), icon: Icons.notifications_active_rounded, onPressed: _test),
                    const SizedBox(height: 10),
                    Text(
                      s.silent || s.vibrate
                          ? tr('Dein Handy steht gerade auf {m}. Genau richtig zum Testen: Der Test-Alarm muss trotzdem laut klingeln.',
                              {'m': s.silent ? tr('Lautlos') : tr('Vibrieren')})
                          : tr('Tipp: Handy auf Lautlos stellen und dann testen. Der Test-Alarm muss trotzdem laut klingeln.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.muted, height: 1.35),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      tr('Gilt für Alarme: Zeit abgelaufen, Notruf, keine Rückmeldung, täglicher Check-in fällig. Normale Meldungen bleiben leise, wenn das Handy lautlos ist. Bei einem Alarm stellt die App die Wecker-Lautstärke selbst auf laut. Auf dem iPhone (ntfy) geht das leider nicht.'),
                      style: TextStyle(color: p.muted, fontSize: 13.5, height: 1.4),
                    ),
                  ]),
                ),
    );
  }
}

class _Hero extends StatelessWidget {
  final AlarmSetup s;
  const _Hero({required this.s});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final ready = s.ready;
    final open = [s.notifications, s.fullScreen, s.battery, s.channelLoud, s.volumeOk].where((b) => !b).length;
    return SoftCard(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: ready ? [p.ok, p.brand2] : [const Color(0xFFF59E0B), const Color(0xFFEA580C)],
      ),
      child: Row(children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .22), shape: BoxShape.circle),
          child: Icon(ready ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: Colors.white, size: 30),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              ready ? tr('Alarm klingelt laut – auch bei Lautlos') : (open == 1 ? tr('Noch 1 Schritt bis zum lauten Alarm') : tr('Noch {n} Schritte bis zum lauten Alarm', {'n': '$open'})),
              style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700, height: 1.2),
            ),
            const SizedBox(height: 4),
            Text(
              ready
                  ? (s.dndOk ? tr('Auch „Nicht stören“ wird überschrieben.') : tr('Empfohlen: noch „Nicht stören“ überschreiben.'))
                  : tr('Tippe bei jedem orangen Punkt auf den Knopf.'),
              style: TextStyle(color: Colors.white.withValues(alpha: .92), height: 1.3),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  final bool ok;
  final bool optional;
  final IconData icon;
  final String title, text, action;
  final VoidCallback onFix;

  /// Bei grünem Haken: öffnet die Android-Einstellung zum Nachsehen oder Ändern (sonst wie [onFix]).
  final VoidCallback? onOpen;

  /// Kurzer Hinweis bei grünem Haken, wo das in Android steht.
  final String? okHint;
  const _Step({required this.ok, this.optional = false, required this.icon, required this.title, required this.text, required this.action, required this.onFix, this.onOpen, this.okHint});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = ok ? p.ok : (optional ? p.muted : p.warn);
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      onTap: ok ? (onOpen ?? onFix) : onFix,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Dot(ok: ok, icon: icon, color: c),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
              if (optional && !ok) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(10)),
                  child: Text(tr('empfohlen'), style: TextStyle(fontSize: 12, color: p.muted)),
                ),
              ],
            ]),
            if (ok && okHint != null) ...[
              const SizedBox(height: 2),
              Text(okHint!, style: TextStyle(color: p.muted, fontSize: 13.5, height: 1.3)),
            ],
            if (!ok) ...[
              const SizedBox(height: 4),
              Text(text, style: TextStyle(color: p.muted, height: 1.35)),
              const SizedBox(height: 10),
              FilledButton.tonal(onPressed: onFix, child: Text(action)),
            ],
          ]),
        ),
        if (ok) _OpenMark(),
      ]),
    );
  }
}

/// Runder Punkt links: grüner Haken oder das Symbol des offenen Schritts.
class _Dot extends StatelessWidget {
  final bool ok;
  final IconData icon;
  final Color color;
  const _Dot({required this.ok, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: color.withValues(alpha: .14), shape: BoxShape.circle),
        child: Icon(ok ? Icons.check_rounded : icon, color: color, size: 22),
      );
}

/// Kleiner Pfeil rechts: „öffnet die Android-Einstellung“.
class _OpenMark extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 6, top: 8),
        child: Icon(Icons.open_in_new_rounded, size: 20, color: Pal.of(context).muted),
      );
}

class _VolumeStep extends StatelessWidget {
  final AlarmSetup s;
  final VoidCallback onLouder;
  final VoidCallback onOpen;
  const _VolumeStep({required this.s, required this.onLouder, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final ok = s.volumeOk;
    final c = ok ? p.ok : p.warn;
    final pct = (s.volume * 100).round();
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      onTap: ok ? onOpen : onLouder,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Dot(ok: ok, icon: Icons.alarm_rounded, color: c),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Wecker-Lautstärke {n} %', {'n': '$pct'}), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: s.volume.clamp(0, 1), minHeight: 8, color: c, backgroundColor: p.line),
            ),
            if (!ok) ...[
              const SizedBox(height: 6),
              Text(tr('Der Alarm nutzt die Wecker-Lautstärke, nicht die Klingelton-Lautstärke.'), style: TextStyle(color: p.muted, height: 1.35)),
              const SizedBox(height: 10),
              FilledButton.tonal(onPressed: onLouder, child: Text(tr('Laut stellen'))),
            ],
          ]),
        ),
        if (ok) _OpenMark(),
      ]),
    );
  }
}

/// Zuletzt geprüfter Stand (für die Hinweiskarte auf der Übersicht).
final loudAlarmState = ValueNotifier<AlarmSetup?>(null);

/// Hinweis auf der Übersicht, solange ein nötiger Punkt fehlt. Verschwindet von selbst, wenn alles passt.
class LoudAlarmBanner extends StatefulWidget {
  final bool big;
  const LoudAlarmBanner({super.key, this.big = false});

  @override
  State<LoudAlarmBanner> createState() => _LoudAlarmBannerState();
}

class _LoudAlarmBannerState extends State<LoudAlarmBanner> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final s = await AlarmSetup.check();
    if (mounted) loudAlarmState.value = s;
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ValueListenableBuilder<AlarmSetup?>(
      valueListenable: loudAlarmState,
      builder: (context, s, _) {
        if (s == null || s.ready) return const SizedBox.shrink();
        return SoftCard(
          tint: p.warnSoft,
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const LoudAlarmScreen()));
            _check();
          },
          child: Row(children: [
            Icon(Icons.volume_off_rounded, color: p.warn, size: widget.big ? 36 : 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Alarm noch nicht laut eingerichtet'),
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: widget.big ? 20 : 16)),
                const SizedBox(height: 2),
                Text(tr('Damit er auch bei Lautlos klingelt. Jetzt einrichten'),
                    style: TextStyle(color: p.muted, fontSize: widget.big ? 17 : 14)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: p.muted),
          ]),
        );
      },
    );
  }
}
