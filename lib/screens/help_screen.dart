import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/faq_search.dart';
import '../services/i18n.dart';
import 'palette.dart';
import 'ui.dart';

/// Häufige Fragen (zum Aufklappen). Texte auf Deutsch, Englisch über tr().
const helpFaq = <(String, String)>[
  ('Was ist der tägliche Check-in?',
      'Zu festen Zeiten (z. B. 9:00 und 20:00) meldet eine Person per Slider Grün (alles gut), Gelb (Problem) oder Rot (Alarm). Die Erinnerung läutet, bis ein Code kommt. Meldet sich jemand nicht, bekommt das Netzwerk nach der eingestellten Frist eine Meldung, nach der doppelten Frist einen Alarm.'),
  ('Wie richte ich den Check-in für Mama ein?',
      'Unten auf „Check-in“ tippen, dann „Einrichten“ und Mama auswählen. Zeiten, Tage und wer informiert wird einstellen und speichern. Das können Gründer und Moderatoren des Netzwerks. Mama bekommt eine Nachricht und ab dann die Erinnerung.'),
  ('Was passiert bei Gelb oder Rot?',
      'Gelb: Du kannst kurz sagen, was los ist (z. B. „Bitte ruft mich an“). Dein Netzwerk bekommt eine Meldung, einer tippt „Ich kümmere mich“. Rot: Nach 5 Sekunden zum Abbrechen bekommen alle einen Alarm mit deinem Standort, wie beim Notruf.'),
  ('Klingelt der Alarm auch, wenn das Handy lautlos ist?',
      'Ja, auf Android. Alarme (Zeit abgelaufen, Notruf, keine Rückmeldung, fälliger Check-in) klingeln wie ein Wecker und stellen die Wecker-Lautstärke selbst auf laut. Einmal einrichten: Einstellungen › „Lauter Alarm“, bei jedem orangen Punkt auf den Knopf tippen, dann „Jetzt testen“ bei Lautlos. Normale Meldungen bleiben leise. Auf dem iPhone (ntfy) geht das leider nicht.'),
  ('Was mache ich, wenn niemand meine Meldung bestätigt?',
      'Auf deiner Tour-Karte steht dann „Noch hat niemand bestätigt“ mit dem Knopf „Nochmal erinnern“ (ab 3 Minuten nach dem Melden, danach alle 5 Minuten). Alle, die noch nicht „Gesehen“ getippt haben, bekommen eine Meldung mit Ton, auf Android auch bei Lautlos. Nach 10 Minuten erinnert der Server sie außerdem von selbst.'),
  ('Wie sage ich Bescheid, dass ich unterwegs bin?',
      'Auf der Übersicht unten „Ich bin unterwegs“ antippen, Aktivität und Rückkehrzeit wählen, Netzwerke auswählen und melden. 15 Minuten vor Ablauf erinnert dich die App. Zurück? „Bin zurück“ antippen.'),
  ('Was passiert, wenn ich mich nicht zurückmelde?',
      'Ist die Zeit um, bekommst du zuerst selbst eine Erinnerung. Meldest du dich 5 Minuten lang nicht, bekommen alle in den gewählten Netzwerken einen Alarm mit deinem letzten Standort. Wer sich kümmert, tippt „Ich kümmere mich“.'),
  ('Wie melde ich mich schnell beim Check-in?',
      'Tippe einfach auf die Erinnerung: Der Bildschirm „Wie geht es dir?“ öffnet sich sofort, auch wenn die App zu war. Schieb den Knopf auf Grün, Gelb oder Rot. Du kannst dich bis zu 60 Minuten vor dem Termin auch früher melden.'),
  ('Kann ich eine eigene Aktivität oder Dauer wählen?',
      'Ja. Unter „Ich bin unterwegs“ die Kachel „Eigenes …“ antippen, Namen und Symbol wählen (z. B. Ruhe oder Schlafen). Die App merkt sich deine eigenen Aktivitäten; lange drücken entfernt eine. Mit „Dauer“ stellst du Stunden und Minuten selbst ein, bis zu 24 Stunden.'),
  ('Sieht mein Netzwerk, wo ich gerade bin?',
      'Nur während du unterwegs gemeldet bist. Dann schickt die App deinen Standort verschlüsselt mit, zu Fuß etwa jede Minute, schneller unterwegs alle 25 Sekunden, an einem Ort alle 2 bis 5 Minuten. Solange das läuft, zeigt Android eine Meldung an. Mit „Bin zurück“ hört es sofort auf.'),
  ('Wie reagiere ich auf eine Nachricht?',
      'Nachricht im Chat lange drücken und einen Smiley wählen, oder doppelt tippen für ❤️. Nochmal antippen nimmt die Reaktion zurück. Lange drücken auf eine Reaktion zeigt, wer reagiert hat.'),
  ('Wer sieht meine Meldungen?',
      'Nur die Leute in den Netzwerken, die du beim Melden auswählst. Netzwerke legst du unter „Netzwerke“ an; dort lädst du auch Leute ein.'),
  ('Was passiert ohne Netz?',
      'Meldungen, „Bin zurück“, Verlängern, Abbrechen, der tägliche Check-in, Notruf und Chat-Nachrichten bleiben auf dem Handy und werden automatisch gesendet, sobald wieder Netz da ist. Oben steht dann orange „Kein Netz“ mit allem, was wartet, danach grün „nachträglich gesendet“. Achtung: Dein Netzwerk sieht es erst dann. Läuft vorher deine Zeit ab, bekommt es einen Alarm.'),
  ('Wo sehe ich, wo jemand unterwegs gerade ist?',
      'Direkt in der App: Bei der Tour zeigt eine kleine Karte den Weg und den letzten Standort. Antippen öffnet die große Karte mit Route, Weg in km und „Hinfahren“. Mit „Folgen“ bleibt die Karte bei der Person, „Mein Standort“ zeigt dich selbst als blauen Punkt. Auf dem iPhone: in der ntfy-Meldung auf „Karte“ tippen oder die Tour auf der Webseite öffnen. Die Karte kommt von OpenStreetMap, die Route wird 90 Tage nach dem Ende gelöscht.'),
  ('Kann ich den Weg später nachgehen?',
      'Ja. Unter Übersicht › Verlauf haben Touren mit Route ein Karten-Symbol. Antippen zeigt den ganzen Weg auf der Karte. „Mein Standort“ zeigt dich als blauen Punkt, so kannst du den Weg direkt in der App abgehen. „Google Maps“ öffnet den Weg als Fußweg-Route (ungefähr, über bis zu 8 Zwischenpunkte), „GPX“ gibt den genauen Weg als Datei für Komoot, OsmAnd, Google My Maps oder Garmin. Routen bleiben 90 Tage nach dem Ende gespeichert.'),
  ('Wie teile ich meinen Standort nur ab und zu?',
      'Beim Melden unter „Standort teilen“ live, alle 5, 15 oder 30 Minuten oder „Aus“ wählen. Während der Tour auf der Karte auf „Ändern“ tippen.'),
  ('Was sind sichere Orte?',
      'Einstellungen › Sichere Orte: z. B. Zuhause speichern, wenn du dort bist. Kommst du während einer Tour dort an, erinnert dich die App oder beendet die Meldung von selbst. Die Orte bleiben nur auf deinem Handy.'),
  ('Wie funktioniert die Sturzerkennung?',
      'Einstellungen › Sturzerkennung. Während du unterwegs gemeldet bist, achtet das Handy auf einen Sturz oder, in Fahrt, auf einen harten Aufprall. Bleibt es danach still liegen, fragt es „Bist du gestürzt?“. Einstecken oder Ablegen soll nicht auslösen. Tippst du 45 Sekunden nichts, geht ein Notruf mit Standort an dein Netzwerk.'),
  ('Kann ich mit anderen gemeinsam unterwegs sein?',
      'Ja, beim Melden unter „Wer ist mit dabei?“ Leute auswählen. Alle davon sehen „Du bist dabei“ und können die Meldung beenden oder verlängern.'),
  ('Woher kommt der Wetter-Hinweis?',
      'Vom kostenlosen Wetterdienst Open-Meteo, für deinen ungefähren Ort (auf etwa 1 km gerundet) und die nächsten 12 Stunden. Er erscheint nur, wenn Regen, Schnee, Glätte, Gewitter oder Hitze kommt. Abschalten: Einstellungen › Wetter-Hinweise.'),
  ('Wie sehe ich ältere Touren?',
      'Übersicht › Verlauf › „Alle“. Oben Woche, Monat oder Jahr wählen. Nach unten scrollen lädt ältere Zeiträume nach.'),
  ('Wie lade ich jemanden ein?',
      'Netzwerke › Netzwerk öffnen › Einladen. Du bekommst einen QR-Code, den das andere Handy mit der Kamera scannt, und kannst den Link teilen. Oder per E-Mail (die Einladung erscheint dann direkt in der App).'),
  ('Wie kopple ich das Handy von Mama?',
      'Netzwerke › Familie › „Jemanden ohne eigenes Konto dazunehmen“. Du bekommst einen Code. Auf Mamas Handy die App installieren und den Code eingeben. Wichtig: Benachrichtigungen, Wecker und Vollbild erlauben und den Akku auf „Nicht eingeschränkt“ stellen.'),
  ('Warum bekomme ich keine Benachrichtigungen?',
      'Prüfe in den Handy-Einstellungen, ob Mom Watch Benachrichtigungen senden darf und der Akku auf „Nicht eingeschränkt“ steht (bei Samsung: Apps › Mom Watch › Akku). Mit „Test-Meldung“ in den Einstellungen kannst du es ausprobieren.'),
  ('Was bedeutet die Akku-Warnung?',
      'Fällt ein Android-Handy auf 15 % und lädt nicht, bekommen die Person selbst und alle aus ihren Netzwerken einmal eine Meldung. So weiß man, warum jemand vielleicht nicht erreichbar ist.'),
  ('Was zeigt eine Tour zu Schritten und Verbrauch?',
      'Die Android-App merkt sich beim Start einer Unterwegs-Meldung den Akkustand und den Schrittzähler des Handys (derselbe wie bei Samsung Health) und meldet beides während der Tour alle paar Minuten. Schritte zählen nur, solange du selbst unterwegs bist: Außerhalb einer Tour erfasst Mom Watch keine Schritte. Im Verlauf steht danach bei jeder Tour „Akku −9 %“ und „4.210 Schritte“, während der Tour sieht dein Netzwerk den aktuellen Akkustand. Wurde unterwegs geladen, steht „geladen“ dabei. Am iPhone und im Browser gibt es keine Schritte und keinen Akku.'),
  ('Wo sehe ich die Schritte pro Tag, Woche, Monat und Jahr?',
      'Übersicht › „Schritte“ (oder Statistik › 👣). Oben Tag, Woche, Monat oder Jahr wählen, mit den Pfeilen zurückblättern und bei mehreren Netzwerken eines auswählen. Gezählt werden nur Schritte auf Touren. Du siehst deine Schritte, einen Balken pro Tag (beim Jahr pro Monat) und eine Rangliste aller im Netzwerk. Zum Zählen braucht die App die Freigabe „Körperliche Aktivität“; abschalten kannst du es unter Einstellungen › Schritte zählen.'),
  ('Ist der Chat verschlüsselt?',
      'Ja, Ende-zu-Ende: Nachrichten, Fotos und Dateien, der Tour-Link und dein Standort werden auf deinem Handy verschlüsselt. Nur die Handys und Browser im Netzwerk können sie lesen, nicht der Server. Ein neues Handy kann ältere Nachrichten nicht lesen.'),
  ('Wie bekomme ich die neueste App?',
      'Die App sucht selbst nach Updates und zeigt oben einen Hinweis. Unter Einstellungen › Version kannst du auch selbst nachsehen.'),
  ('Das Update lädt nicht fertig – was tun?',
      'Die App versucht einen abgebrochenen Download dreimal selbst. Klappt es nicht, tippe „Im Browser laden“ oder öffne die Webseite im Browser des Handys und lade die App dort. Der Browser setzt abgebrochene Downloads fort. Deine Daten bleiben beim Installieren erhalten.'),
  ('Geht das auch auf dem iPhone?',
      'Ja, als Web-App: die Adresse deines Servers in Safari öffnen, Teilen › „Zum Home-Bildschirm“, Mom Watch von dort öffnen, anmelden und unter „Handy“ „Mitteilungen einschalten“ tippen (ab iOS 16.4). Dann kommen Erinnerungen, Alarme und Nachrichten als Push, Einchecken, Unterwegs melden und Chat gehen dort auch. Für laute Alarme trotz „Nicht stören“ zusätzlich die kostenlose App ntfy.'),
];

