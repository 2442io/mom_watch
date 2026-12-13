/*
 * Mom Watch – Suche in der Hilfe, „wie Elasticsearch“, ganz im Browser.
 * Gleiche Regeln wie die App (lib/services/faq_search.dart):
 * Umlaute egal (ä = ae), Tippfehler (1 ab 4 Buchstaben, 2 ab 7), Wortanfänge und Teilwörter,
 * Synonyme (server/src/faq_synonyms.json), Ranking wie BM25 (Frage zählt dreifach), Treffer hervorgehoben.
 */
(function (root) {
  'use strict';
  var FOLD = { 'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'ß': 'ss', 'á': 'a', 'à': 'a', 'â': 'a', 'å': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'ú': 'u', 'ù': 'u', 'û': 'u', 'ç': 'c', 'ñ': 'n' };
  var WORD = /[\p{L}\p{N}]+(?:[-‑_.][\p{L}\p{N}]+)*/gu;
  var SEP = /[-‑_.]/;
  var STOP = new Set(('der die das den dem des ein eine einen einem einer eines und oder aber ich du er sie es wir ihr mich mir dich dir sich uns ' +
    'mein meine meinen meinem meiner dein deine deinen ist bin bist sind war wird werden kann koennen muss soll wie was wann warum wieso weshalb ' +
    'wer wen wem welche welcher welches mit von vom zu zum zur auf aus bei im in an am fuer ueber um nach noch nicht kein keine auch so da dann ' +
    'denn wenn ob man mal bitte geht gibt hat habe hast haben tun mache machen macht schon nur sehr ganz ' +
    'the a and or but i you he she it we they me my your is are be do does did can could should how what when why who which to of for on at ' +
    'by with from not no if this that there get please').split(' '));

  function norm(s) {
    var out = '';
    for (var c of s.toLowerCase()) out += FOLD[c] || c;
    return out.replace(/(?<=\w)[-‑–_./](?=\w)/g, '');
  }
  function words(s) {
    var r = [], m;
    WORD.lastIndex = 0;
    while ((m = WORD.exec(s))) r.push({ w: m[0], start: m.index, end: m.index + m[0].length });
    return r;
  }
  function terms(s) {
    var out = [];
    words(s).forEach(function (x) {
      out.push(norm(x.w));
      if (SEP.test(x.w)) x.w.split(/[-‑_.]/).forEach(function (p) { if (p) out.push(norm(p)); });
    });
    return out;
  }
  var ENDS = ['ungen', 'en', 'er', 'es', 'em', 'e', 'n', 's'];
  function stem(t) {
    if (t.length < 5) return t;
    for (var i = 0; i < ENDS.length; i++) {
      var e = ENDS[i];
      if (t.endsWith(e) && t.length - e.length >= 4) return e === 'ungen' ? t.slice(0, -5) + 'ung' : t.slice(0, -e.length);
    }
    return t;
  }
  function queryTerms(q) {
    var all = terms(q);
    var keep = all.filter(function (t) { return !STOP.has(t); });
    return keep.length ? keep : all;
  }
  function maxEdits(n) { return n >= 7 ? 2 : (n >= 4 ? 1 : 0); }
  // Damerau-Levenshtein (optimal string alignment), bricht ab, sobald > max
  function dist(a, b, max) {
    if (Math.abs(a.length - b.length) > max) return max + 1;
    var n = a.length, m = b.length, pp = new Array(m + 1).fill(0), p = [], c = new Array(m + 1).fill(0), i, j;
    for (j = 0; j <= m; j++) p[j] = j;
    for (i = 1; i <= n; i++) {
      c[0] = i;
      var best = i;
      for (j = 1; j <= m; j++) {
        var cost = a[i - 1] === b[j - 1] ? 0 : 1;
        var v = Math.min(p[j] + 1, c[j - 1] + 1, p[j - 1] + cost);
        if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) v = Math.min(v, pp[j - 2] + 1);
        c[j] = v;
        if (v < best) best = v;
      }
      if (best > max) return max + 1;
      var t = pp; pp = p; p = c; c = t;
    }
    return p[m];
  }

  function FaqSearch(docs, synonyms) {
    var self = this;
    this.docs = docs.map(function (d) { return { question: d.question, answer: d.answer, q: terms(d.question + ' ' + (d.extraQ || '')), a: terms(d.answer + ' ' + (d.extraA || '')) }; });
    this.groups = [];
    this.syn = new Map();
    (synonyms || []).forEach(function (g) {
      var set = new Set(g.map(function (w) { return stem(norm(w)); }));
      self.groups.push(set);
      set.forEach(function (s) { if (!self.syn.has(s)) self.syn.set(s, []); self.syn.get(s).push(self.groups.length - 1); });
    });
  }

  FaqSearch.prototype.match = function (q, d, last) {
    if (!q || !d) return 0;
    if (q === d) return 1;
    var qs = stem(q), ds = stem(d), i;
    if (qs === ds) return 0.95;
    var gs = this.syn.get(qs);
    if (gs) {
      for (i = 0; i < gs.length; i++) if (this.groups[gs[i]].has(ds)) return 0.8;
      for (i = 0; i < gs.length; i++) {
        for (var s of this.groups[gs[i]]) {
          if (s !== qs && ((s.length >= 4 && ds.startsWith(s)) || (s.length >= 5 && ds.endsWith(s)))) return 0.55;
        }
      }
    }
    if (last && q.length >= 3) {
      var pg = this.prefixGroups(q);
      for (i = 0; i < pg.length; i++) if (this.groups[pg[i]].has(ds)) return 0.7;
    }
    if (q.length >= 2 && d.startsWith(q)) return 0.85 - Math.min(0.25, (d.length - q.length) * 0.02);
    if (q.length >= 4 && d.indexOf(q) >= 0) return 0.6;
    var k = maxEdits(q.length);
    if (k > 0) {
      var e = dist(qs, ds, k);
      if (e <= k) return e === 1 ? 0.7 : 0.5;
      if (last && q.length >= 5 && d.length > q.length) {
        var p = dist(q, d.slice(0, q.length), k);
        if (p <= k) return p === 1 ? 0.55 : 0.4;
      }
    }
    return 0;
  };

  // gerade getipptes Wort: „stum“ gehört schon zu „stumm“ → auch „lautlos“
  FaqSearch.prototype.prefixGroups = function (q) {
    if (!this.pre) this.pre = new Map();
    var r = this.pre.get(q);
    if (r) return r;
    r = [];
    this.groups.forEach(function (g, i) { for (var s of g) if (s.length > q.length && s.startsWith(q)) { r.push(i); break; } });
    this.pre.set(q, r);
    return r;
  };

  FaqSearch.prototype.best = function (q, list, last) {
    var b = 0;
    for (var i = 0; i < list.length && b < 1; i++) { var s = this.match(q, list[i], last); if (s > b) b = s; }
    return b;
  };

  FaqSearch.prototype.search = function (query, limit) {
    var self = this, qt = queryTerms(query);
    if (!qt.length) return [];
    var lastOpen = query.length > 0 && !/\s$/.test(query), n = this.docs.length;
    var per = qt.map(function (q, i) {
      var last = lastOpen && i === qt.length - 1;
      return self.docs.map(function (d) { return [self.best(q, d.q, last), self.best(q, d.a, last)]; });
    });
    var hits = [];
    for (var j = 0; j < n; j++) {
      var score = 0, found = 0;
      for (var i = 0; i < qt.length; i++) {
        var sq = per[i][j][0], sa = per[i][j][1];
        if (!sq && !sa) continue;
        found++;
        var df = per[i].filter(function (x) { return x[0] > 0 || x[1] > 0; }).length;
        var idf = Math.log(1 + (n - df + 0.5) / (df + 0.5));
        score += idf * Math.max(3 * sq, sa) + idf * 0.3 * sa;
      }
      if (!found) continue;
      var cover = found / qt.length;
      hits.push({ index: j, score: score * cover * cover, all: found === qt.length });
    }
    if (!hits.length) return [];
    hits.sort(function (a, b) { return b.score - a.score; });
    var top = hits[0].score;
    return hits.filter(function (h) { return h.score >= top * 0.3; }).slice(0, limit || 8);
  };

  FaqSearch.prototype.highlight = function (text, query) {
    var self = this, qt = queryTerms(query);
    if (!qt.length) return [];
    var lastOpen = !/\s$/.test(query), out = [];
    words(text).forEach(function (x) {
      var w = norm(x.w);
      for (var i = 0; i < qt.length; i++) {
        if (self.match(qt[i], w, lastOpen && i === qt.length - 1) >= 0.5) { out.push([x.start, x.end]); break; }
      }
    });
    return out;
  };

  FaqSearch.norm = norm;
  FaqSearch.stem = stem;
  FaqSearch.terms = terms;
  FaqSearch.queryTerms = queryTerms;

  if (typeof module === 'object' && module.exports) module.exports = FaqSearch;
  else root.FaqSearch = FaqSearch;

  // ---- Seite /hilfe: Live-Suche über die <details class="faq">-Liste ----
  if (typeof document === 'undefined') return;
  function init() {
    var box = document.getElementById('faq-search');
    if (!box) return;
    var input = box.querySelector('input'), clear = box.querySelector('.faq-clear');
    var list = document.getElementById('faq-list'), out = document.getElementById('faq-results');
    var ask = document.getElementById('faq-ask'), askText = ask && ask.querySelector('textarea');
    var hideOnSearch = document.querySelectorAll('[data-faq-hide]');
    var items = Array.prototype.map.call(list.querySelectorAll('details.faq'), function (d) {
      return { question: d.querySelector('summary').textContent, answer: d.querySelector('p').textContent };
    });
    var syn = [];
    try { syn = JSON.parse(document.getElementById('faq-synonyms').textContent); } catch (e) {}
    var engine = new FaqSearch(items, syn);
    box.hidden = false;
    if (ask) ask.open = false;

    function marked(text, q) {
      var frag = document.createDocumentFragment(), at = 0;
      engine.highlight(text, q).forEach(function (r) {
        if (r[0] > at) frag.appendChild(document.createTextNode(text.slice(at, r[0])));
        var m = document.createElement('mark');
        m.textContent = text.slice(r[0], r[1]);
        frag.appendChild(m);
        at = r[1];
      });
      if (at < text.length) frag.appendChild(document.createTextNode(text.slice(at)));
      return frag;
    }
    var asking = false;
    function openAsk() {
      if (!ask) return;
      asking = true;
      ask.hidden = false;
      ask.open = true;
      if (askText && !askText.value) askText.value = input.value.trim();
      ask.scrollIntoView({ behavior: 'smooth', block: 'center' });
      if (askText) askText.focus();
    }
    function render() {
      var q = input.value;
      var on = q.trim().length > 0;
      clear.hidden = !on;
      list.hidden = on;
      hideOnSearch.forEach(function (el) { el.hidden = on; });
      if (ask && !asking) ask.hidden = on;
      out.textContent = '';
      out.hidden = !on;
      if (!on) return;
      var hits = engine.search(q);
      if (!hits.length) {
        var c = document.createElement('section');
        c.className = 'card faq-none';
        c.innerHTML = '<div class="faq-none-ic" aria-hidden="true">🔎</div><p class="faq-none-t">Dazu gibt es noch keine Antwort</p>' +
          '<p class="muted">Versuch ein anderes Wort, oder frag die Verwalter direkt. Die Antwort kommt als Meldung.</p>' +
          '<button type="button" class="btn block">Frage an die Verwalter senden</button>';
        c.querySelector('button').addEventListener('click', openAsk);
        out.appendChild(c);
        return;
      }
      var n = document.createElement('p');
      n.className = 'muted small faq-count';
      n.setAttribute('role', 'status');
      n.textContent = hits.length === 1 ? '1 passende Antwort' : hits.length + ' passende Antworten';
      out.appendChild(n);
      hits.forEach(function (h, i) {
        var it = engine.docs[h.index];
        var d = document.createElement('details');
        d.className = 'card faq-hit';
        d.open = i === 0;
        var s = document.createElement('summary');
        s.appendChild(marked(it.question, q));
        var p = document.createElement('p');
        p.appendChild(marked(it.answer, q));
        d.appendChild(s);
        d.appendChild(p);
        out.appendChild(d);
      });
      var more = document.createElement('button');
      more.type = 'button';
      more.className = 'linkish';
      more.textContent = 'Nicht das Richtige? Frage an die Verwalter senden';
      more.addEventListener('click', openAsk);
      out.appendChild(more);
    }
    input.addEventListener('input', render);
    clear.addEventListener('click', function () { input.value = ''; render(); input.focus(); });
    document.querySelectorAll('[data-faq-ask]').forEach(function (b) { b.addEventListener('click', function (e) { e.preventDefault(); openAsk(); }); });
    var pre = new URLSearchParams(location.search).get('q');
    if (pre) input.value = pre;
    render();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})(this);
