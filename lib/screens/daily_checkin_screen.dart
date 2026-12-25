
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/outbox.dart';
import '../services/i18n.dart';
import '../services/models.dart';
import '../services/notification_service.dart';
import '../services/visible_timer.dart';
import 'emergency_screen.dart' show callNumber;

/// Farben des täglichen Check-ins (bewusst kräftig, auch für schwache Augen).
class DailyColors {
  static const ok = Color(0xFF12A06E);
  static const problem = Color(0xFFE0A800);
  static const problemInk = Color(0xFF3B2A00);
  static const alarm = Color(0xFFD93A32);
  static const missed = Color(0xFF9AA59F);

  static Color of(String code) => switch (code) {
        'ok' => ok,
        'problem' => problem,
        'alarm' => alarm,
        _ => missed,
      };

  static String emoji(String code) => switch (code) {
        'ok' => '🟢',
        'problem' => '🟡',
        'alarm' => '🔴',
        'open' => '⏳',
        _ => '⚪',
      };

  static String label(String code) => switch (code) {
        'ok' => tr('Gut'),
        'problem' => tr('Problem'),
        'alarm' => tr('Alarm'),
        'open' => tr('offen'),
        _ => tr('nicht gemeldet'),
      };
}

bool _showing = false;

/// Öffnet den Vollbild-Check-in, wenn ein Termin fällig ist (einmal, nicht doppelt).
Future<void> maybeShowDaily(NavigatorState nav, DailyMine? d) async {
  if (_showing || d?.open == null) return;
  final answered = lastDailyAnswer;
  if (answered != null && DateTime.now().difference(answered).inMinutes < 2) return;
  _showing = true;
  try {
    await nav.push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => DailyCheckinScreen(slot: d!.open)));
  } finally {
    _showing = false;
  }
}

/// Aus der Erinnerung geöffnet (oder sie läutet gerade): sofort den Check-in zeigen,
/// auch wenn der Server den Termin noch nicht kennt – die Antwort zählt trotzdem für ihn.
Future<void> openDailyNow(NavigatorState nav) async {
  if (_showing) return;
  _showing = true;
  try {
    // Bildschirm sofort zeigen; den offenen Termin (für die Uhrzeit) nachladen, wenn er da ist
    final open = dailyState.value?.open;
    await nav.push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => DailyCheckinScreen(slot: open)));
  } finally {
    _showing = false;
  }
}

/// Vollbild: „Wie geht es dir?“ mit Slider Grün → Gelb → Rot.
/// Lässt sich nicht wegdrücken, solange ein Termin offen ist – erst der Code beendet die Erinnerung.
class DailyCheckinScreen extends StatefulWidget {
  final DailySlot? slot; // null: freiwillig zwischendurch melden
  final String? autoPick; // schon im Reiter „Check-in“ gewählt
  const DailyCheckinScreen({super.key, this.slot, this.autoPick});

  @override
  State<DailyCheckinScreen> createState() => _DailyCheckinScreenState();
}

class _DailyCheckinScreenState extends State<DailyCheckinScreen> {
  late VisibleTimer _clock;
  DateTime _now = DateTime.now();
  String? _done; // gemeldeter Code
  bool _queued = false; // ohne Netz gespeichert, wird später gesendet
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _clock = VisibleTimer(const Duration(seconds: 15), () => setState(() => _now = DateTime.now()));
    final pick = widget.autoPick;
    if (pick != null) WidgetsBinding.instance.addPostFrameCallback((_) => _picked(pick));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  bool get _required => widget.slot != null && _done == null;

