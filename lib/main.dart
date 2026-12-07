import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'firebase_config.dart';
import 'screens/child_home.dart';
import 'screens/setup_screen.dart';
import 'screens/traveler_home.dart';
import 'services/family_service.dart';
import 'services/models.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('de_AT');
  if (firebaseConfigured) {
    await Firebase.initializeApp(options: firebaseOptions);
    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      await initLocalNotifications();
    }
  }
  runApp(const MomWatchApp());
}

class MomWatchApp extends StatelessWidget {
  const MomWatchApp({super.key});

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
      useMaterial3: true,
    );
    return MaterialApp(
      title: 'Mom Watch',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        textTheme: base.textTheme.apply(fontSizeFactor: 1.15),
      ),
      home: firebaseConfigured ? const Root() : const NotConfiguredScreen(),
    );
  }
}

class NotConfiguredScreen extends StatelessWidget {
  const NotConfiguredScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Firebase ist noch nicht eingerichtet.\n\n'
              'Bitte die Werte in lib/firebase_config.dart eintragen '
              '(siehe README).',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20),
            ),
          ),
        ),
      );
}

class Root extends StatefulWidget {
  const Root({super.key});

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await FamilyService.instance.ensureSignedIn();
      final p = await FamilyService.instance.loadProfile();
      if (p != null) {
        listenForeground();
        // Web (iPhone): Push erst nach Knopfdruck, sonst blockt Safari.
        if (!kIsWeb) setupPush();
      }
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Keine Verbindung:\n$_error', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Nochmal')),
            ]),
          ),
        ),
      );
    }
    final p = FamilyService.instance.profile;
    if (p == null) return SetupScreen(onDone: _load);
    return p.role == Role.traveler
        ? TravelerHome(onLeave: _load)
        : ChildHome(onLeave: _load);
  }
}
