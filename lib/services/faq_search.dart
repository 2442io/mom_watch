import 'dart:math' as math;

/// Volltextsuche über die häufigen Fragen, „wie Elasticsearch“, aber ganz
/// ohne Server: läuft auf dem Handy, also auch ohne Netz.
///
/// - Umlaute egal: „ä“ = „ae“, „ß“ = „ss“, Akzente fallen weg
/// - Tippfehler: 1 Fehler ab 4 Buchstaben, 2 ab 7 (Damerau-Levenshtein)
/// - Teilwörter: „akk“ findet „Akku“, „warnung“ findet „Akku-Warnung“
/// - Synonyme: „Telefon“ findet „Handy“, „stumm“ findet „lautlos“ (server/src/faq_synonyms.json)
/// - Ranking: BM25-artig, Treffer in der Frage zählen dreifach, alle Suchwörter gefunden zählt mehr
/// - Hervorheben: [highlight] liefert die Stellen im Originaltext
///
/// Die Web-Hilfe (server/public/assets/faq-search.js) rechnet genauso.
class FaqSearch {
  final List<FaqDoc> docs;
  final Map<String, Set<int>> _syn = {};
  final List<Set<String>> _groups = [];

  FaqSearch(this.docs, {List<List<String>> synonyms = faqSynonyms}) {
    for (final g in synonyms) {
      final set = {for (final w in g) stem(norm(w))};
      _groups.add(set);
      for (final s in set) {
        (_syn[s] ??= {}).add(_groups.length - 1);
      }
    }
  }