/// Fragezeichen oben rechts auf jeder Seite: öffnet die Hilfe.
class HelpButton extends StatelessWidget {
  final Color? color;
  const HelpButton({super.key, this.color});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr('Hilfe'),
        icon: Icon(Icons.help_outline_rounded, color: color),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen())),
      );
}

class HelpScreen extends StatefulWidget {
  /// Suche gleich mit diesem Text starten (z. B. aus einem Hinweis heraus).
  final String? query;
  /// Admin › Fragen von Nutzern: nur die Fragen an die Admins zeigen und beantworten.
  final bool inbox;
  const HelpScreen({super.key, this.query, this.inbox = false});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final _s = TextEditingController();
  Map<String, dynamic>? _d;
  bool _busy = false;
  final _open = <int>{};
  FaqSearch? _engine;
  String _engineLang = '';

  /// Suchindex über die häufigen Fragen. Auf Englisch wird der deutsche Text mitgesucht.
  FaqSearch get _search {
    if (_engine == null || _engineLang != I18n.lang.value) {
      _engineLang = I18n.lang.value;
      _engine = FaqSearch([
        for (final (q, a) in helpFaq) FaqDoc(tr(q), tr(a), extraQ: I18n.en ? q : '', extraA: I18n.en ? a : ''),
      ]);
    }
    return _engine!;
  }

