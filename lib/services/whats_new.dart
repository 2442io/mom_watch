import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/palette.dart';
import '../screens/ui.dart';
import 'api.dart';
import 'i18n.dart';
import 'updater.dart';

/// „Was ist neu“: nach einem Update zeigt die App einmal, was dazugekommen ist.
///
/// Pflege: Bei jeder Version oben in [whatsNew] einen Eintrag ergänzen (Test prüft,
/// dass es einen für die Nummer aus VERSION gibt). Kurze Sätze für Nutzer, keine Technik.
/// Hat eine Version nichts Sichtbares (z. B. nur Server), bleibt `items` leer – dann kommt kein Fenster.
/// `senior: true` = gilt auch im Fokus Mode (Mama); nur solche Punkte sieht sie.
class NewItem {
  final String emoji;
  final String title;
  final String text;
  final bool senior;
  const NewItem(this.emoji, this.title, this.text, {this.senior = false});
}

class Release {
  final String version;
  final String date; // TT.MM.JJJJ
  final List<NewItem> items;
  const Release(this.version, this.date, this.items);
}

/// Neueste zuerst. Texte deutsch, die englische Fassung steht in i18n_en.dart.
List<Release> get whatsNew => [
      Release('0.41.0', '27.12.2026', [
        NewItem('📍', tr('Weg wird zuverlässiger aufgezeichnet'),
            tr('Ein kurzes Funkloch gleich nach dem Start konnte die Ortung für die ganze Tour abschalten. Das ist behoben.')),
        NewItem('🧾', tr('Fehler-Log'),
            tr('Fehlt ein Weg, zeigt die Karte das jetzt an. Unter Einstellungen › Fehler-Log steht, was los war, zum Teilen mit einem Tipp.')),
      ]),
      Release('0.40.3', '25.12.2026', []),
      Release('0.40.2', '25.12.2026', [
        NewItem('🔋', tr('Mom Watch braucht unterwegs weniger Akku'),
            tr('Bei ausgeschaltetem Bildschirm arbeitet die App nur noch, wenn es nötig ist. Noch sparsamer: beim Losgehen den Standort auf „alle 15 Min.“ stellen.')),
      ]),
      Release('0.40.1', '21.12.2026', [
        NewItem('🤕', tr('Weniger Fehlalarme bei der Sturzerkennung'),
            tr('Handy einstecken oder im Auto ablegen löst nicht mehr so leicht aus. Die App fragt erst nach einem echten Fall und wenn das Handy danach still liegt.')),
      ]),
      Release('0.40.0', '19.12.2026', [
        NewItem('🎁', tr('Neuerungen auf einen Blick'),
            tr('Nach jedem Update zeigt dir Mom Watch kurz, was dazugekommen ist. Jederzeit wieder unter Einstellungen › Was ist neu.')),
      ]),
      Release('0.39.0', '18.12.2026', [
        NewItem('👣', tr('Schritte nur unterwegs'),
            tr('Schritte werden nur noch gezählt, solange du selbst „unterwegs“ gemeldet bist. Sonst zählt die App nie mit.')),
      ]),
      Release('0.38.2', '17.12.2026', [
        NewItem('🗺️', tr('Vom Verlauf direkt zum Weg'),
            tr('Einträge mit gespeicherter Route zeigen „Weg“. Antippen öffnet gleich die Karte.')),
      ]),
      Release('0.38.1', '17.12.2026', [
        NewItem('🔔', tr('Lauter Alarm leichter einstellen'),
            tr('Jede Zeile unter Einstellungen › Lauter Alarm öffnet direkt die passende Android-Einstellung.')),
      ]),
      Release('0.38.0', '17.12.2026', [
        NewItem('🧭', tr('„Ich bin unterwegs“ kürzer'),
            tr('Die Aktivitäten stehen in drei Reihen zum seitlichen Wischen. Die zuletzt genutzte ist schon ausgewählt, fast alles passt auf einen Bildschirm.')),
      ]),
      Release('0.37.0', '17.12.2026', [
        NewItem('⚙️', tr('Einstellungen aufgeräumt'),
            tr('In Gruppen geordnet: Du, Alarme auf diesem Handy, Auf Tour und App. „System“ heißt jetzt „Admin“.')),
      ]),
      Release('0.36.0', '16.12.2026', [
        NewItem('🔋', tr('Akku und Schritte pro Tour'),
            tr('Im Verlauf steht bei jeder Tour, wie viel Akku sie gekostet hat und wie viele Schritte es waren.')),
        NewItem('📊', tr('Schritte-Statistik'),
            tr('Schritte pro Tag, Woche, Monat und Jahr, für dich und dein Netzwerk. Zu finden auf der Übersicht.')),
      ]),
    ];

