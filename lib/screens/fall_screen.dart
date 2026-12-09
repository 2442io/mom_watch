import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../services/api.dart';
import '../services/i18n.dart';
import '../services/notification_service.dart';
import '../services/outbox.dart';

/// Nach einem erkannten Sturz: Frage mit Countdown. Ohne Antwort → Notruf an das Netzwerk.
/// Der Countdown läuft im Dienst (nicht in der Seite), damit er auch bei gesperrtem Handy weiterläuft.
class FallAlarm {
  FallAlarm._();
  static const wait = Duration(seconds: 45);
  static final deadline = ValueNotifier<DateTime?>(null);
  static Timer? _t;

  static Future<void> trigger(GlobalKey<NavigatorState> nav) async {
    if (deadline.value != null) return;
    deadline.value = DateTime.now().add(wait);
    _t = Timer(wait, () => _sos(tr('Sturz erkannt – keine Reaktion')));
    HapticFeedback.heavyImpact();
    await showLocal(
        id: 4400,
        title: tr('⚠️ Sturz erkannt – alles in Ordnung?'),
        body: tr('Antippen und bestätigen. Sonst geht in 45 Sekunden ein Notruf an dein Netzwerk.'),
        alarm: true);
    nav.currentState?.push(MaterialPageRoute(builder: (_) => const FallScreen()));
  }

  static void cancel() {
    _t?.cancel();
    _t = null;
    deadline.value = null;
    cancelLocal(4400);
  }

  static Future<void> _sos(String reason) async {
    cancel();
    try {
      await Api.instance.sos(reason);
    } on QueuedOffline {
      // ohne Netz: geht raus, sobald Netz da ist
    } catch (_) {}
  }

  static Future<void> helpNow() => _sos(tr('Sturz erkannt – Hilfe angefordert'));
}

class FallScreen extends StatefulWidget {
  const FallScreen({super.key});

  @override
  State<FallScreen> createState() => _FallScreenState();
}

class _FallScreenState extends State<FallScreen> {
  Timer? _tick;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      if (FallAlarm.deadline.value == null && !_sent) _sent = true;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = FallAlarm.deadline.value;
    final left = d == null ? 0 : d.difference(DateTime.now()).inSeconds.clamp(0, 99);
    const white = Colors.white;
    return PopScope(
      canPop: d == null,
      child: Scaffold(
        backgroundColor: const Color(0xFFC0281F),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Spacer(),
              const Icon(Icons.personal_injury_rounded, color: white, size: 80),
              const SizedBox(height: 16),
              Text(d != null ? tr('Bist du gestürzt?') : tr('Notruf ist gesendet'),
                  textAlign: TextAlign.center, style: const TextStyle(color: white, fontSize: 34, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Text(
                d != null
                    ? tr('Ohne Antwort geht in {s} Sekunden ein Notruf mit deinem Standort an dein Netzwerk.', {'s': left})
                    : tr('Dein Netzwerk ist alarmiert. Wenn möglich, ruf 144 an.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: white, fontSize: 19, height: 1.4),
              ),
              if (d != null) ...[
                const SizedBox(height: 24),
                Center(
                  child: Text('$left', style: const TextStyle(color: white, fontSize: 72, fontWeight: FontWeight.w800)),
                ),
              ],
              const Spacer(),
              if (d != null) ...[
                SizedBox(
                  height: 72,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: white, foregroundColor: const Color(0xFF0E7A5A)),
                    icon: const Icon(Icons.check_circle_rounded, size: 32),
                    label: Text(tr('Mir geht es gut'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                    onPressed: () {
                      FallAlarm.cancel();
                      Navigator.of(context).maybePop();
                    },
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 60,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: white, side: const BorderSide(color: white, width: 2)),
                    icon: const Icon(Icons.sos_rounded),
                    label: Text(tr('Hilfe holen – jetzt Notruf'), style: const TextStyle(fontSize: 19)),
                    onPressed: () => FallAlarm.helpNow(),
                  ),
                ),
              ] else
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(tr('Schließen'), style: const TextStyle(color: white, fontSize: 18)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