  @override
  void initState() {
    super.initState();
    if (widget.query != null) _s.text = widget.query!;
    _load();
  }

  @override
  void dispose() {
    _s.dispose();
    super.dispose();
  }

  Future<void> _load({String? ask, String? answerId, String? answer}) async {
    setState(() => _busy = true);
    try {
      final d = await Api.instance.help(ask: ask, answerId: answerId, answer: answer);
      if (!mounted) return;
      setState(() => _d = d);
      if (ask != null) {
        _s.clear();
        FocusScope.of(context).unfocus();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Frage gesendet. Du bekommst eine Meldung, sobald jemand antwortet.'))));
      }
    } catch (e) {
      // Ohne Netz geht die Suche trotzdem; nur beim Senden einer Frage Bescheid geben.
      if (mounted && ask != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _answer(Map q) async {
    final c = TextEditingController(text: q['answer'] as String? ?? '');
    final a = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Antworten')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${q['from'] ?? '?'}: ${q['question']}', style: const TextStyle(fontStyle: FontStyle.italic)),
          const SizedBox(height: 10),
          TextField(controller: c, maxLines: 5, autofocus: true, decoration: const InputDecoration(border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: Text(tr('Senden'))),
        ],
      ),
    );
    if (a != null && a.isNotEmpty) await _load(answerId: q['id'] as String, answer: a);
  }