  Future<void> _send(String code, {String note = ''}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.instance.dailyAnswer(code, note: note);
      await stopDailyAlarms();
      HapticFeedback.heavyImpact();
      if (!mounted) return;
      setState(() => _done = code);
      if (code != 'alarm') {
        await Future.delayed(const Duration(milliseconds: 1800));
        if (mounted) Navigator.of(context).maybePop();
      }
    } on QueuedOffline {
      // Ohne Netz: auf dem Handy gespeichert, geht automatisch raus. Klar sagen, dass das Netzwerk es noch nicht weiß.
      await stopDailyAlarms();
      if (!mounted) return;
      setState(() {
        _done = code;
        _queued = true;
      });
      if (code != 'alarm') {
        await Future.delayed(const Duration(milliseconds: 3500));
        if (mounted) Navigator.of(context).maybePop();
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _picked(String code) async {
    if (code == 'ok') return _send('ok');
    if (code == 'problem') {
      final note = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => DailyProblemSheet(problems: Api.instance.last?.daily?.problems ?? const []),
      );
      if (note != null) await _send('problem', note: note);
      return;
    }
    final go = await Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const DailyAlarmCountdown()));
    if (go == true) await _send('alarm');
  }

  @override
  Widget build(BuildContext context) {
    final name = (Api.instance.last?.myName ?? '').trim().split(' ').first;
    final h = _now.hour;
    final hello = h < 11 ? tr('Guten Morgen') : (h < 18 ? tr('Hallo') : tr('Guten Abend'));
    final grace = Api.instance.last?.daily?.graceMin ?? 30;
    final slot = widget.slot;
    return PopScope(
      canPop: !_required,
      child: Scaffold(
        backgroundColor: const Color(0xFF0D2A22),
        body: Container(
          decoration: BoxDecoration(
            gradient: _done == null
                ? const RadialGradient(center: Alignment(0, -1.1), radius: 1.5, colors: [Color(0xFF1E6B55), Color(0xFF0D2A22), Color(0xFF081A15)], stops: [0, .6, 1])
                : LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [DailyColors.of(_done!), Color.lerp(DailyColors.of(_done!), Colors.black, .35)!]),
          ),
          child: SafeArea(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: _done != null ? _thanks(context, name) : _ask(context, hello, name, slot, grace),
            ),
          ),
        ),
      ),
    );
  }

  Widget _ask(BuildContext context, String hello, String name, DailySlot? slot, int grace) {
    const white = Colors.white;
    return Column(
      key: const ValueKey('ask'),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: _required ? const SizedBox(height: 48) : IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: white)),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(color: white.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
          child: Text(tr('● TÄGLICHER CHECK-IN'), style: const TextStyle(color: white, fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 1)),
        ),
        const SizedBox(height: 14),
        Text(DateFormat('H:mm').format(_now), style: const TextStyle(color: white, fontSize: 84, fontWeight: FontWeight.w800, letterSpacing: -3, height: 1.1)),
        Text(DateFormat('EEEE, d. MMMM', I18n.locale).format(_now), style: TextStyle(color: white.withValues(alpha: .75), fontSize: 17)),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text('${name.isEmpty ? hello : '$hello, $name'}!\n${tr('Wie geht es dir?')}',
              textAlign: TextAlign.center, style: const TextStyle(color: white, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -.8, height: 1.15)),
        ),
        const SizedBox(height: 14),
        Text(tr('Schieb den Knopf auf deine Farbe.\nDeine Familie sieht es sofort.'),
            textAlign: TextAlign.center, style: TextStyle(color: white.withValues(alpha: .75), fontSize: 16, height: 1.45)),
        const Spacer(flex: 2),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFB4AE), fontSize: 16)),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _busy
              ? const SizedBox(height: 86, child: Center(child: CircularProgressIndicator(color: white)))
              : CodeSlider(onPicked: _picked),
        ),
        const SizedBox(height: 14),
        Text(tr('Nach rechts schieben und loslassen  ›››'), style: TextStyle(color: white.withValues(alpha: .7), fontSize: 14)),
        const SizedBox(height: 26),
        if (slot != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Text(
              tr('🔁 Läutet weiter, bis du dich meldest\nDein Netzwerk wird um {time} informiert',
                  {'time': DateFormat('H:mm').format(slot.due.add(Duration(minutes: grace)))}),
              textAlign: TextAlign.center,
              style: TextStyle(color: white.withValues(alpha: .6), fontSize: 13.5, height: 1.5),
            ),
          ),
      ],
    );
  }

  Widget _thanks(BuildContext context, String name) {
    const white = Colors.white;
    final code = _done!;
    final phone = '144';
    return Padding(
      key: const ValueKey('done'),
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Spacer(),
          Text(DailyColors.emoji(code), style: const TextStyle(fontSize: 72)),
          const SizedBox(height: 18),
          if (_queued) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: .25), borderRadius: BorderRadius.circular(99)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.cloud_upload_rounded, color: white),
                const SizedBox(width: 8),
                Text(tr('Kein Netz – auf dem Handy gespeichert'), style: const TextStyle(color: white, fontWeight: FontWeight.w700)),
              ]),
            ),
            const SizedBox(height: 14),
          ],
          Text(
            _queued ? tr('Wird gesendet, sobald Netz da ist.') : switch (code) {
              'ok' => tr('Danke! Schönen Tag.'),
              'problem' => tr('Dein Netzwerk weiß Bescheid.'),
              _ => tr('Alarm ist gesendet.'),
            },
            textAlign: TextAlign.center,
            style: const TextStyle(color: white, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -.6),
          ),
          const SizedBox(height: 10),
          Text(
            _queued
                ? (code == 'alarm'
                    ? tr('Dein Netzwerk bekommt den Alarm erst mit Netz. Ruf jetzt 144 oder 112 an, das geht oft auch ohne eigenes Netz.')
                    : tr('Dein Netzwerk sieht deine Meldung, sobald dein Handy wieder Netz hat. Die Uhrzeit von jetzt wird mitgeschickt.'))
                : switch (code) {
              'ok' => tr('Grün ist gemeldet.'),
              'problem' => tr('Jemand meldet sich gleich bei dir.'),
              _ => tr('Alle in deinem Netzwerk werden alarmiert, mit deinem Standort.'),
            },
            textAlign: TextAlign.center,
            style: TextStyle(color: white.withValues(alpha: .9), fontSize: 17, height: 1.4),
          ),
          const Spacer(),
          if (code == 'alarm') ...[
            SizedBox(
              width: double.infinity,
              height: 62,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: white, foregroundColor: const Color(0xFFC0281F)),
                onPressed: () => callNumber(phone),
                icon: const Icon(Icons.call_rounded),
                label: Text(tr('Rettung 144 anrufen'), style: const TextStyle(fontSize: 19)),
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Schließen'), style: const TextStyle(color: white, fontSize: 17)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Der Slider: Knopf links, rechts davon Grün, Gelb, Rot. Rot liegt ganz außen, damit es nicht
/// aus Versehen passiert. Loslassen in einer Farbe meldet sie, sonst springt der Knopf zurück.
class CodeSlider extends StatefulWidget {
  final ValueChanged<String> onPicked;
  final double height;
  const CodeSlider({super.key, required this.onPicked, this.height = 86});

  @override
  State<CodeSlider> createState() => _CodeSliderState();
}

class _CodeSliderState extends State<CodeSlider> with SingleTickerProviderStateMixin {
  static const _codes = ['ok', 'problem', 'alarm'];
  static const _startFlex = .8;
  double _x = 0; // Position des Knopfs (linker Rand) in Pixeln
  String? _zone;
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  double _from = 0;

  @override
  void initState() {
    super.initState();
    _back.addListener(() => setState(() => _x = _from * (1 - Curves.easeOut.transform(_back.value))));
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  String? _zoneAt(double center, double width) {
    final unit = width / (_startFlex + 3);
    final start = unit * _startFlex;
    if (center < start + unit * .15) return null;
    final i = ((center - start) / unit).floor().clamp(0, 2);
    return _codes[i];
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    final pad = 7.0;
    final knob = h - 2 * pad;
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final maxX = w - knob - 2 * pad;
      void move(double dx) {
        final x = (_x + dx).clamp(0.0, maxX);
        final z = _zoneAt(x + pad + knob / 2, w);
        if (z != _zone) HapticFeedback.selectionClick();
        setState(() {
          _x = x;
          _zone = z;
        });
      }

      void release() {
        final z = _zone;
        if (z != null) {
          HapticFeedback.mediumImpact();
          widget.onPicked(z);
        }
        _from = _x;
        _zone = null;
        _back.forward(from: 0);
      }

      Widget seg(String code, String label) {
        final on = _zone == code;
        final dim = _zone != null && !on;
        return Expanded(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: dim ? .45 : 1,
            child: Container(
              color: DailyColors.of(code),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              // Große Schrift (einfache App) oder schmales Handy: lieber etwas kleiner als abgeschnitten
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(color: code == 'problem' ? DailyColors.problemInk : Colors.white, fontWeight: FontWeight.w800, fontSize: on ? 18.5 : 17)),
              ),
            ),
          ),
        );
      }

      return Semantics(
        label: tr('Check-in melden: Gut, Problem oder Alarm'),
        child: GestureDetector(
          onHorizontalDragUpdate: (d) => move(d.delta.dx),
          onHorizontalDragEnd: (_) => release(),
          onHorizontalDragCancel: release,
          child: SizedBox(
            height: h,
            child: Stack(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(h / 2),
                child: Row(children: [
                  Expanded(flex: (_startFlex * 100).round(), child: Container(color: const Color(0xFF2A3330))),
                  Expanded(flex: 300, child: Row(children: [seg('ok', tr('Gut')), seg('problem', tr('Problem')), seg('alarm', tr('Alarm'))])),
                ]),
              ),
              Positioned(
                left: pad + _x,
                top: pad,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: knob,
                  height: knob,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 18, offset: Offset(0, 6))],
                    border: _zone == null ? null : Border.all(color: DailyColors.of(_zone!), width: 4),
                  ),
                  alignment: Alignment.center,
                  child: Text(_zone == null ? '👉' : DailyColors.emoji(_zone!), style: TextStyle(fontSize: knob * .4)),
                ),
              ),
            ]),
          ),
        ),
      );
    });
  }
}