  /// Kleinbuchstaben, Umlaute ausgeschrieben, Akzente weg, Bindestriche zusammengezogen.
  static String norm(String s) {
    final b = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      final c = String.fromCharCode(r);
      b.write(_fold[c] ?? c);
    }
    return b.toString().replaceAll(RegExp(r'(?<=\w)[-‑–_./](?=\w)'), '');
  }

  static const _fold = {
    'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'ß': 'ss', 'á': 'a', 'à': 'a', 'â': 'a', 'å': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'ú': 'u', 'ù': 'u', 'û': 'u', 'ç': 'c', 'ñ': 'n',
  };

  static final _word = RegExp(r'[\p{L}\p{N}]+(?:[-‑_.][\p{L}\p{N}]+)*', unicode: true);

  /// Wörter eines Texts (normalisiert).
  /// „QR-Code“ zählt als „qrcode“, „qr“ und „code“ (wie word_delimiter in Elasticsearch).
  static List<String> terms(String s) => [
        for (final m in _word.allMatches(s)) ...[
          norm(m.group(0)!),
          if (m.group(0)!.contains(RegExp(r'[-‑_.]'))) ...m.group(0)!.split(RegExp(r'[-‑_.]')).where((p) => p.isNotEmpty).map(norm),
        ],
      ];

  /// Ganz leichtes Stemming für Deutsch und Englisch: „Alarme“ = „Alarm“, „Netzwerken“ = „Netzwerk“.
  static String stem(String t) {
    if (t.length < 5) return t;
    for (final e in const ['ungen', 'en', 'er', 'es', 'em', 'e', 'n', 's']) {
      if (t.endsWith(e) && t.length - e.length >= 4) return e == 'ungen' ? '${t.substring(0, t.length - 5)}ung' : t.substring(0, t.length - e.length);
    }
    return t;
  }

  /// Suchwörter: Füllwörter („wie“, „ich“, „the“) fallen weg, solange etwas übrig bleibt.
  static List<String> queryTerms(String q) {
    final all = terms(q);
    final keep = all.where((t) => !faqStopwords.contains(t)).toList();
    return keep.isEmpty ? all : keep;
  }

  static int _maxEdits(int len) => len >= 7 ? 2 : (len >= 4 ? 1 : 0);

  /// Wie gut passt das Suchwort [q] zum Wort [d] im Text? 0 = gar nicht, 1 = genau.
  /// [last]: das Wort, das gerade getippt wird (dafür zählen auch kurze Anfänge).
  double match(String q, String d, {bool last = false}) {
    if (q.isEmpty || d.isEmpty) return 0;
    if (q == d) return 1;
    final qs = stem(q), ds = stem(d);
    if (qs == ds) return .95;
    // Synonym (auch als Teil eines zusammengesetzten Worts: „Handy“ → „Handyeinstellungen“)
    final gs = _syn[qs];
    if (gs != null) {
      for (final g in gs) {
        if (_groups[g].contains(ds)) return .8;
      }
      for (final g in gs) {
        for (final s in _groups[g]) {
          if (s != qs && ((s.length >= 4 && ds.startsWith(s)) || (s.length >= 5 && ds.endsWith(s)))) return .55;
        }
      }
    }
    // gerade getipptes Wort: „stum“ gehört schon zu „stumm“ → auch „lautlos“
    if (last && q.length >= 3) {
      for (final g in _prefixGroups(q)) {
        if (_groups[g].contains(ds)) return .7;
      }
    }
    // Anfang eines Worts: „akk“ → „Akku“
    if (q.length >= 2 && d.startsWith(q)) return .85 - math.min(.25, (d.length - q.length) * .02);
    // Teil eines zusammengesetzten Worts: „warnung“ → „akkuwarnung“
    if (q.length >= 4 && d.contains(q)) return .6;
    // Tippfehler
    final k = _maxEdits(q.length);
    if (k > 0) {
      final e = _dist(qs, ds, k);
      if (e <= k) return e == 1 ? .7 : .5;
      // gerade beim Tippen: „benachrichtig“ mit Fehler am Anfang eines langen Worts
      if (last && q.length >= 5 && d.length > q.length) {
        final p = _dist(q, d.substring(0, q.length), k);
        if (p <= k) return p == 1 ? .55 : .4;
      }
    }
    return 0;
  }

  final Map<String, List<int>> _pre = {};
  List<int> _prefixGroups(String q) => _pre[q] ??= [
        for (var i = 0; i < _groups.length; i++)
          if (_groups[i].any((s) => s.length > q.length && s.startsWith(q))) i,
      ];

  /// Damerau-Levenshtein (optimal string alignment), bricht ab, sobald > [max].
  static int _dist(String a, String b, int max) {
    if ((a.length - b.length).abs() > max) return max + 1;
    final n = a.length, m = b.length;
    var pp = List<int>.filled(m + 1, 0), p = List<int>.generate(m + 1, (j) => j), c = List<int>.filled(m + 1, 0);
    for (var i = 1; i <= n; i++) {
      c[0] = i;
      var best = c[0];
      for (var j = 1; j <= m; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        var v = math.min(math.min(p[j] + 1, c[j - 1] + 1), p[j - 1] + cost);
        if (i > 1 && j > 1 && a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) && a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) v = math.min(v, pp[j - 2] + 1);
        c[j] = v;
        if (v < best) best = v;
      }
      if (best > max) return max + 1;
      final t = pp;
      pp = p;
      p = c;
      c = t;
    }
    return p[m];
  }

  double _best(String q, List<String> words, bool last) {
    var b = 0.0;
    for (final w in words) {
      final s = match(q, w, last: last);
      if (s > b) b = s;
      if (b == 1) break;
    }
    return b;
  }

  /// Treffer, bester zuerst. Leere Suche = keine Treffer.
  List<FaqHit> search(String query, {int limit = 8}) {
    final qt = queryTerms(query);
    if (qt.isEmpty) return const [];
    final lastOpen = query.isNotEmpty && !RegExp(r'\s$').hasMatch(query);
    final n = docs.length;
    // pro Suchwort und Dokument: beste Übereinstimmung in Frage und Antwort
    final per = List.generate(qt.length, (i) {
      final last = lastOpen && i == qt.length - 1;
      return [for (final d in docs) (_best(qt[i], d.qWords, last), _best(qt[i], d.aWords, last))];
    });
    final hits = <FaqHit>[];
    for (var j = 0; j < n; j++) {
      var score = 0.0, found = 0;
      for (var i = 0; i < qt.length; i++) {
        final (sq, sa) = per[i][j];
        if (sq == 0 && sa == 0) continue;
        found++;
        // seltene Wörter zählen mehr (IDF wie bei BM25)
        final df = per[i].where((x) => x.$1 > 0 || x.$2 > 0).length;
        final idf = math.log(1 + (n - df + .5) / (df + .5));
        score += idf * math.max(3 * sq, sa) + idf * .3 * sa;
      }
      if (found == 0) continue;
      final cover = found / qt.length;
      score *= cover * cover;
      hits.add(FaqHit(j, score, found == qt.length));
    }
    if (hits.isEmpty) return const [];
    hits.sort((a, b) => b.score.compareTo(a.score));
    // schwache Nebentreffer weg (wie min_score relativ zum besten)
    final top = hits.first.score;
    return hits.where((h) => h.score >= top * .3).take(limit).toList();
  }

  /// Stellen in [text], die zur Suche passen (zum Hervorheben), als (Start, Ende).
  List<(int, int)> highlight(String text, String query) {
    final qt = queryTerms(query);
    if (qt.isEmpty) return const [];
    final lastOpen = !RegExp(r'\s$').hasMatch(query);
    final out = <(int, int)>[];
    for (final m in _word.allMatches(text)) {
      final w = norm(m.group(0)!);
      for (var i = 0; i < qt.length; i++) {
        if (match(qt[i], w, last: lastOpen && i == qt.length - 1) >= .5) {
          out.add((m.start, m.end));
          break;
        }
      }
    }
    return out;
  }
}

