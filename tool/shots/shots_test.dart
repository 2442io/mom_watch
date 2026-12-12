// Bildschirmfotos der App für Christoph (nicht Teil von CI):
//   flutter test tool/shots/shots_test.dart   → build/shots/*.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mom_watch/main.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/screens/child_home.dart';
import 'package:mom_watch/screens/scenes.dart';
import 'package:mom_watch/screens/help_screen.dart';
import 'package:mom_watch/screens/trip_new_screen.dart';
import 'package:mom_watch/screens/chat_screen.dart';
import 'package:mom_watch/screens/pair_screen.dart';
import 'package:mom_watch/screens/senior.dart';
import 'package:mom_watch/screens/networks_screen.dart';
import 'package:mom_watch/services/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.view(Uint8List.fromList(File(f).readAsBytesSync()).buffer)));
  }
  await l.load();
}

final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
Map<String, dynamic> trip(String id, String who, String act, String title, int startAgoMin, int leftMin,
        {String status = 'active', List acks = const [], String? phone, String nets = 'Familie'}) =>
    {
      'id': id, 'activity': act, 'traveler': who, 'traveler_phone': phone ?? '+43 660 1234', 'status': status,
      'started_at': now - startAgoMin * 60, 'deadline': now + leftMin * 60, 'extensions': 0, 'acks': acks,
      'title': title, 'networks': [nets], 'escalate_at': now + leftMin * 60 + 300, 'link': 'https://komoot.com/tour/1',
    };

Map<String, dynamic> state({bool busy = true, bool mine = true}) => {
      'now': now,
      'me': {'id': 'me', 'name': 'Christoph Muster', 'role': 'kind', 'phone': '', 'is_admin': true},
      'family': [], 'push': true, 'chat_unread': 3,
      'server': {'release': '0.14.0', 'version': 'v50'},
      'checkin': mine ? trip('m1', 'Christoph', 'wandern', 'Hochschwab über die Häuselalm', 150, 95, nets: 'Wanderfreunde') : null,
      'networks': [
        {'id': 'n1', 'name': 'Familie', 'role': 'founder', 'size': 5},
        {'id': 'n2', 'name': 'Wanderfreunde', 'role': 'member', 'size': 4},
      ],
      'invites': busy ? [{'id': 'i1', 'network': 'Laufgruppe', 'by': 'Anna', 'at': now}] : [],
      'open': busy
          ? [
              trip('o1', 'Mama', 'spazieren', '', 40, 20, acks: [{'id': 'b', 'name': 'Bruder'}]),
              trip('o2', 'Anna', 'rad', 'Runde um den Neusiedler See', 120, 8, nets: 'Wanderfreunde'),
            ]
          : [],
      'recent': [
        {...trip('r1', 'Mama', 'einkaufen', '', 60 * 26, -60 * 25, status: 'done'), 'ended_at': now - 60 * 60 * 25},
        {...trip('r2', 'Bruder', 'reise', 'Wien – Graz', 60 * 50, -60 * 46, status: 'done'), 'ended_at': now - 60 * 60 * 46},
      ],
    };

Future<Map<String, dynamic>> mock(String m, String path, Map<String, dynamic>? b, {bool busy = true, bool mine = true}) async {
  if (path == '/state') return state(busy: busy, mine: mine);
  if (path == '/chats') {
    return {
      'chats': [
        {'key': 'n-n1', 'kind': 'n', 'name': 'Familie', 'unread': 2, 'last': 'Bin gut angekommen 😊', 'last_from': 'Mama', 'at': now - 300},
        {'key': 'p-a', 'kind': 'p', 'name': 'Anna', 'unread': 1, 'last': 'Samstag 8 Uhr beim Parkplatz?', 'last_from': 'Anna', 'at': now - 3600},
        {'key': 'n-n2', 'kind': 'n', 'name': 'Wanderfreunde', 'unread': 0, 'last': 'Danke fürs Mitnehmen!', 'last_from': '', 'at': now - 86400},
        {'key': 'p-b', 'kind': 'p', 'name': 'Bruder', 'unread': 0, 'last': null, 'last_from': null, 'at': null},
      ]
    };
  }
  if (path.startsWith('/chats/')) {
    return {
      'messages': [
        {'id': '1', 'from': 'Mama', 'mine': false, 'text': 'Ich gehe jetzt zum Bäcker und dann noch kurz in den Park.', 'at': now - 3000},
        {'id': '2', 'from': 'Christoph', 'mine': true, 'text': 'Super, schönen Spaziergang! Meld dich, wenn du zurück bist 🙂', 'at': now - 2900},
        {'id': '3', 'from': 'Bruder', 'mine': false, 'text': 'Soll ich dich nachher abholen?', 'at': now - 2000},
        {'id': '4', 'from': 'Mama', 'mine': false, 'text': 'Bin gut angekommen 😊', 'at': now - 300},
        {'id': '5', 'from': 'Anna', 'mine': false, 'text': 'Hier die Route für Samstag', 'at': now - 200, 'file': {'id': '5', 'name': 'Hochschwab-Route.pdf', 'mime': 'application/pdf', 'size': 1450000, 'image': false}},
        {'id': '6', 'from': 'Christoph', 'mine': true, 'text': '👍🥾', 'at': now - 100},
      ],
      'reactions': {
        '2': [{'emoji': '❤️', 'count': 2, 'mine': false, 'names': ['Mama', 'Anna']}],
        '4': [{'emoji': '🙏', 'count': 1, 'mine': true, 'names': ['Christoph']}, {'emoji': '😊', 'count': 1, 'mine': false, 'names': ['Bruder']}],
        '5': [{'emoji': '👍', 'count': 3, 'mine': true, 'names': ['Christoph', 'Bruder', 'Mama']}],
      },
    };
  }
  if (path == '/networks') return {'networks': []};
  if (path == '/help') {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return {
      'admin': true,
      'inbox': [
        {'id': 'h1', 'question': 'Kann ich auch eine Tour für morgen schon vormerken?', 'from': 'Anna', 'at': now - 900, 'answer': null},
      ],
      'mine': [
        {'id': 'h2', 'question': 'Wie lade ich meinen Bruder ein?', 'at': now - 86400, 'answer': 'Netzwerke › Familie › Einladen, dann seine E-Mail eingeben.', 'by': 'Christoph'},
      ],
    };
  }
  return {};
}

