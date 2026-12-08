import 'package:flutter/material.dart';

import 'screens/child_home.dart';
import 'screens/networks_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/pair_screen.dart';
import 'screens/traveler_home.dart';
import 'services/api.dart';
import 'services/i18n.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await I18n.load();
  await Api.instance.load();
  await initLocalNotifications();
  initPush();
  runApp(const MomWatchApp());
}

/// Farben wie im Web: ruhiges Grün, warmer Hintergrund, große runde Flächen.
ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF1E6B52),
    brightness: b,
  ).copyWith(
    primary: dark ? const Color(0xFF5CC29B) : const Color(0xFF1E6B52),
    onPrimary: dark ? const Color(0xFF0D241B) : Colors.white,
    primaryContainer: dark ? const Color(0xFF1C3329) : const Color(0xFFE3F0EA),
    onPrimaryContainer: dark ? const Color(0xFFBFEBD8) : const Color(0xFF145A44),
    surface: dark ? const Color(0xFF141513) : const Color(0xFFF6F4EF),
    surfaceContainerLowest: dark ? const Color(0xFF1D1F1C) : Colors.white,
    surfaceContainerHighest: dark ? const Color(0xFF262925) : const Color(0xFFF1EFE9),
    outlineVariant: dark ? const Color(0xFF30332E) : const Color(0xFFE6E2D9),
    error: dark ? const Color(0xFFFF6B5E) : const Color(0xFFC4302B),
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final round = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: base.textTheme.apply(fontSizeFactor: 1.12),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, fontSize: 24, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24), side: BorderSide(color: scheme.outlineVariant)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52), shape: round, textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48), shape: round, side: BorderSide(color: scheme.outlineVariant)),
    ),
    chipTheme: base.chipTheme.copyWith(shape: const StadiumBorder(), side: BorderSide.none),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      indicatorColor: scheme.primaryContainer,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.outlineVariant)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.outlineVariant)),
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

class _RootState extends State<Root> {
  void _changed() {
    setState(() {});
    if (Api.instance.paired) initPush();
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

/// Unten vier Bereiche wie im Web: Übersicht, Netzwerke, Statistik, Einstellungen.
/// Reiter wechseln sofort (oft benutzt, also ohne Animation).
class HomeShell extends StatefulWidget {
  final VoidCallback onUnpair;
  const HomeShell({super.key, required this.onUnpair});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _i = 0;
  final _visited = <int>{0};

  @override
  Widget build(BuildContext context) {
    final pages = [
      ChildHome(onUnpair: widget.onUnpair),
      _visited.contains(1) ? const ChatListScreen() : const SizedBox(),
      _visited.contains(2) ? const NetworksScreen() : const SizedBox(),
      _visited.contains(3) ? const StatsScreen() : const SizedBox(),
      SettingsScreen(onUnpair: widget.onUnpair),
    ];
    return Scaffold(
      body: IndexedStack(index: _i, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        animationDuration: Duration.zero,
        onDestinationSelected: (i) => setState(() {
          _i = i;
          _visited.add(i);
        }),
        destinations: [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: tr('Übersicht')),
          NavigationDestination(
            icon: ValueListenableBuilder<int>(
              valueListenable: chatUnread,
              builder: (_, n, __) => Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.chat_bubble_outline_rounded)),
            ),
            selectedIcon: const Icon(Icons.chat_bubble_rounded),
            label: tr('Chat'),
          ),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: tr('Netzwerke')),
          NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights_rounded), label: tr('Statistik')),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings_rounded), label: tr('Einstellungen')),
        ],
      ),
    );
  }
}
