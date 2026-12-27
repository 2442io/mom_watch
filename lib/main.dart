import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'screens/child_home.dart';
import 'screens/keyboard_guard.dart';
import 'screens/daily_board.dart';
import 'screens/daily_checkin_screen.dart';
import 'screens/networks_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/pair_screen.dart';
import 'screens/senior.dart';
import 'screens/traveler_home.dart';
import 'services/api.dart';
import 'services/app_log.dart';
import 'services/models.dart';
import 'services/battery_service.dart';
import 'services/i18n.dart';
import 'services/notification_service.dart';
import 'services/loud_alarm.dart';
import 'services/outbox.dart';
import 'services/safe_zones.dart';
import 'services/update_notice.dart';
import 'services/whats_new.dart';
import 'services/updater.dart';
import 'services/visible_timer.dart';
import 'services/fall_detector.dart';
import 'screens/fall_screen.dart';

/// Für Bildschirme, die sich von selbst öffnen (täglicher Check-in).
final appNavigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLog.init(); // zuerst, damit auch Fehler beim Start im Log stehen
  AppLog.info('App', 'Gestartet: $appVersionLabel, ${defaultTargetPlatform.name}');
  AppVisible.now.addListener(() => AppLog.info('App', AppVisible.now.value ? 'Sichtbar' : 'Im Hintergrund'));
  await I18n.load();
  await Api.instance.load();
  Api.instance.registerOutbox();
  await Outbox.load(); // ohne Netz gespeicherte Meldungen
  await SafeZones.load(); // sichere Orte (nur auf diesem Handy)
  await FallDetector.load(); // Sturzerkennung (Einstellung)
  FallDetector.onFall = () => FallAlarm.trigger(appNavigator);
  await initLocalNotifications();
  initPush();
  initBatteryWatch();
  await Api.instance.warmStart(); // letzter Stand sofort sichtbar, auch ohne Verbindung
  await initWhatsNew(); // „Was ist neu“: frische Installation zeigt nichts, ein Update schon
  runApp(const MomWatchApp());
}

/// Aussehen: Inter, Smaragd-Grün, weiche Flächen ohne Rahmen, große Rundungen, sanfte Übergänge.
ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final p = dark ? const Color(0xFF3CCB9A) : const Color(0xFF0E7A5A);
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF0E7A5A), brightness: b).copyWith(
    primary: p,
    onPrimary: dark ? const Color(0xFF062118) : Colors.white,
    primaryContainer: dark ? const Color(0xFF16302A) : const Color(0xFFE2F4EC),
    onPrimaryContainer: dark ? const Color(0xFFB9F0D9) : const Color(0xFF0A5A42),
    secondary: dark ? const Color(0xFFFFA94D) : const Color(0xFFD9730D),
    surface: dark ? const Color(0xFF0E1412) : const Color(0xFFF3F5F2),
    onSurface: dark ? const Color(0xFFEFF5F1) : const Color(0xFF101814),
    onSurfaceVariant: dark ? const Color(0xFF94A39A) : const Color(0xFF66736C),
    surfaceContainerLowest: dark ? const Color(0xFF18211D) : Colors.white,
    surfaceContainerLow: dark ? const Color(0xFF151D1A) : const Color(0xFFF8FAF7),
    surfaceContainer: dark ? const Color(0xFF1B2420) : const Color(0xFFEEF2EE),
    surfaceContainerHighest: dark ? const Color(0xFF26312C) : const Color(0xFFE8EDE9),
    outline: dark ? const Color(0xFF3A4741) : const Color(0xFFCBD3CE),
    outlineVariant: dark ? const Color(0xFF26312C) : const Color(0xFFE6EAE6),
    error: dark ? const Color(0xFFFF6B60) : const Color(0xFFD93A32),
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: 'Inter', fontFamilyFallback: const ['NotoColorEmoji']);
  final t = base.textTheme;
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: t.copyWith(
      displaySmall: t.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1),
      headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.8),
      headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.5),
      titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.3),
      titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w600, fontSize: 17),
      bodyLarge: t.bodyLarge?.copyWith(fontSize: 17, height: 1.4),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 15.5, height: 1.4),
      labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w600, fontSize: 15.5),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w800, fontSize: 24, letterSpacing: -.6, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 7),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26), side: dark ? BorderSide(color: scheme.outlineVariant) : BorderSide.none),
      shadowColor: const Color(0x220B2A1F),
    ),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 2), minVerticalPadding: 10),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
          minimumSize: const Size(64, 54), shape: const StadiumBorder(), textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700, fontSize: 16.5)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 50),
          shape: const StadiumBorder(),
          side: BorderSide(color: scheme.outline.withValues(alpha: .6)),
          textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 15.5)),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: const StadiumBorder())),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: const StadiumBorder(),
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      extendedTextStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700, fontSize: 16.5),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: scheme.surfaceContainer,
      selectedColor: scheme.primaryContainer,
      labelStyle: TextStyle(fontFamily: 'Inter', fontFamilyFallback: const ['NotoColorEmoji'], fontWeight: FontWeight.w600, color: scheme.onSurface),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: const StadiumBorder(),
        selectedBackgroundColor: scheme.primary,
        selectedForegroundColor: scheme.onPrimary,
        side: BorderSide(color: scheme.outlineVariant),
        textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      backgroundColor: scheme.surfaceContainerLowest,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: const StadiumBorder(),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
          fontFamily: 'Inter',
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant)),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? scheme.onPrimaryContainer : scheme.onSurfaceVariant)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700, fontSize: 21, color: scheme.onSurface, letterSpacing: -.3),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFFEFF5F1) : const Color(0xFF14201B),
      contentTextStyle: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w500, color: dark ? const Color(0xFF101814) : Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary, linearTrackColor: scheme.surfaceContainerHighest),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.outlineVariant)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.outlineVariant)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.primary, width: 2)),
    ),
  );
}