class FaqDoc {
  final String question, answer;
  final List<String> qWords, aWords;

  /// [extra]: weitere Texte, die mitgesucht werden (z. B. die deutsche Fassung, wenn die App auf Englisch ist).
  FaqDoc(this.question, this.answer, {String extraQ = '', String extraA = ''})
      : qWords = FaqSearch.terms('$question $extraQ'),
        aWords = FaqSearch.terms('$answer $extraA');
}

class FaqHit {
  final int index;
  final double score;
  final bool all;
  const FaqHit(this.index, this.score, this.all);
}

const faqStopwords = {
  // deutsch
  'der', 'die', 'das', 'den', 'dem', 'des', 'ein', 'eine', 'einen', 'einem', 'einer', 'eines', 'und', 'oder', 'aber', 'ich', 'du', 'er', 'sie',
  'es', 'wir', 'ihr', 'mich', 'mir', 'dich', 'dir', 'sich', 'uns', 'mein', 'meine', 'meinen', 'meinem', 'meiner', 'dein', 'deine', 'deinen',
  'ist', 'bin', 'bist', 'sind', 'war', 'wird', 'werden', 'kann', 'koennen', 'muss', 'soll', 'wie', 'was', 'wann', 'warum', 'wieso', 'weshalb',
  'wer', 'wen', 'wem', 'welche', 'welcher', 'welches', 'mit', 'von', 'vom', 'zu', 'zum', 'zur', 'auf', 'aus', 'bei', 'im', 'in', 'an', 'am', 'fuer',
  'ueber', 'um', 'nach', 'noch', 'nicht', 'kein', 'keine', 'auch', 'so', 'da', 'dann', 'denn', 'wenn', 'ob', 'man', 'mal', 'bitte', 'geht',
  'gibt', 'hat', 'habe', 'hast', 'haben', 'tun', 'mache', 'machen', 'macht', 'schon', 'nur', 'sehr', 'ganz',
  // englisch
  'the', 'a', 'and', 'or', 'but', 'i', 'you', 'he', 'she', 'it', 'we', 'they', 'me', 'my', 'your', 'is', 'are', 'be', 'do',
  'does', 'did', 'can', 'could', 'should', 'how', 'what', 'when', 'why', 'who', 'which', 'to', 'of', 'for', 'on', 'at', 'by', 'with', 'from',
  'not', 'no', 'if', 'this', 'that', 'there', 'get', 'please',
};