/// „0.38.2“ < „0.40.0“: Versionsnummern teilweise vergleichen.
int compareVersions(String a, String b) {
  List<int> p(String v) => v.split('.').map((x) => int.tryParse(x) ?? 0).toList();
  final x = p(a), y = p(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

/// Was seit [seen] dazugekommen ist, bis einschließlich [current]. Neueste zuerst, leere Versionen weg.
/// [seen] == '' heißt: Version davor unbekannt (Update von einer App ohne diese Funktion) → nur [current].
List<Release> releasesSince(String seen, String current, {bool senior = false, List<Release>? all}) {
  final out = <Release>[];
  for (final r in all ?? whatsNew) {
    if (compareVersions(r.version, current) > 0) continue;
    if (seen.isEmpty ? compareVersions(r.version, current) != 0 : compareVersions(r.version, seen) <= 0) continue;
    final items = senior ? r.items.where((i) => i.senior).toList() : r.items;
    if (items.isNotEmpty) out.add(Release(r.version, r.date, items));
  }
  return out;
}

const String _seenKey = 'whats_new_seen';

/// Beim App-Start einmal: frische Installation merkt sich die aktuelle Version (kein Fenster).
/// War das Handy schon gekoppelt, kommt die App von einer älteren Version → beim nächsten Mal zeigen.
Future<void> initWhatsNew() async {
  if (kBuild <= 0) return;
  final p = await SharedPreferences.getInstance();
  if (p.containsKey(_seenKey)) return;
  await p.setString(_seenKey, Api.instance.paired ? '' : kVersion);
}

bool _open = false;

/// Nach einem Update einmal das Fenster zeigen. Gibt true zurück, wenn es gezeigt wurde.
Future<bool> maybeShowWhatsNew(GlobalKey<NavigatorState> nav) async {
  if (_open || kBuild <= 0 || !Api.instance.paired) return false;
  _open = true; // gleich sperren: appState meldet sich oft mehrmals kurz hintereinander
  try {
    final p = await SharedPreferences.getInstance();
    final seen = p.getString(_seenKey);
    if (seen == null || (seen.isNotEmpty && compareVersions(seen, kVersion) >= 0)) return false;
    final list = releasesSince(seen, kVersion, senior: Api.instance.role == 'mama');
    await p.setString(_seenKey, kVersion);
    final ctx = nav.currentContext;
    if (list.isEmpty || ctx == null || !ctx.mounted) return false;
    final all = await showModalBottomSheet<bool>(
      context: ctx,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => WhatsNewSheet(releases: list),
    );
    if (all == true && nav.currentState != null) {
      await nav.currentState!.push(MaterialPageRoute(builder: (_) => const WhatsNewScreen()));
    }
    return true;
  } finally {
    _open = false;
  }
}

/// Ein Punkt: großes Emoji, fetter Titel, ein, zwei Sätze.
class NewItemRow extends StatelessWidget {
  final NewItem item;
  const NewItemRow(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.brand.withValues(alpha: .10), borderRadius: BorderRadius.circular(14)),
          child: Text(item.emoji, style: const TextStyle(fontSize: 22)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(item.text, style: TextStyle(color: p.muted, height: 1.35)),
          ]),
        ),
      ]),
    );
  }
}

/// Das Fenster nach dem Update. Höchstens 4 Punkte, der Rest über „Alles anzeigen“.
class WhatsNewSheet extends StatelessWidget {
  final List<Release> releases;
  const WhatsNewSheet({super.key, required this.releases});

  static const int maxItems = 4;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final items = [for (final r in releases) ...r.items];
    final shown = items.take(maxItems).toList();
    final more = items.length - shown.length;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .85),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: p.brandGradient),
                child: const Icon(Icons.auto_awesome_rounded, size: 38, color: Colors.white),
              ),
            ),
            const SizedBox(height: 16),
            Text(tr('Was ist neu'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(tr('Mom Watch ist jetzt auf {v}.', {'v': appVersionLabel}),
                textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
            const SizedBox(height: 14),
            for (final i in shown) NewItemRow(i),
            if (more > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(more == 1 ? tr('und 1 weitere Neuerung') : tr('und {n} weitere Neuerungen', {'n': more}),
                    textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
              ),
            const SizedBox(height: 18),
            BrandButton(label: tr('Alles klar'), icon: Icons.check_rounded, height: 56, onPressed: () => Navigator.pop(context, false)),
            const SizedBox(height: 6),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Alle Neuerungen anzeigen'))),
          ]),
        ),
      ),
    );
  }
}

/// Einstellungen › Was ist neu: alle Versionen, neueste oben.
class WhatsNewScreen extends StatelessWidget {
  const WhatsNewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final list = whatsNew.where((r) => r.items.isNotEmpty && (kBuild <= 0 || compareVersions(r.version, kVersion) <= 0)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Was ist neu'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final (n, r) in list.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(r.version, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 8),
                    if (n == 0 && r.version == kVersion) Pill(tr('deine Version'), color: p.ok),
                    const Spacer(),
                    Text(r.date, style: TextStyle(color: p.muted)),
                  ]),
                  const SizedBox(height: 4),
                  for (final i in r.items) NewItemRow(i),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