/// Für Vorher-Bilder: einfache App ohne große Schrift.
bool noSenior = false;

Future<void> shot(WidgetTester t, String name, Widget w, {Brightness b = Brightness.light, Duration settle = const Duration(seconds: 2)}) async {
  final key = GlobalKey();
  await t.pumpWidget(RepaintBoundary(
    key: key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: b == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      // Einfache App (Mama): wie in der App groß (SeniorScope um den Navigator)
      builder: (context, child) => SeniorScope(on: Api.seniorMode.value && !noSenior, child: child!),
      home: w,
    ),
  ));
  for (var i = 0; i < 25; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.runAsync(() async {
    final ro = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await ro.toImage(pixelRatio: 2.5);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory('build/shots').createSync(recursive: true);
    File('build/shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 1));
}

/// Schriften, Datumsformate und Sprache für alle Bildschirmfoto-Tests.
Future<void> setUp() async {
  SharedPreferences.setMockInitialValues({});
  await _font('Inter', [for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/Inter-$w.otf']);
  await _font('MaterialIcons', ['/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  await _font('Roboto', ['/tmp/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf']);
  await _font('NotoColorEmoji', ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']);
  await initializeDateFormatting();
  I18n.lang.value = 'de';
}

void main() {
  setUpAll(setUp);

  testWidgets('shots', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.token = 'x';
    Api.mock = (m, p, b) => mock(m, p, b);
    await shot(t, '1-uebersicht', HomeShellForShots());
    await shot(t, '2-uebersicht-dunkel', HomeShellForShots(), b: Brightness.dark);
    Api.mock = (m, p, b) => mock(m, p, b, busy: false, mine: false);
    Api.instance.last = null;
    await shot(t, '3-uebersicht-ruhig', HomeShellForShots());
    Api.mock = (m, p, b) => mock(m, p, b);
    await shot(t, '4-unterwegs-melden', TripNewScreen(networks: [Network('n1', 'Familie', 'founder', 5), Network('n2', 'Wanderfreunde', 'member', 4)]));
    await shot(t, '5-chat', const ChatListScreen());
    await shot(t, '6-chat-familie', ChatScreen(chat: ChatInfo('n-n1', 'n', 'Familie', 0, null, null, null)));
    await shot(t, '7-anmelden', PairScreen(onDone: () {}));
    await shot(t, '8-netzwerke', const NetworksScreen());
    await shot(t, '10-hilfe', const HelpScreen());
    // Englische Fassungen für die Webseite
    I18n.lang.value = 'en';
    Api.mock = (m, p, b) => mock(m, p, b);
    await shot(t, 'en-1-uebersicht', HomeShellForShots());
    await shot(t, 'en-4-unterwegs-melden', TripNewScreen(networks: [Network('n1', 'Family', 'founder', 5), Network('n2', 'Hiking friends', 'member', 4)]));
    await shot(t, 'en-6-chat-familie', ChatScreen(chat: ChatInfo('n-n1', 'n', 'Family', 0, null, null, null)));
    await shot(t, 'en-10-hilfe', const HelpScreen());
    I18n.lang.value = 'de';
    await shot(t, '9-szenen', Scaffold(
      body: SafeArea(
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (k, n) in [('home', DateTime(2026, 1, 1, 12)), ('home', DateTime(2026, 1, 1, 22)), ('wandern', null), ('rad', null), ('spazieren', null), ('reise', null), ('garten', null), ('einkaufen', null), ('alarm', null), ('arzt', null)])
            Container(
              width: 128, height: 128,
              decoration: BoxDecoration(color: k == 'alarm' ? const Color(0xFFD9483B) : const Color(0xFF16805F), borderRadius: BorderRadius.circular(20)),
              child: StatusScene(kind: k, size: 128, now: n),
            ),
        ]),
      ),
    ));
  });
}

// ignore: non_constant_identifier_names
Widget HomeShellForShots() => HomeShell(onUnpair: () {});