/// Synonyme: gleiche Liste wie server/src/faq_synonyms.json (Test prüft das).
const faqSynonyms = <List<String>>[
  ['handy', 'telefon', 'smartphone', 'mobiltelefon', 'phone', 'mobile', 'geraet', 'device', 'samsung', 'android'],
  ['iphone', 'ios', 'apple', 'ntfy', 'safari', 'webapp', 'pwa', 'homebildschirm', 'homescreen'],
  ['lautlos', 'stumm', 'leise', 'silent', 'mute', 'vibration', 'vibriert', 'klingelt', 'ton', 'laut', 'sound', 'loud', 'wecker'],
  ['alarm', 'notruf', 'notfall', 'sos', 'emergency', 'hilfe', 'help', 'rot', 'red'],
  ['standort', 'gps', 'ort', 'position', 'location', 'karte', 'map', 'route'],
  ['mama', 'mutter', 'mum', 'mother', 'oma', 'papa', 'vater', 'eltern', 'parents', 'senior', 'pensionist', 'pensionistenmodus', 'fokus', 'focus', 'fokusmodus', 'focusmode'],
  ['einladen', 'einladung', 'invite', 'invitation', 'qr', 'beitreten', 'join', 'dazunehmen', 'hinzufuegen', 'add'],
  ['koppeln', 'kopplung', 'code', 'pair', 'pairing', 'verbinden', 'connect'],
  ['akku', 'batterie', 'battery', 'aufladen', 'strom'],
  ['update', 'aktualisieren', 'aktualisierung', 'version', 'neueste', 'latest', 'download', 'herunterladen', 'installieren', 'install'],
  ['benachrichtigung', 'meldung', 'mitteilung', 'push', 'notification', 'nachricht', 'erinnerung', 'reminder'],
  ['checkin', 'taeglich', 'daily', 'gruen', 'gelb', 'green', 'yellow', 'befinden'],
  ['unterwegs', 'tour', 'wandern', 'wanderung', 'ausflug', 'spaziergang', 'spazieren', 'trip', 'away', 'weg', 'aktivitaet', 'activity'],
  ['verschluesselt', 'verschluesselung', 'encrypted', 'encryption', 'e2e', 'privat', 'private', 'privacy', 'datenschutz', 'sicher', 'secure'],
  ['chat', 'nachrichten', 'messages', 'schreiben'],
  ['reaktion', 'reagieren', 'react', 'reaction', 'smiley', 'emoji', 'herz', 'heart', 'like'],
  ['netz', 'offline', 'internet', 'empfang', 'verbindung', 'funkloch', 'signal'],
  ['netzwerk', 'familie', 'family', 'gruppe', 'group', 'network'],
  ['sturz', 'gestuerzt', 'hingefallen', 'fallen', 'fall', 'fallerkennung', 'sturzerkennung'],
  ['wetter', 'weather', 'regen', 'rain', 'schnee', 'snow', 'glaette', 'gewitter', 'hitze'],
  ['verlauf', 'history', 'statistik', 'aelter', 'older', 'frueher'],
  ['gemeinsam', 'zusammen', 'together', 'begleitung', 'mitgehen', 'teilnehmer', 'dabei'],
  ['bestaetigen', 'bestaetigt', 'gesehen', 'confirm', 'confirmed', 'seen', 'quittieren'],
  ['zurueck', 'angekommen', 'back', 'arrived', 'beenden', 'fertig', 'zuhause', 'home'],
  ['eigene', 'eigenes', 'custom', 'own', 'dauer', 'duration'],
  ['browser', 'web', 'webseite', 'website', 'computer', 'tablet', 'pc'],
];