/// Gelb: „Was ist los?“ – Vorschläge antippen und/oder selbst schreiben. Zurück: der gewählte Text.
class DailyProblemSheet extends StatefulWidget {
  final List<String> problems;
  const DailyProblemSheet({super.key, required this.problems});

  @override
  State<DailyProblemSheet> createState() => DailyProblemSheetState();
}

class DailyProblemSheetState extends State<DailyProblemSheet> {
  final _picked = <String>{};
  final _text = TextEditingController();
  static const _emoji = ['📞', '🤒', '💊', '🛒', '😔'];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final problems = widget.problems.isEmpty
        ? [tr('Bitte ruft mich an'), tr('Mir geht\'s nicht gut'), tr('Medikamente'), tr('Brauche Einkauf'), tr('Bin traurig')]
        : widget.problems.map((p) => tr(p)).toList();
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(22, 0, 22, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFFFFF4D6), borderRadius: BorderRadius.circular(14)),
            child: Text('🟡 ${tr('Problem')}', style: const TextStyle(color: Color(0xFF9A6A00), fontWeight: FontWeight.w700, fontSize: 13)),
          ),
          const SizedBox(height: 12),
          Text(tr('Was ist los?'), style: theme.textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text(tr('Tippe an, was passt. Du kannst auch nichts auswählen.'), style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 10, children: [
            for (var i = 0; i < problems.length; i++)
              FilterChip(
                label: Text('${i < _emoji.length ? '${_emoji[i]} ' : ''}${problems[i]}', style: const TextStyle(fontSize: 16)),
                selected: _picked.contains(problems[i]),
                showCheckmark: false,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                selectedColor: const Color(0xFFFFF4D6),
                side: BorderSide(color: _picked.contains(problems[i]) ? DailyColors.problem : theme.colorScheme.outlineVariant, width: 2),
                onSelected: (on) => setState(() => on ? _picked.add(problems[i]) : _picked.remove(problems[i])),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            maxLength: 150,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: tr('Eigene Nachricht …'), counterText: ''),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: DailyColors.problem, foregroundColor: DailyColors.problemInk),
              onPressed: () => Navigator.pop(context, [..._picked, if (_text.text.trim().isNotEmpty) _text.text.trim()].join(', ')),
              child: Text(tr('Problem melden'), style: const TextStyle(fontSize: 18)),
            ),
          ),
          Center(child: TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Zurück')))),
        ]),
      ),
    );
  }
}

