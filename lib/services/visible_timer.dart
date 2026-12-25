import 'dart:async';

import 'package:flutter/widgets.dart';

/// Ist die App gerade zu sehen? Während einer Tour hält der Standort-Dienst die App auch bei
/// ausgeschaltetem Bildschirm wach – alles, was nur der Anzeige dient, muss dann selbst Pause machen.
class AppVisible with WidgetsBindingObserver {
  AppVisible._() {
    // auch in Hintergrund-Isolaten (Push, Akku-Meldung), dort gibt es sonst keine Bindung
    final b = WidgetsFlutterBinding.ensureInitialized();
    _now.value = _visible(b.lifecycleState);
    b.addObserver(this);
  }
  static AppVisible? _it;
  static final _now = ValueNotifier<bool>(true);

  /// Sichtbar ja/nein, auch zum Beobachten.
  static ValueNotifier<bool> get now {
    _it ??= AppVisible._();
    return _now;
  }

  // „inactive“ heißt noch sichtbar (z. B. geteilter Bildschirm oder Benachrichtigungsleiste offen)
  static bool _visible(AppLifecycleState? s) => s == null || s == AppLifecycleState.resumed || s == AppLifecycleState.inactive;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _now.value = _visible(state);
}

/// Wie Timer.periodic, läuft aber nur, solange die App zu sehen ist.
///
/// [catchUp]: beim Zurückkommen sofort einmal auslösen. [onHidden]: läuft stattdessen im Hintergrund,
/// alle [hiddenEvery] – nur für Dinge, die auch ohne Bildschirm passieren müssen.
class VisibleTimer {
  final Duration every;
  final void Function() onTick;
  final bool catchUp;
  final Duration hiddenEvery;
  final void Function()? onHidden;
  Timer? _t;

  VisibleTimer(this.every, this.onTick, {this.catchUp = true, this.hiddenEvery = const Duration(minutes: 1), this.onHidden}) {
    AppVisible.now.addListener(_changed);
    _start();
  }

  void _changed() {
    _start();
    if (AppVisible.now.value && catchUp) onTick();
  }

  void _start() {
    _t?.cancel();
    _t = null;
    if (AppVisible.now.value) {
      _t = Timer.periodic(every, (_) => onTick());
    } else if (onHidden != null) {
      _t = Timer.periodic(hiddenEvery, (_) => onHidden!());
    }
  }

  void cancel() {
    _t?.cancel();
    _t = null;
    AppVisible.now.removeListener(_changed);
  }
}
