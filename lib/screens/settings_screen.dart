import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/notification_service.dart';
import '../services/updater.dart';
import '../services/weather.dart';
import '../services/fall_detector.dart';
import 'admin_screen.dart';
import 'help_screen.dart';
import 'daily_settings_screen.dart';
import 'stats_screen.dart';
import 'steps_screen.dart';
import 'safe_zones_screen.dart';
import 'loud_alarm_screen.dart';
import '../services/loud_alarm.dart';
import '../services/i18n.dart';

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

  @override
  Widget build(BuildContext context) {
    final api = Api.instance;
    final mama = api.role == 'mama';
    return Scaffold(
      appBar: AppBar(title: Text(tr('Einstellungen')), actions: const [HelpButton()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (AlarmSetup.supported)
            Card(
              child: ValueListenableBuilder<AlarmSetup?>(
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
            ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.help_outline_rounded),
              title: Text(tr('Hilfe und Fragen')),
              subtitle: Text(tr('Häufige Fragen, eigene Frage stellen')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen())),
            ),
          ),
          if (!mama)
            Card(
              child: ListTile(
                leading: const Icon(Icons.insights_rounded),
                title: Text(tr('Statistik')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StatsScreen())),
              ),
            ),
          if (!mama)
            Card(
              child: ListTile(
                leading: const Icon(Icons.directions_walk_rounded),
                title: Text(tr('Schritte')),
                subtitle: Text(tr('Pro Tag, Woche, Monat, Jahr – du und dein Netzwerk')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StepsScreen())),
              ),
            ),
          const StepsSettingsTile(),
          if (!mama)
            Card(
              child: ListTile(
                leading: const Icon(Icons.today_rounded),
                title: Text(tr('Täglicher Check-in')),
                subtitle: Text(tr('Zeiten für Grün/Gelb/Rot einstellen')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DailySettingsScreen())),
              ),
            ),
          ListTile(
            title: Text(tr('Verbunden mit')),
            subtitle: Text(api.server),
          ),
          ListTile(
            title: const Text('Push'),
            subtitle: Text(!(api.last?.push ?? false)
                ? tr('am Server noch nicht eingerichtet (Meldungen kommen über ntfy)')
                : pushAvailable
                    ? 'aktiv'
                    : tr('Server hat den Schlüssel, aber noch keine App-Werte – siehe System')),
          ),
          if (!mama) ...[
            ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(api.last?.myName ?? ''),
              subtitle: Text((api.last?.myPhone ?? '').isEmpty
                  ? tr('Keine Telefonnummer – andere können dich im Notfall nicht anrufen')
                  : api.last!.myPhone),
              trailing: const Icon(Icons.edit_rounded),
              onTap: () => _editProfile(context),
            ),
            Row(children: [
              Expanded(
                  child: OutlinedButton(
                      onPressed: () => _test(context, alarm: false),
                      child: Text(tr('Test-Meldung')))),
              const SizedBox(width: 8),
              Expanded(
                  child: OutlinedButton(
                      onPressed: () => _test(context, alarm: true),
                      child: Text(tr('Probealarm')))),
            ]),
            Padding(
              padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
              child: Text(tr('Geht über den Server – so wie echte Meldungen.'), style: TextStyle(fontSize: 13)),
            ),
          ],
          if (api.last?.isAdmin ?? false)
            FilledButton.tonalIcon(
              icon: const Icon(Icons.tune_rounded),
              label: Text(tr('System (Verwaltung)')),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const AdminScreen())),
            ),
          ValueListenableBuilder<bool>(
            valueListenable: FallDetector.enabled,
            builder: (c, on, _) => SwitchListTile(
              secondary: const Icon(Icons.personal_injury_rounded),
              title: Text(tr('Sturzerkennung')),
              subtitle: Text(tr('Während du unterwegs gemeldet bist: Erkennt das Handy einen Sturz oder harten Aufprall und reagierst du 45 Sekunden nicht, geht ein Notruf an dein Netzwerk.')),
              value: on,
              onChanged: (v) async {
                await FallDetector.setEnabled(v);
                FallDetector.follow(api.last?.checkin != null);
              },
            ),
          ),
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
          ListTile(
            leading: const Icon(Icons.home_work_rounded),
            title: Text(tr('Sichere Orte')),
            subtitle: Text(tr('Beim Ankommen erinnern oder Meldung beenden')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SafeZonesScreen())),
          ),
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
          if (api.last?.donate != null)
            ListTile(
              leading: const Text('☕', style: TextStyle(fontSize: 24)),
              title: Text(tr('Mom Watch unterstützen')),
              subtitle: Text(api.last!.donate!.text),
              trailing: const Icon(Icons.open_in_new_rounded),
              onTap: () => launchUrl(Uri.parse(api.last!.donate!.url), mode: LaunchMode.externalApplication),
            ),
          ListTile(
            title: Text(tr('Version')),
            subtitle: Text('App $appVersionLabel'
                '${(api.last?.serverVersion ?? '').isNotEmpty ? '\nServer ${api.last!.serverVersion}' : ''}'),
          ),
          _UpdateButton(onUnpair: onUnpair),
          const Divider(),
          OutlinedButton(
            onPressed: () => showLocal(
                id: 4242,
                title: tr('🔔 Test-Alarm'),
                body: tr('So klingt ein Alarm. Antippen zum Beenden.'),
                alarm: true),
            child: Text(tr('Test-Alarm auf diesem Handy')),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => requestAndroidPermissions(mama: mama),
            child: Text(tr('Berechtigungen erneut abfragen')),
          ),
          Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              tr('Damit Alarme auch bei Lautlos laut klingeln und bei Samsung zuverlässig ankommen: oben „Lauter Alarm“ einrichten.'),
            ),
          ),
          if (!mama)
            TextButton(
              onPressed: () => launchUrl(Uri.parse('${api.server}/netzwerke'),
                  mode: LaunchMode.externalApplication),
              child: Text(tr('Netzwerke verwalten (Webseite)')),
            ),
          const Divider(height: 32),
          TextButton(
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
            child: Text(tr('Entkoppeln')),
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