  /// Frage an die Verwalter: nur noch als Ausweg, wenn die Suche nichts findet.
  Future<void> _ask() async {
    final c = TextEditingController(text: _s.text.trim());
    final q = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (d) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(d).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Frage an die Verwalter'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(tr('Sie geht an die Verwalter deines Mom-Watch-Servers. Die Antwort kommt als Meldung und steht dann hier.'),
              style: TextStyle(color: Pal.of(d).muted)),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            minLines: 2,
            maxLines: 6,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: tr('Deine Frage'), border: const OutlineInputBorder(), counterText: ''),
          ),
          const SizedBox(height: 12),
          BrandButton(label: tr('Frage senden'), icon: Icons.send_rounded, onPressed: () => Navigator.pop(d, c.text.trim())),
        ]),
      ),
    );
    if (q != null && q.length >= 3) await _load(ask: q);
  }

  /// Text mit hervorgehobenen Suchtreffern.
  Widget _marked(String text, String query, TextStyle style, {int? maxLines}) {
    final p = Pal.of(context);
    final spans = <TextSpan>[];
    var at = 0;
    for (final (a, b) in _search.highlight(text, query)) {
      if (a > at) spans.add(TextSpan(text: text.substring(at, a)));
      spans.add(TextSpan(
          text: text.substring(a, b),
          style: TextStyle(fontWeight: FontWeight.w800, color: p.ink, backgroundColor: p.warn.withValues(alpha: .22))));
      at = b;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(TextSpan(style: style, children: spans), maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis);
  }

  Widget _searchField() {
    final p = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: TextField(
        controller: _s,
        onChanged: (_) => setState(_open.clear),
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => FocusScope.of(context).unfocus(),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: tr('Hilfe durchsuchen, z. B. „lautlos“'),
          prefixIcon: Icon(Icons.search_rounded, color: p.brand, size: 28),
          suffixIcon: _s.text.isEmpty
              ? null
              : IconButton(tooltip: tr('Suche löschen'), icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _s.clear())),
          filled: true,
          fillColor: p.card,
          contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: p.line, width: 1.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: p.brand, width: 2)),
        ),
      ),
    );
  }

  List<Widget> _results(String query) {
    final p = Pal.of(context);
    final hits = _search.search(query);
    if (hits.isEmpty) {
      return [
        const SizedBox(height: 8),
        EmptyState(
          emoji: '🔎',
          title: tr('Dazu gibt es noch keine Antwort'),
          text: tr('Versuch ein anderes Wort, oder frag die Verwalter direkt. Die Antwort kommt als Meldung.'),
          action: BrandButton(label: tr('Frage an die Verwalter senden'), icon: Icons.send_rounded, onPressed: _busy ? null : _ask),
        ),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
        child: Text(hits.length == 1 ? tr('1 passende Antwort') : tr('{n} passende Antworten', {'n': hits.length}),
            style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
      ),
      for (final (i, h) in hits.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Builder(builder: (_) {
            final (q, a) = (_search.docs[h.index].question, _search.docs[h.index].answer);
            // der beste Treffer ist gleich offen, die anderen zeigen den Anfang
            final open = i == 0 || _open.contains(h.index);
            return SoftCard(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              onTap: i == 0 ? null : () => setState(() => _open.contains(h.index) ? _open.remove(h.index) : _open.add(h.index)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: _marked(q, query, TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.ink, height: 1.3))),
                  if (i != 0) Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: p.muted),
                ]),
                const SizedBox(height: 8),
                _marked(a, query, TextStyle(fontSize: 15.5, height: 1.45, color: p.ink.withValues(alpha: .86)), maxLines: open ? null : 2),
              ]),
            );
          }),
        ),
    ];
  }

  Widget _qa(Map q, {bool inbox = false}) {
    final p = Pal.of(context);
    final when = DateFormat('d.M. HH:mm', I18n.locale).format(DateTime.fromMillisecondsSinceEpoch((q['at'] as int) * 1000));
    final answered = q['answer'] != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        onTap: inbox ? () => _answer(q) : null,
        // offen = deutlich (orange Rand), erledigt = abgehakt und ruhiger
        tint: answered ? null : Colors.orange.withValues(alpha: .10),
        child: Opacity(
        opacity: answered && inbox ? .72 : 1,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (answered) ...[
              Icon(Icons.check_circle_rounded, color: Colors.green.shade600, size: 20),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(inbox ? '${q['from'] ?? '?'} · $when' : when, style: TextStyle(color: p.muted, fontSize: 13)),
            ),
            Pill(answered ? tr('erledigt') : tr('offen'),
                color: answered ? Colors.green.shade700 : Colors.orange.shade800,
                icon: answered ? Icons.done_rounded : Icons.mark_unread_chat_alt_rounded),
          ]),
          const SizedBox(height: 6),
          Text('${q['question']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (answered) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: .08), borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (q['by'] != null) Text('${q['by']}', style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary, fontSize: 13)),
                Text('${q['answer']}', style: const TextStyle(fontSize: 15.5)),
              ]),
            ),
          ] else if (inbox)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('Antippen zum Antworten'), style: TextStyle(color: p.muted, fontSize: 13))),
        ]),
        ),
      ),
    );
  }

  /// Erledigte Fragen eingeklappt: „Erledigt (3)“ antippen zeigt sie.
  Widget _done(List<Map> done, {bool inbox = false}) {
    if (done.isEmpty) return const SizedBox.shrink();
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        childrenPadding: EdgeInsets.zero,
        leading: Icon(Icons.task_alt_rounded, color: Colors.green.shade600),
        title: Text(tr('Erledigt ({n})', {'n': done.length}), style: const TextStyle(fontWeight: FontWeight.w700)),
        children: [for (final q in done) _qa(q, inbox: inbox)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mine = ((_d?['mine'] as List?) ?? []).cast<Map>();
    final inbox = ((_d?['inbox'] as List?) ?? []).cast<Map>();
    final open = inbox.where((q) => q['answer'] == null).length;
    final query = _s.text.trim();
    return Scaffold(
      appBar: AppBar(title: Text(widget.inbox ? tr('Fragen von Nutzern') : tr('Hilfe'))),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
          if (!widget.inbox) _searchField(),
          if (widget.inbox && _d != null && _d?['admin'] != true) Padding(padding: const EdgeInsets.all(12), child: Text(tr('Nur für Admins.'))),
          if (widget.inbox && _d?['admin'] == true) ...[
            SectionTitle(open > 0 ? tr('Fragen an dich ({n} offen)', {'n': open}) : tr('Fragen an dich')),
            if (inbox.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(tr('Noch keine Fragen.'))),
            if (inbox.isNotEmpty && open == 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 10, left: 4),
                child: Row(children: [
                  Icon(Icons.task_alt_rounded, color: Colors.green.shade600),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tr('Alles beantwortet.'), style: const TextStyle(fontWeight: FontWeight.w600))),
                ]),
              ),
            for (final q in inbox.where((q) => q['answer'] == null)) _qa(q, inbox: true),
            _done(inbox.where((q) => q['answer'] != null).take(20).toList(), inbox: true),
          ],
          if (widget.inbox)
            ...[]
          else if (query.isNotEmpty)
            ..._results(query)
          else ...[
            SectionTitle(tr('Häufige Fragen')),
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final (q, a) in helpFaq)
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      title: Text(tr(q), style: const TextStyle(fontWeight: FontWeight.w600)),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text(tr(a), style: const TextStyle(fontSize: 15.5, height: 1.4))],
                    ),
                  ),
              ]),
            ),
          ],
          if (!widget.inbox && mine.isNotEmpty && query.isEmpty) ...[
            SectionTitle(tr('Deine Fragen')),
            for (final q in mine.where((q) => q['answer'] == null)) _qa(q),
            // Beantwortete Fragen sind für dich wichtig: offen anzeigen, aber als erledigt markiert
            for (final q in mine.where((q) => q['answer'] != null)) _qa(q),
          ],
        ]),
      ),
    );
  }
}
