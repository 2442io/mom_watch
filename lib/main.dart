import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'screens/child_home.dart';
import 'screens/pair_screen.dart';
import 'screens/traveler_home.dart';
import 'services/api.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('de_AT');
  await Api.instance.load();
  await initLocalNotifications();
  initPush();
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
          textTheme: base.textTheme.apply(fontSizeFactor: 1.15)),
      home: const Root(),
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
        : ChildHome(onUnpair: _changed);
  }
}
