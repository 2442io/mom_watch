import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/notification_service.dart';
import '../services/updater.dart';
import '../services/whats_new.dart';
import '../services/weather.dart';
import '../services/fall_detector.dart';
import 'admin_screen.dart';
import 'help_screen.dart';
import 'log_screen.dart';
import 'daily_settings_screen.dart';
import 'stats_screen.dart';
import 'steps_screen.dart';
import 'safe_zones_screen.dart';
import 'loud_alarm_screen.dart';
import '../services/loud_alarm.dart';
import '../services/i18n.dart';
import '../services/models.dart';
import 'palette.dart';
import 'ui.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback onUnpair;
  const SettingsScreen({super.key, required this.onUnpair});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  VoidCallback get onUnpair => widget.onUnpair;

  Future<void> _test(BuildContext context, {required bool alarm}) async {
    try {
      final msg = await Api.instance.sendTest(alarm: alarm);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _editProfile(BuildContext context) async {
    final s = Api.instance.last;
    final name = TextEditingController(text: s?.myName ?? '');
    final phone = TextEditingController(text: s?.myPhone ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Dein Profil')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: InputDecoration(labelText: tr('Name'))),
          TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                  labelText: tr('Telefonnummer'), hintText: '+43 …', helperText: tr('Für den „Anrufen“-Knopf im Alarm'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Speichern'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.instance.saveProfile(name.text.trim(), phone.text.trim());
      if (mounted) setState(() {});
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// Eine Gruppe: Überschrift und Karte mit Zeilen, getrennt durch feine Linien.
  Widget _group(BuildContext context, String title, List<Widget> rows, {List<Widget> tail = const []}) {
    final shown = rows.whereType<Widget>().toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(title),
      SoftCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 56, endIndent: 16, color: Pal.of(context).line),
            shown[i],
          ],
          ...tail,
        ]),
      ),
    ]);
  }

  Widget _link(BuildContext context, IconData icon, String title, Widget page, {String? subtitle}) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppState?>(
        // neu zeichnen, sobald der Server antwortet (z. B. Admin-Rechte, Push-Stand)
        valueListenable: appState,
        builder: (context, _, __) => _build(context),
      );

  Widget _build(BuildContext context) {
    final api = Api.instance;
    final st = api.last;
    final mama = api.role == 'mama';
    final admin = st?.isAdmin ?? false;
    final push = !(st?.push ?? false)
        ? tr('Kommt über ntfy (Push ist am Server nicht eingerichtet)')
        : pushAvailable
            ? tr('Push aktiv')
            : tr('Push noch nicht bereit. Ein Admin muss ihn am Server fertig einrichten.');
    return Scaffold(
      appBar: AppBar(title: Text(tr('Einstellungen')), actions: const [HelpButton()]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          // Admin zuerst und gut sichtbar: alles, was den ganzen Server betrifft
          if (admin) ...[
            const SizedBox(height: 8),
            SoftCard(
              tint: Theme.of(context).colorScheme.primaryContainer,
              padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminScreen())),
              child: Row(children: [
                Icon(Icons.admin_panel_settings_rounded, size: 30, color: Theme.of(context).colorScheme.onPrimaryContainer),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('Admin'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onPrimaryContainer)),
                    const SizedBox(height: 2),
                    Text(tr('Server, Admins, Push, App-Updates, Webseite, Fragen'),
                        style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onPrimaryContainer)),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: Theme.of(context).colorScheme.onPrimaryContainer),
              ]),
            ),
          ],
          if (!mama)
            _group(context, tr('Du'), [
              ListTile(
                leading: const Icon(Icons.person_rounded),
                title: Text(st?.myName ?? ''),
                subtitle: Text((st?.myPhone ?? '').isEmpty
                    ? tr('Keine Telefonnummer – andere können dich im Notfall nicht anrufen')
                    : st!.myPhone),
                trailing: const Icon(Icons.edit_rounded),
                onTap: () => _editProfile(context),
              ),
              _link(context, Icons.today_rounded, tr('Täglicher Check-in'), const DailySettingsScreen(),
                  subtitle: tr('Zeiten für Grün/Gelb/Rot einstellen')),
              _link(context, Icons.insights_rounded, tr('Statistik'), const StatsScreen()),
              _link(context, Icons.directions_walk_rounded, tr('Schritte'), const StepsScreen(),
                  subtitle: tr('Pro Tag, Woche, Monat, Jahr – du und dein Netzwerk')),
            ]),
          _group(context, tr('Alarme auf diesem Handy'), [
            if (AlarmSetup.supported)
              ValueListenableBuilder<AlarmSetup?>(
                valueListenable: loudAlarmState,
                builder: (context, la, _) => ListTile(
                  leading: Icon(la == null || la.ready ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                      color: la != null && !la.ready ? Colors.orange.shade800 : null),
                  title: Text(tr('Lauter Alarm')),
                  subtitle: Text(la == null
                      ? tr('Alarm klingelt auch bei Lautlos')
                      : la.ready
                          ? tr('Eingerichtet: klingelt auch bei Lautlos')
                          : tr('Noch nicht fertig eingerichtet')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoudAlarmScreen())),
                ),
              ),
            ListTile(
              leading: const Icon(Icons.notifications_active_rounded),
              title: Text(tr('Benachrichtigungen')),
              subtitle: Text(push),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(56, 4, 16, 8),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                if (!mama) OutlinedButton(onPressed: () => _test(context, alarm: false), child: Text(tr('Test-Meldung'))),
                if (!mama) OutlinedButton(onPressed: () => _test(context, alarm: true), child: Text(tr('Probealarm'))),
                OutlinedButton(
                  onPressed: () => showLocal(
                      id: 4242,
                      title: tr('🔔 Test-Alarm'),
                      body: tr('So klingt ein Alarm. Antippen zum Beenden.'),
                      alarm: true),
                  child: Text(tr('Test-Alarm auf diesem Handy')),
                ),
              ]),
            ),
            ListTile(
              leading: const Icon(Icons.verified_user_rounded),
              title: Text(tr('Berechtigungen erneut abfragen')),
              subtitle: Text(tr('Benachrichtigungen, Alarme, Standort, Akku')),
              onTap: () => requestAndroidPermissions(mama: mama),
            ),
          ]),
          _group(context, tr('Auf Tour'), [
            ValueListenableBuilder<bool>(
              valueListenable: FallDetector.enabled,
              builder: (c, on, _) => SwitchListTile(
                secondary: const Icon(Icons.personal_injury_rounded),
                title: Text(tr('Sturzerkennung')),
                subtitle: Text(tr('Während du unterwegs gemeldet bist: Erkennt das Handy einen Sturz oder harten Aufprall und reagierst du 45 Sekunden nicht, geht ein Notruf an dein Netzwerk.')),
                value: on,
                onChanged: (v) async {
                  await FallDetector.setEnabled(v);
                  FallDetector.follow(st?.checkin != null);
                },
              ),
            ),
            _link(context, Icons.home_work_rounded, tr('Sichere Orte'), const SafeZonesScreen(),
                subtitle: tr('Beim Ankommen erinnern oder Meldung beenden')),
            ValueListenableBuilder<bool>(
              valueListenable: WeatherService.on,
              builder: (c, on, _) => SwitchListTile(
                secondary: const Icon(Icons.umbrella_rounded),
                title: Text(tr('Wetter-Hinweise')),
                subtitle: Text(tr('Zeigt auf der Übersicht, wenn Regen, Schnee, Glätte, Gewitter oder Hitze kommt. Dafür geht der ungefähre Ort (auf etwa 1 km gerundet) an den kostenlosen Wetterdienst Open-Meteo.')),
                value: on,
                onChanged: (v) => WeatherService.setEnabled(v),
              ),
            ),
          ], tail: const [StepsSettingsTile(plain: true)]),
          _group(context, tr('App'), [
            ListTile(
              leading: const Icon(Icons.translate_rounded),
              title: Text(tr('Sprache')),
              trailing: DropdownButton<String>(
                value: I18n.choice,
                underline: const SizedBox(),
                items: [
                  DropdownMenuItem(value: 'system', child: Text(tr('Wie das Handy'))),
                  const DropdownMenuItem(value: 'de', child: Text('Deutsch')),
                  const DropdownMenuItem(value: 'en', child: Text('English')),
                ],
                onChanged: (v) {
                  if (v != null) I18n.set(v);
                },
              ),
            ),
            _link(context, Icons.help_outline_rounded, tr('Hilfe und Fragen'), const HelpScreen(),
                subtitle: tr('Häufige Fragen, eigene Frage stellen')),
            _link(context, Icons.auto_awesome_rounded, tr('Was ist neu'), const WhatsNewScreen(),
                subtitle: tr('Neuerungen der letzten Versionen')),
            _link(context, Icons.receipt_long_rounded, tr('Fehler-Log'), const LogScreen(),
                subtitle: tr('Was schiefging, zum Ansehen und Teilen')),
            if (st?.donate != null)
              ListTile(
                leading: const Text('☕', style: TextStyle(fontSize: 24)),
                title: Text(tr('Mom Watch unterstützen')),
                subtitle: Text(st!.donate!.text),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () => launchUrl(Uri.parse(st.donate!.url), mode: LaunchMode.externalApplication),
              ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: Text(tr('Version')),
              subtitle: Text('App $appVersionLabel\n${tr('Verbunden mit {s}', {'s': api.server.replaceFirst(RegExp(r'^https?://'), '')})}'),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: _UpdateButton(onUnpair: onUnpair)),
          ]),
          const SizedBox(height: 16),
          TextButton.icon(
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  content: Text(tr('Dieses Handy entkoppeln?')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: Text(tr('Abbrechen'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(d, true),
                        child: Text(tr('Entkoppeln'))),
                  ],
                ),
              );
              if (ok == true) {
                await api.unpair();
                if (context.mounted) await Navigator.of(context).maybePop();
                onUnpair();
              }
            },
            label: Text(tr('Entkoppeln')),
          ),
        ],
      ),
    );
  }
}

/// „Nach Update suchen“: fragt den Server und installiert bei Bedarf.
class _UpdateButton extends StatefulWidget {
  final VoidCallback onUnpair;
  const _UpdateButton({required this.onUnpair});

  @override
  State<_UpdateButton> createState() => _UpdateButtonState();
}

class _UpdateButtonState extends State<_UpdateButton> {
  bool _busy = false;

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      final s = await Api.instance.state();
      if (!mounted) return;
      final u = s.update;
      if (updateAvailable(u)) {
        await installUpdate(context, u!);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(u == null
                ? tr('Am Server liegt keine App zum Aktualisieren.')
                : tr('Du hast die neueste Version ({v}).', {'v': appVersionLabel}))));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        icon: const Icon(Icons.system_update_rounded),
        label: Text(_busy ? tr('Suche …') : tr('Nach Update suchen')),
        onPressed: _busy ? null : _check,
      );
}
