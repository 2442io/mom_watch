import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/i18n.dart';
import 'help_screen.dart';

/// Admin-Bereich (früher „System“): alles, was den ganzen Server betrifft – wie /admin im Web.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  Map<String, dynamic>? _d;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _run('');
  }

  Future<void> _run(String action, [Map<String, dynamic>? body]) async {
    setState(() => _busy = true);
    try {
      final d = await Api.instance.admin(action, body);
      if (!mounted) return;
      setState(() {
        _d = d;
        _error = null;
      });
      final msg = d['msg'] as String?;
      if (msg != null && msg.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      // Keine Admin-Rechte (mehr): Bereich gar nicht erst zeigen
      if (e is ApiException && e.status == 403 && mounted) {
        Navigator.of(context).maybePop();
        return;
      }
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// JSON einfügen: Text aus der Zwischenablage wird vorgeschlagen.
  Future<void> _paste(String title, String hint, String action,
      {String key = 'json', bool Function(String)? looksRight, String placeholder = '{ … }', int lines = 6}) async {
    final clip = ((await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '').trim();
    if (!mounted) return;
    final c = TextEditingController(text: (looksRight ?? (t) => t.startsWith('{'))(clip) ? clip : '');
    final json = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(hint, style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 8),
          TextField(
            controller: c,
            maxLines: lines,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: InputDecoration(border: const OutlineInputBorder(), hintText: placeholder),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: Text(tr('Speichern'))),
        ],
      ),
    );
    if (json != null && json.isNotEmpty) await _run(action, {key: json});
  }

  /// Texte der öffentlichen Webseite (eigenes Paket in der Weiche, holt sie sich vom Server).
  Future<void> _editSite(Map<String, dynamic> d) async {
    final fields = ((d['site_fields'] as List?) ?? []).cast<Map<String, dynamic>>();
    final site = (d['site'] as Map?)?.cast<String, dynamic>() ?? {};
    final ctrl = {for (final f in fields) f['key'] as String: TextEditingController(text: '${site[f['key']] ?? ''}')};
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (c) => Scaffold(
        appBar: AppBar(title: Text(tr('Webseite')), actions: [
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Speichern'))),
        ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(tr('Die Webseite holt sich diese Texte innerhalb von 5 Minuten. Leere Überschriften nehmen den Standardtext.')),
          for (final f in fields) ...[
            const SizedBox(height: 16),
            TextField(
              controller: ctrl[f['key']],
              minLines: f['type'] == 'text' ? 3 : 1,
              maxLines: f['type'] == 'text' ? 8 : 1,
              keyboardType: f['key'] == 'contact' ? TextInputType.emailAddress : (f['type'] == 'text' ? TextInputType.multiline : TextInputType.text),
              decoration: InputDecoration(labelText: '${f['label']}', alignLabelWithHint: true),
            ),
          ],
        ]),
      ),
    ));
    if (ok == true) await _run('site', {for (final e in ctrl.entries) e.key: e.value.text});
    for (final c in ctrl.values) {
      c.dispose();
    }
  }

  Widget _section(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)));

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final status = (d?['status'] as List?) ?? [];
    final log = (d?['log'] as List?) ?? [];
    final missing = status.where((s) => s['ok'] != true).length;
    final day = DateFormat('E d.M. HH:mm', I18n.locale);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Admin'))),
      body: RefreshIndicator(
        onRefresh: () => _run(''),
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) Card(child: ListTile(leading: const Icon(Icons.error_outline_rounded), title: Text(_error!))),
            if (d != null) ...[
              Padding(
                padding: const EdgeInsets.all(4),
                child: Text(missing == 0 ? tr('Alles läuft.') : missing == 1 ? tr('1 Punkt offen. Der Rest läuft.') : tr('{n} Punkte offen. Der Rest läuft.', {'n': missing}),
                    style: const TextStyle(fontSize: 18)),
              ),
              Card(
                child: Column(children: [
                  for (final s in status)
                    ListTile(
                      leading: Icon(s['ok'] == true ? Icons.check_circle_rounded : Icons.error_rounded,
                          color: s['ok'] == true ? Colors.green : Colors.orange),
                      title: Text('${s['label']}'),
                      subtitle: Text('${s['hint']}'),
                    ),
                ]),
              ),
              Builder(builder: (context) {
                final n = (d['questions_open'] as num?)?.toInt() ?? 0;
                return Card(
                  child: ListTile(
                    leading: Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.forum_rounded)),
                    title: Text(tr('Fragen von Nutzern')),
                    subtitle: Text(n == 0 ? tr('Alles beantwortet.') : n == 1 ? tr('1 Frage wartet auf Antwort') : tr('{n} Fragen warten auf Antwort', {'n': n})),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen(inbox: true))).then((_) => _run('')),
                  ),
                );
              }),
              if (d['ops'] is Map) ...[
                _section(tr('Betrieb (letzte {n} Tage)', {'n': d['ops']['days'] ?? 30})),
                _Ops(d['ops'] as Map),
              ],
              _section(tr('Admins')),
              Builder(builder: (context) {
                final admins = ((d['admins'] as List?) ?? const []).cast<Map>();
                final n = admins.where((a) => a['admin'] == true).length;
                return Card(
                  child: Column(children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(tr('Nur Admins sehen den Bereich „Admin“, im Web und in der App. Alle anderen sehen ihn nicht und der Server lässt sie auch nicht hinein.'),
                          style: const TextStyle(fontSize: 14)),
                    ),
                    for (final a in admins)
                      ListTile(
                        leading: Icon(a['admin'] == true ? Icons.admin_panel_settings_rounded : Icons.person_outline_rounded,
                            color: a['admin'] == true ? Colors.green : null),
                        title: Text('${a['name']}${a['id'] == d['me'] ? ' (${tr('du')})' : ''}'),
                        subtitle: Text([
                          if (a['admin'] == true) tr('Admin'),
                          if ('${a['email']}'.isNotEmpty) '${a['email']}',
                          if (a['sso'] == true) tr('Rolle „admin“ im SSO'),
                        ].join(' · ')),
                        trailing: a['admin'] != true
                            ? TextButton(
                                onPressed: _busy ? null : () => _run('admins', {'id': a['id'], 'on': true}),
                                child: Text(tr('Zum Admin machen')))
                            : (a['sso'] != true && n > 1)
                                ? TextButton(
                                    onPressed: _busy ? null : () => _run('admins', {'id': a['id'], 'on': false}),
                                    child: Text(tr('Admin-Rechte entziehen')))
                                : null,
                      ),
                  ]),
                );
              }),
              _section(tr('Push an die Android-App')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(d['fcm_project'] != null
                        ? tr('Firebase-Projekt: {p}', {'p': d['fcm_project']})
                        : tr('Noch kein Firebase-Schlüssel. Bis dahin kommt alles über ntfy.')),
                    const SizedBox(height: 4),
                    Text(d['fcm_client'] != null
                        ? tr('App-Werte bereit ({id}). Die App nutzt sie automatisch.', {'id': d['fcm_client']})
                        : (d['fcm_client_error'] as String? ?? tr('App-Werte fehlen noch.')),
                        style: TextStyle(color: d['fcm_client'] != null ? null : Colors.orange.shade800)),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.key_rounded),
                      label: Text(d['fcm_project'] != null ? tr('Schlüssel ersetzen') : tr('Schlüssel einfügen')),
                      onPressed: _busy
                          ? null
                          : () => _paste(tr('Firebase-Schlüssel'),
                              tr('Firebase-Konsole › Projekteinstellungen › Dienstkonten › „Neuen privaten Schlüssel generieren“. Inhalt der JSON-Datei kopieren und hier einfügen. Bleibt nur auf deinem Server.'),
                              'fcm'),
                    ),
                    if (d['fcm_project'] != null && d['fcm_client'] == null)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(tr('App-Werte automatisch holen')),
                        onPressed: _busy ? null : () => _run('fcm-discover'),
                      ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _paste('google-services.json',
                              tr('Nur nötig, wenn das automatische Holen nicht klappt: Firebase-Konsole › Projekteinstellungen › Deine Apps › Android › google-services.json.'),
                              'fcm-client'),
                      child: Text(tr('google-services.json einfügen')),
                    ),
                  ]),
                ),
              ),
              _section(tr('App-Updates von GitHub')),
              Builder(builder: (context) {
                final g = (d['github'] as Map?) ?? const {};
                final app = g['app'] as Map?;
                final checked = g['checked'] is int
                    ? DateFormat('d.M. HH:mm').format(DateTime.fromMillisecondsSinceEpoch((g['checked'] as int) * 1000))
                    : null;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(g['token'] == true
                          ? tr('Der Server holt neue App-Versionen jede Stunde selbst von GitHub ({repo}). Du lädst nur noch bei Server-Änderungen etwas hoch.', {'repo': g['repo'] ?? ''})
                          : tr('Noch kein GitHub-Token. Bis dahin bietet der Server nur die App aus dem Server-Paket an.')),
                      const SizedBox(height: 6),
                      Text(app != null
                          ? tr('Angeboten: {r} (v{b})', {'r': app['release'] ?? '', 'b': app['build']})
                          : tr('Noch keine App auf dem Server.')),
                      if (g['status'] != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                              checked != null ? '${g['status']} · $checked' : '${g['status']}',
                              style: TextStyle(color: g['ok'] == true ? Colors.green.shade800 : Colors.orange.shade800)),
                        ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.key_rounded),
                        label: Text(g['token'] == true ? tr('Token ersetzen') : tr('Token einfügen')),
                        onPressed: _busy
                            ? null
                            : () => _paste(tr('GitHub-Token'),
                                tr('github.com › Settings › Developer settings › Fine-grained tokens › Generate new token. Nur das Repository {repo}, Berechtigung „Contents: Read-only“. Token kopieren und hier einfügen. Bleibt nur auf deinem Server.', {'repo': g['repo'] ?? ''}),
                                'github',
                                key: 'token',
                                looksRight: (t) => t.startsWith('github_pat_') || t.startsWith('ghp_'),
                                placeholder: 'github_pat_…',
                                lines: 3),
                      ),
                      if (g['token'] == true)
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.system_update_rounded),
                          label: Text(tr('Jetzt prüfen')),
                          onPressed: _busy ? null : () => _run('app-check'),
                        ),
                    ]),
                  ),
                );
              }),
              _section(tr('Webseite')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(tr('Die öffentliche Webseite ist ein eigener Bereich in der Weiche. Überschrift, Impressum und Datenschutz-Zusatz stellst du hier ein.')),
                    if ((d['site']?['impressum'] ?? '') == '')
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(tr('Impressum fehlt noch.'), style: TextStyle(color: Colors.orange.shade800)),
                      ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.edit_note_rounded),
                      label: Text(tr('Texte bearbeiten')),
                      onPressed: _busy || d['site_fields'] == null ? null : () => _editSite(d),
                    ),
                  ]),
                ),
              ),
              _section('Timer'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('Cronjob beim Hoster (alle 5 Minuten):')),
                    SelectableText('${d['cron_cli']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    if (d['cron_url'] != null) ...[
                      const SizedBox(height: 8),
                      Text(tr('Optional genauer – cron-job.org jede Minute auf:')),
                      SelectableText('${d['cron_url']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    ],
                  ]),
                ),
              ),
              _section(tr('Verbindung und Protokoll')),
              OutlinedButton.icon(
                icon: const Icon(Icons.network_check_rounded),
                label: Text(tr('Verbindung zu ntfy prüfen')),
                onPressed: _busy ? null : () => _run('probe'),
              ),
              Card(
                child: Column(children: [
                  if (log.isEmpty) ListTile(title: Text(tr('Noch keine Meldungen verschickt.'))),
                  for (final l in log)
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.circle_rounded, size: 12, color: l['ok'] == true ? Colors.green : Colors.red),
                      title: Text('${l['type']} → ${l['name']}'),
                      subtitle: Text('${day.format(DateTime.fromMillisecondsSinceEpoch((l['at'] as num).toInt() * 1000))} · ${l['detail']}'),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Server ${d['version']}${d['server_url'] != null ? '\n${d['server_url']}' : ''}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Betrieb: Zustellung, Handys, Personen des ganzen Servers (früher in der Statistik).
class _Ops extends StatelessWidget {
  final Map y;
  const _Ops(this.y);

  Widget _kpi(BuildContext context, String label, String value, String sub) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        Text(sub, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Row(children: [
          Expanded(
              child: _kpi(context, tr('Benachrichtigungen'), '${y['sent']}',
                  y['delivered_pct'] == null ? tr('noch keine') : tr('{p} % zugestellt', {'p': y['delivered_pct']}))),
          const SizedBox(width: 10),
          Expanded(child: _kpi(context, tr('Über Push'), '${y['via_push']}', tr('{n} über ntfy', {'n': y['via_ntfy']}))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
              child: _kpi(context, tr('Handys'), '${y['devices']}',
                  tr('{a} aktiv · {p} mit Push', {'a': y['devices_active_7d'], 'p': y['devices_push']}))),
          const SizedBox(width: 10),
          Expanded(child: _kpi(context, tr('Personen'), '${y['members']}', tr('in {n} Netzwerken', {'n': y['networks']}))),
        ]),
      ]);
}