class MomWatchApp extends StatelessWidget {
  const MomWatchApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Sprache umgeschaltet: alles neu aufbauen (Root mit neuem Schlüssel)
    return ValueListenableBuilder<String>(
      valueListenable: I18n.lang,
      builder: (context, lang, _) => MaterialApp(
        title: 'Mom Watch',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        navigatorKey: appNavigator,
        // hängender Tastatur-Abstand (Samsung) schneidet sonst Seiten ab
        // Einfache App (Mama): Schrift und Icons überall groß, auch auf Seiten darüber
        builder: (context, child) => ValueListenableBuilder<bool>(
          valueListenable: Api.seniorMode,
          builder: (context, senior, _) => SeniorScope(on: senior, child: KeyboardGuard(child: child ?? const SizedBox())),
        ),
        home: Root(key: ValueKey(lang)),
      ),
    );
  }
}

class Root extends StatefulWidget {
  const Root({super.key});

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> with WidgetsBindingObserver {
  StreamSubscription<String>? _taps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    dailyState.addListener(_daily);
    _taps = notificationTaps.listen(_tapped);
    appState.addListener(_update);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _daily();
      // Durch Antippen einer Meldung gestartet, oder die Erinnerung läutet gerade
      final tap = await takeLaunchTap();
      if (tap != null) {
        _tapped(tap);
      } else {
        _ifRinging();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    dailyState.removeListener(_daily);
    appState.removeListener(_update);
    _taps?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App wieder vorne: Zustand holen; fälliger Termin öffnet den Check-in (_daily)
    if (state == AppLifecycleState.resumed && Api.instance.paired) {
      Api.instance.state().then((_) {}, onError: (_) {});
      _ifRinging();
      // App geöffnet: Alarm über andere ist gesehen, Ton aus. Mamas Wecker und der eigene Check-in
      // läuten weiter, bis sie bestätigt bzw. gemeldet haben.
      if (Api.instance.role != 'mama') {
        dailyRinging().then((r) {
          if (!r) AlarmSetup.stopSound();
        });
      }
    }
  }

  /// Meldung angetippt: eigener Check-in → gleich der Bildschirm mit dem Slider,
  /// Meldung über andere → Reiter „Check-in“.
  void _tapped(String what) {
    if (!Api.instance.paired) return;
    final nav = appNavigator.currentState;
    if (what == tapUpdate) {
      openUpdateFromTap(appNavigator);
    } else if (what == tapDaily) {
      if (nav != null) openDailyNow(nav);
    } else if (what == tapCheckin && Api.instance.role != 'mama') {
      nav?.popUntil((r) => r.isFirst);
      homeTab.value = 1;
    } else if (what == tapChat && Api.instance.role != 'mama') {
      nav?.popUntil((r) => r.isFirst);
      homeTab.value = 2;
    } else if (what.startsWith(tapTrip)) {
      // „Anna ist unterwegs“ & Co.: gleich die Tour mit „Gesehen“ / „Ich kümmere mich“.
      // Eigene Tour (oder Mama): Startseite, dort stehen „Bin zurück“ und „Verlängern“.
      final id = what.substring(tapTrip.length);
      nav?.popUntil((r) => r.isFirst);
      if (Api.instance.role == 'mama' || Api.instance.last?.checkin?.id == id) {
        homeTab.value = 0;
      } else {
        nav?.push(MaterialPageRoute(builder: (_) => TripConfirmScreen(checkinId: id)));
      }
    } else if (what == tapHome) {
      nav?.popUntil((r) => r.isFirst);
      homeTab.value = 0;
    }
  }

  /// Neue Version am Server: einmal pro Version aktiv fragen (nicht während eine Erinnerung läutet).
  /// Vorher: nach einem Update einmal „Was ist neu“ zeigen (auch bei Mama, dort nur ihre Punkte).
  void _update() {
    final s = appState.value;
    if (s == null || dailyState.value?.open != null) return;
    Future.delayed(const Duration(seconds: 2), () async {
      if (dailyState.value?.open != null) return;
      if (await maybeShowWhatsNew(appNavigator)) return;
      if (Api.instance.role != 'mama') await maybePromptUpdate(appNavigator, appState.value);
    });
  }

  /// Läutet die Erinnerung (lokaler Wecker), auch ohne Netz gleich den Check-in zeigen.
  Future<void> _ifRinging() async {
    if (!Api.instance.paired || !await dailyRinging()) return;
    final answered = lastDailyAnswer;
    if (answered != null && DateTime.now().difference(answered).inMinutes < 2) return;
    final nav = appNavigator.currentState;
    if (nav != null) openDailyNow(nav);
  }

  /// Täglicher Check-in: Wecker für die nächsten Termine stellen und bei fälligem Termin
  /// den Vollbild-Check-in öffnen.
  void _daily() {
    final d = dailyState.value;
    scheduleDailyAlarms(d?.upcoming ?? const []);
    if (d?.open == null) return;
    final nav = appNavigator.currentState;
    if (nav != null) maybeShowDaily(nav, d);
  }

  void _changed() {
    setState(() {});
    if (Api.instance.paired) {
      initPush();
      initBatteryWatch();
      Api.instance.e2eRegister();
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = Api.instance;
    if (!api.paired) return PairScreen(onDone: _changed);
    return api.role == 'mama'
        ? TravelerHome(onUnpair: _changed)
        : HomeShell(onUnpair: _changed);
  }
}

/// Unten fünf Bereiche: Übersicht, Check-in, Chat, Netzwerke, Einstellungen (Statistik über Übersicht und Einstellungen).
/// Reiter wechseln sofort (oft benutzt, also ohne Animation).
class HomeShell extends StatefulWidget {
  final VoidCallback onUnpair;
  const HomeShell({super.key, required this.onUnpair});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final _visited = <int>{0, homeTab.value};

  void _tab() => setState(() => _visited.add(homeTab.value));

  @override
  void initState() {
    super.initState();
    homeTab.addListener(_tab);
  }

  @override
  void dispose() {
    homeTab.removeListener(_tab);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = homeTab.value;
    final pages = [
      ChildHome(onUnpair: widget.onUnpair),
      _visited.contains(1) ? const DailyHomeScreen() : const SizedBox(),
      _visited.contains(2) ? const ChatListScreen() : const SizedBox(),
      _visited.contains(3) ? const NetworksScreen() : const SizedBox(),
      SettingsScreen(onUnpair: widget.onUnpair),
    ];
    return Scaffold(
      body: IndexedStack(index: i, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        animationDuration: Duration.zero,
        onDestinationSelected: (n) => homeTab.value = n,
        destinations: [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: tr('Übersicht')),
          NavigationDestination(
            icon: ValueListenableBuilder<AppState?>(
              valueListenable: appState,
              builder: (_, s, __) {
                final n = dailyBadge(s);
                return Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.check_circle_outline_rounded));
              },
            ),
            selectedIcon: const Icon(Icons.check_circle_rounded),
            label: tr('Check-in'),
          ),
          NavigationDestination(
            icon: ValueListenableBuilder<int>(
              valueListenable: chatUnread,
              builder: (_, n, __) => Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.chat_bubble_outline_rounded)),
            ),
            selectedIcon: const Icon(Icons.chat_bubble_rounded),
            label: tr('Chat'),
          ),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: tr('Netzwerke')),
          NavigationDestination(
            icon: ValueListenableBuilder<AppState?>(
              valueListenable: appState,
              builder: (_, s, __) => Badge(isLabelVisible: updateAvailable(s?.update), child: const Icon(Icons.settings_outlined)),
            ),
            selectedIcon: const Icon(Icons.settings_rounded),
            label: tr('Einstellungen'),
          ),
        ],
      ),
    );
  }
}
