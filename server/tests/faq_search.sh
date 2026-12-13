#!/usr/bin/env bash
# Suche in der Hilfe (Web): gleiche Engine wie die App, geprüft gegen die Web-FAQ.
set -euo pipefail
cd "$(dirname "$0")/.."
php -r 'require "src/Help.php"; echo json_encode(["faq" => MomWatch\Help::FAQ, "syn" => MomWatch\Help::synonyms()]);' > /tmp/mw-faq.json
node - /tmp/mw-faq.json <<'JS'
const FaqSearch = require(process.cwd() + '/public/assets/faq-search.js');
const d = JSON.parse(require('fs').readFileSync(process.argv[2], 'utf8'));
const s = new FaqSearch(d.faq.map(([question, answer]) => ({ question, answer })), d.syn);
const cases = {
  'pensionistenmodus': 'Fokus Mode', 'fokus mode': 'Fokus Mode', 'focus': 'Fokus Mode', 'einfach browser': 'ohne App', 'lautlos': 'lautlos', 'stumm': 'lautlos', 'alram': 'Alarm',
  'iphone melden': 'iPhone', 'täglich': 'tägliche', 'taeglich': 'tägliche', 'einladen': 'jemanden ein', 'qr code': 'jemanden ein',
  'gemeinsam': 'gemeinsam', 'karte': 'wo jemand', 'smiley': 'reagiere', 'keine meldungen': 'keine Meldungen', 'niemand bestätigt': 'niemand',
  'tabelt': 'ohne App', 'stum': 'lautlos', 'standort immer': 'immer',
};
let bad = 0, n = 0;
for (const [q, want] of Object.entries(cases)) {
  n++;
  const h = s.search(q);
  const top = h.length ? s.docs[h[0].index].question : '';
  if (top.toLowerCase().includes(want.toLowerCase())) console.log(`  ✓ „${q}“ → ${top}`);
  else { bad++; console.log(`  ✗ „${q}“ → ${top || '(nichts)'}  erwartet: ${want}`); }
}
n++; if (s.search('xyzqw').length) { bad++; console.log('  ✗ Unsinn findet etwas'); } else console.log('  ✓ Unsinn findet nichts');
const t = 'Die Akku-Warnung kommt.';
const r = s.highlight(t, 'akku').map(([a, b]) => t.slice(a, b));
n++; if (JSON.stringify(r) === '["Akku-Warnung"]') console.log('  ✓ Hervorheben'); else { bad++; console.log('  ✗ Hervorheben', r); }
console.log(`${n - bad}/${n} ok`);
process.exit(bad ? 1 : 0);
JS