/// Rot: 5 Sekunden zum Abbrechen, dann geht der Alarm hinaus.
class DailyAlarmCountdown extends StatefulWidget {
  const DailyAlarmCountdown({super.key});

  @override
  State<DailyAlarmCountdown> createState() => DailyAlarmCountdownState();
}

class DailyAlarmCountdownState extends State<DailyAlarmCountdown> with SingleTickerProviderStateMixin {
  static const _secs = 5;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: _secs))
    ..addListener(() => setState(() {}))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) Navigator.pop(context, true);
    })
    ..forward();

  @override
  void initState() {
    super.initState();
    HapticFeedback.heavyImpact();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    final left = (_secs - (_c.value * _secs)).ceil().clamp(1, _secs);
    final nets = Api.instance.last?.networks.map((n) => n.name).join(', ') ?? '';
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE0463B), Color(0xFFA81F1A)]),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(children: [
              const SizedBox(height: 30),
              Text(tr('🔴 ALARM'), style: const TextStyle(color: white, fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 1.4)),
              const SizedBox(height: 10),
              Text(tr('Alarm wird gesendet in'), style: const TextStyle(color: white, fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(height: 30),
              SizedBox(
                width: 190,
                height: 190,
                child: Stack(fit: StackFit.expand, children: [
                  CircularProgressIndicator(value: 1 - _c.value, strokeWidth: 10, color: white, backgroundColor: white.withValues(alpha: .25)),
                  Center(child: Text('$left', style: const TextStyle(color: white, fontSize: 92, fontWeight: FontWeight.w800))),
                ]),
              ),
              const SizedBox(height: 30),
              Text(
                '${nets.isEmpty ? tr('An dein ganzes Netzwerk.') : tr('An alle in „{nets}“.', {'nets': nets})}\n${tr('📍 Dein Standort wird mitgeschickt.')}',
                textAlign: TextAlign.center,
                style: TextStyle(color: white.withValues(alpha: .92), fontSize: 16, height: 1.5),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 62,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: white, foregroundColor: const Color(0xFFC0281F)),
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(tr('✕ Abbrechen – war ein Versehen'), style: const TextStyle(fontSize: 19)),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 62,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: .22), foregroundColor: white),
                  onPressed: () => callNumber('144'),
                  icon: const Icon(Icons.call_rounded),
                  label: Text(tr('Rettung 144 anrufen'), style: const TextStyle(fontSize: 19)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
