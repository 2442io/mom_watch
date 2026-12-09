import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/i18n.dart';
import 'palette.dart';
import 'ui.dart';
import 'qr.dart';

/// Erster Start: anmelden (oder registrieren) über das Konto im Browser, die App
/// verbindet sich danach von selbst. Für die einfache App (Mama) weiter mit Code.
class PairScreen extends StatefulWidget {
  final VoidCallback onDone;
  const PairScreen({super.key, required this.onDone});

  @override
  State<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends State<PairScreen> with WidgetsBindingObserver {
  final _server = TextEditingController(text: Api.instance.server);
  final _code = TextEditingController();
  final _invite = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _nonce; // wartet auf die Anmeldung im Browser
  Timer? _poll;
  DateTime? _until;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Zurück aus dem Browser: sofort nachsehen
    if (state == AppLifecycleState.resumed && _nonce != null) _check();
  }

  Future<void> _done() async {
    _poll?.cancel();
    final mama = Api.instance.role == 'mama';
    await requestAndroidPermissions(mama: mama);
    if (mama) await LocationService.ensurePermission();
    widget.onDone();
  }

  Future<void> _login() async {
    final s = Api.instance.loginStart(_server.text, invite: _invite.text);
    setState(() {
      _nonce = s.nonce;
      _error = null;
      _until = DateTime.now().add(const Duration(minutes: 10));
    });
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _check());
    final ok = await launchUrl(Uri.parse(s.url), mode: LaunchMode.externalApplication);
    if (!ok && mounted) setState(() => _error = tr('Der Browser ließ sich nicht öffnen.'));
  }

  bool _checking = false;
  Future<void> _check() async {
    final n = _nonce;
    if (n == null || _checking) return;
    if (_until != null && DateTime.now().isAfter(_until!)) {
      _cancel();
      setState(() => _error = tr('Die Anmeldung hat zu lange gedauert. Bitte nochmal.'));
      return;
    }
    _checking = true;
    try {
      if (await Api.instance.loginPoll(n, 'Android')) {
        if (mounted) setState(() => _nonce = null);
        await _done();
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      _checking = false;
    }
  }

  void _cancel() {
    _poll?.cancel();
    setState(() => _nonce = null);
  }

  Future<void> _pair() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.instance.pair(_server.text, _code.text, 'Android');
      await _done();
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _nonce != null;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
          children: [
            FadeSlideIn(
              child: Center(
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    gradient: Pal.of(context).brandGradient,
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [BoxShadow(color: Pal.of(context).brand.withValues(alpha: .3), blurRadius: 24, offset: const Offset(0, 8))],
                  ),
                  child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 46),
                ),
              ),
            ),
            const SizedBox(height: 22),
            FadeSlideIn(
              index: 1,
              child: Text(tr('Willkommen bei Mom Watch'), textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -.8)),
            ),
            const SizedBox(height: 10),
            FadeSlideIn(
              index: 2,
              child: Text(
                tr('Melde dich mit deinem Konto an. Neu hier? Dann registrierst du dich im selben Schritt. Danach ist die App verbunden.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16.5, color: Pal.of(context).muted, height: 1.45),
              ),
            ),
            const SizedBox(height: 28),
            if (!waiting) ...[
              FadeSlideIn(
                index: 3,
                child: BrandButton(label: tr('Anmelden oder registrieren'), icon: Icons.login_rounded, height: 62, onPressed: _login),
              ),
              const SizedBox(height: 16),
              const SizedBox(height: 12),
              TextField(
                controller: _invite,
                decoration: InputDecoration(
                  labelText: tr('Einladungs-Link (optional)'),
                  border: const OutlineInputBorder(),
                  suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: tr('QR-Code scannen'),
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      onPressed: () async {
                        final t = await scanInviteQr(context);
                        if (t != null && mounted) setState(() => _invite.text = t);
                      },
                    ),
                    IconButton(
                      tooltip: tr('Einfügen'),
                      icon: const Icon(Icons.content_paste_rounded),
                      onPressed: () async {
                        final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
                        if (t.isNotEmpty) setState(() => _invite.text = t.trim());
                      },
                    ),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                child: Text(tr('Einladungen per E-Mail erscheinen nach der Anmeldung von selbst.'), style: const TextStyle(fontSize: 13)),
              ),
            ] else
              SoftCard(
                child: Padding(
                  padding: EdgeInsets.zero,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3)),
                      const SizedBox(width: 14),
                      Expanded(child: Text(tr('Warte auf die Anmeldung im Browser …'), style: const TextStyle(fontSize: 17))),
                    ]),
                    const SizedBox(height: 10),
                    Text(tr('Nach der Anmeldung einfach hierher zurückkehren.')),
                    const SizedBox(height: 12),
                    Row(children: [
                      TextButton(onPressed: _cancel, child: Text(tr('Abbrechen'))),
                      const Spacer(),
                      OutlinedButton(onPressed: _login, child: Text(tr('Browser nochmal öffnen'))),
                    ]),
                  ]),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 16)),
            ],
            const SizedBox(height: 28),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(tr('Mit Code verbinden')),
              subtitle: Text(tr('Für die einfache App (z. B. Mamas Handy) oder wenn du einen Code bekommen hast')),
              children: [
                TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(fontSize: 28, letterSpacing: 4),
                  decoration: InputDecoration(
                    labelText: tr('Kopplungs-Code'),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: tr('Einfügen'),
                      icon: const Icon(Icons.content_paste_rounded),
                      onPressed: () async {
                        final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
                        final code = t.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
                        if (code.isNotEmpty) setState(() => _code.text = code);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 56,
                  width: double.infinity,
                  child: FilledButton.tonal(
                    onPressed: _busy ? null : _pair,
                    child: _busy ? const CircularProgressIndicator() : Text(tr('Koppeln'), style: const TextStyle(fontSize: 20)),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(tr('Server-Adresse')),
              subtitle: Text(_server.text),
              children: [
                TextField(
                  controller: _server,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
