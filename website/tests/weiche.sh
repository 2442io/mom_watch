#!/usr/bin/env bash
# Eine Weiche, zwei Bereiche: Server (Hauptbereich) und Webseite (areas/web), je mit eigenem T/Q/Prod.
# Prüft Routing (/web/, eigene Domain), Health wie vor dem Umschalten, Zugangsschutz, Verwaltung, Cron und Abnahme.
set -euo pipefail
cd "$(dirname "$0")/../.."
REPO=$(pwd)
TMP=$(mktemp -d)
R=$TMP/root
SV=v7
WV=v3
cp -r deploy/weiche "$R"
mkdir -p "$R/versions/$SV" "$R/areas/web/versions/$WV"
cp -r server/. "$R/versions/$SV/"; rm -rf "$R/versions/$SV/tests"
cp -r website/. "$R/areas/web/versions/$WV/"; rm -rf "$R/areas/web/versions/$WV/tests"
sed -i "s/define('MW_VERSION', 'v0')/define('MW_VERSION', '$SV')/" "$R/versions/$SV/src/bootstrap.php"
sed -i "s/define('MWW_VERSION', 'v0')/define('MWW_VERSION', '$WV')/" "$R/areas/web/versions/$WV/src/bootstrap.php"
cat > "$R/env/prod.env" <<ENV
APP_URL=http://127.0.0.1:8767
DB_DRIVER=sqlite
DB_PATH=$TMP/db.sqlite
NTFY_SERVER=http://127.0.0.1:9/
CRON_KEY=geheim
ENV
cd "$R"
printf '<?php $_SERVER["SCRIPT_NAME"] = "/index.php"; $_SERVER["SCRIPT_FILENAME"] = "%s/index.php"; chdir("%s"); require "%s/index.php";\n' "$R" "$R" "$R" > "$TMP/router.php"
# Mehrere Worker: die Webseite holt ihre Texte beim Server auf derselben Weiche
WEICHE_GITHUB_API=http://127.0.0.1:8769 PHP_CLI_SERVER_WORKERS=4 php -S 127.0.0.1:8767 "$TMP/router.php" >"$TMP/server.log" 2>&1 &
PID=$!
# Nachgebaute GitHub-API (Weiche › Von GitHub holen)
mkdir -p "$TMP/gh"
GH_FILES="$TMP/gh" php -S 127.0.0.1:8769 "$REPO/website/tests/fake_github.php" >"$TMP/gh.log" 2>&1 &
GPID=$!
trap 'kill $PID $GPID 2>/dev/null; rm -rf "$TMP"' EXIT
sleep 1
B=http://127.0.0.1:8767
fail=0
t() { if eval "$2"; then echo "  ✓ $1"; else echo "  ✗ $1"; fail=1; fi; }
code() { curl -s -o /dev/null -w "%{http_code}" "$@"; }
check() {
  php -r '$_SERVER["HTTP_HOST"] = "127.0.0.1:8767"; require "weiche/Weiche.php"; [$area,$ch,$v]=[$argv[1],$argv[2],$argv[3]]; Weiche::setArea($area);
    Weiche::defineFor($ch, $v, ["base" => "/web" . ($ch === "prod" ? "" : "/$ch"), "dir" => "/web", "root_dir" => "", "origin" => "http://127.0.0.1:8767"]);
    chdir(Weiche::root() . "/versions/$v"); ob_start(); require "health.php"; $h = Health::check(true, true); ob_end_clean();
    echo json_encode($h, JSON_UNESCAPED_UNICODE);' "$@"
}

WREL=$(sed -n "s/^const MWW_RELEASE = '\(.*\)';/\1/p" "$REPO/website/src/bootstrap.php")
t "Webseite und VERSION gleich" '[[ "$WREL" == "$(cat "$REPO/VERSION")" ]]'
t "Server weiter an der Wurzel (App-Seite)" '[[ "$(curl -s $B/app)" == *"Android-App"* || "$(curl -s $B/app)" == *"Anmelden"* ]]'
t "Server-API an der Wurzel" '[[ $(code $B/api/state) == 401 ]]'
t "Server liefert Texte für die Webseite (/api/site)" '[[ "$(curl -s $B/api/site)" == *"\"site\""* && "$(curl -s $B/api/site)" == *"Kurz Bescheid"* ]]'
h=$(check web prod $WV)
t "Webseite: Health wie vor dem Umschalten" '[[ "$h" == *"\"ok\":true"* && "$h" == *"\"version\":\"$WV\""* ]]'
t "Webseite: findet den Server auf derselben Weiche" '[[ "$h" == *"\"backend_ok\":true"* ]]' || echo "$h"

root=$(curl -s $B/)
t "Wurzel zeigt Besuchern die Webseite" '[[ "$root" == *"Kurz Bescheid sagen."* ]]'
t "…mit Dateien aus /web/assets" '[[ "$root" == *"/web/assets/site.css"* && $(code $B/web/assets/site.css) == 200 ]]'
t "…und Links an der Wurzel" '[[ "$root" == *"href=\"/datenschutz\""* && "$(curl -s $B/datenschutz)" == *"Was gespeichert wird"* ]]'
t "/start zeigt immer die Webseite (auch Angemeldeten)" '[[ "$(curl -s $B/start)" == *"Kurz Bescheid sagen."* ]]'
t "…Startseiten-Links an der Wurzel über /start" '[[ "$root" == *"href=\"/start#funktionen\""* ]]'
t "Server verlinkt die Webseite" '[[ "$(curl -s $B/app)" == *"/start\">Webseite</a>"* ]]'
cp "$R/areas/web/data/app.php" "$TMP/prof.bak"; sed -i "s#'/', '/start', #'/', #" "$R/areas/web/data/app.php"
oldprof=$(grep root_paths "$R/areas/web/data/app.php" | grep -c "'/start'" || true); st=$(curl -s $B/start)
t "/start klappt auch mit altem Profil (ohne /start)" '[[ $oldprof == 0 && "$st" == *"Kurz Bescheid sagen."* ]]'
cp "$TMP/prof.bak" "$R/areas/web/data/app.php"
t "Anmelden bleibt beim Server" '[[ "$(curl -s -o /dev/null -w "%{redirect_url}" $B/anmelden)" != *"/web"* && $(code $B/anmelden) != 404 ]]'
t "Englisch über die Browser-Sprache" '[[ "$(curl -s -H "Accept-Language: en-GB,en;q=0.9" $B/)" == *"Just let us know."* ]]'
t "Englisch umschaltbar (?lang=en, merkt sich die Wahl)" '[[ "$(curl -s "$B/web/?lang=en")" == *"lang=\"en\""* && "$(curl -s -b "mww_lang=en" $B/web/datenschutz)" == *"What is stored"* ]]'
home=$(curl -s -D "$TMP/h.txt" $B/web/)
t "Webseite unter /web/" '[[ "$home" == *"Kurz Bescheid sagen."* && "$home" == *"In drei Schritten startklar"* ]]'
t "Anmelden führt zum Server" '[[ "$home" == *"href=\"$B/anmelden\""* ]]'
t "Assets der Webseite über die Weiche" '[[ $(code $B/web/assets/site.css) == 200 && $(code $B/web/assets/site.js) == 200 ]]'
t "Links der Webseite mit /web davor" '[[ "$home" == *"/web/assets/site.css"* && "$home" == *"href=\"/web/datenschutz\""* ]]'
t "Sicherheits-Header der Webseite" 'grep -qi "x-frame-options: DENY" "$TMP/h.txt" && grep -qi "content-security-policy" "$TMP/h.txt" && ! grep -qi "x-powered-by" "$TMP/h.txt"'
t "Datenschutz" '[[ "$(curl -s $B/web/datenschutz)" == *"Was gespeichert wird"* ]]'
t "Impressum ohne Text: 404" '[[ $(code $B/web/impressum) == 404 ]]'
t "Webseite /health" '[[ "$(curl -s $B/web/health)" == *"\"ok\":true"* ]]'
t "Webseite T privat" '[[ $(code $B/web/t/) == 403 ]]'
t "Server T privat" '[[ $(code $B/t/) == 403 ]]'
t "Webseite POST abgelehnt" '[[ $(code -X POST $B/web/) == 405 ]]'

# Eigene Domain für die Webseite (wie in /control › Webseite › Domains)
php -r 'require "weiche/Weiche.php"; Weiche::setArea("web"); $c = Weiche::config(); $c["hosts"] = ["web.example" => "prod", "q.web.example" => "q"]; Weiche::writeJson(Weiche::data("channels.json"), $c);'
t "Eigene Domain → Webseite an der Wurzel" '[[ "$(curl -s -H "Host: web.example" $B/)" == *"Kurz Bescheid sagen."* && "$(curl -s -H "Host: web.example" $B/)" == *"href=\"/datenschutz\""* ]]'
t "Eigene Domain Q → privat" '[[ $(code -H "Host: q.web.example" $B/) == 403 ]]'
t "Andere Domain bleibt beim Server" '[[ $(code -H "Host: mom.example" $B/api/state) == 401 ]]'

# Verwaltung: ein Login, Bereich über /control/@web
t "Verwaltung: Anmeldung" '[[ $(code $B/control) == 200 ]]'
t "Verwaltung unter /web/control leitet um" '[[ "$(curl -s -o /dev/null -w "%{redirect_url}" $B/web/control)" == *"/control/@web"* ]]'
t "Verwaltung: unbekannter Bereich ohne Anmeldung kein Inhalt" '[[ $(code $B/control/@nix) != 200 || "$(curl -s $B/control/@nix)" != *"Unbekannter"* ]]'

# Verwaltung angemeldet (Notzugang-Cookie wie nach dem Notzugang): Bereich wählen, Zustand, Hochladen, Zuweisen
echo '{"admins":[]}' > data/control.json
t "Verwaltung zeigt die Weiche-Version" '[[ "$(curl -s $B/control)" == *"Weiche 1."* ]]'
CK=$(php -r 'require "weiche/Weiche.php"; echo Weiche::cookie("ctl"), "=", rawurlencode(Weiche::sign("emergency|" . (time() + 600)));')
CS=$(php -r 'require "weiche/Weiche.php"; echo substr(hash_hmac("sha256", "csrf|notzugang", Weiche::secret()), 0, 32);')
ui=$(curl -s -b "$CK" $B/control/@web)
t "Verwaltung: Umschalter Server | Webseite" '[[ "$ui" == *">Server</a>"* && "$ui" == *"aria-current=\"page\">Webseite</a>"* ]]'
st=$(curl -s -b "$CK" -H "X-CSRF: $CS" -X POST -d '{}' $B/control/@web/api/state)
t "Verwaltung Webseite: eigene Versionen" '[[ "$st" == *"\"$WV\""* && "$st" != *"\"$SV\""* ]]'
st=$(curl -s -b "$CK" -H "X-CSRF: $CS" -X POST -d '{}' $B/control/@main/api/state)
t "Verwaltung Server: eigene Versionen" '[[ "$st" == *"\"$SV\""* && "$st" != *"\"$WV\""* ]]'

# Zugangs-Link (ab Weiche 1.7.2): /t/ gehört für Besucher der Webseite, muss aber auch den Link des Servers annehmen
tok() { php -r 'echo json_decode(file_get_contents($argv[1]), true)["channels"]["t"]["access"]["token"];' "$1"; }
MT=$(tok data/channels.json); WT=$(tok areas/web/data/channels.json)
t "Zugangs-Links: Server und Webseite haben eigene" '[[ -n "$MT" && -n "$WT" && "$MT" != "$WT" ]]'
t "Zugangs-Link des Servers öffnet T" '[[ $(code "$B/t/?zugang=$MT") == 302 && $(code -L -c "$TMP/jar" "$B/t/?zugang=$MT") == 200 && $(code -b "$TMP/jar" $B/t/api/state) == 401 ]]'
t "Zugangs-Link der Webseite öffnet deren T" '[[ $(code "$B/web/t/?zugang=$WT") == 302 ]]'
t "…Link des Servers gilt unter /web/t/ nicht" '[[ $(code "$B/web/t/?zugang=$MT") == 403 ]]'
t "Falscher oder leerer Zugangs-Link: 403" '[[ $(code "$B/t/?zugang=falsch") == 403 && $(code "$B/t/?zugang=") == 403 ]]'
lt=$(curl -s -b "$CK" -H "X-CSRF: $CS" -X POST -d '{"channel":"t"}' $B/control/@main/api/live)
t "Live-Test Server auf geschütztem T nicht rot" '[[ "$lt" == *"\"live\""* && "$lt" != *"\"level\":\"fail\""* ]]' || echo "$lt"
mkdir -p "$TMP/z/v9" && cp -r "$REPO/website/." "$TMP/z/v9/" && rm -rf "$TMP/z/v9/tests"
sed -i "s/define('MWW_VERSION', 'v0')/define('MWW_VERSION', 'v9')/" "$TMP/z/v9/src/bootstrap.php"
(cd "$TMP/z" && zip -qr ../web-v9.zip v9)
up=$(curl -s -b "$CK" -H "X-CSRF: $CS" -F "zip=@$TMP/web-v9.zip" $B/control/@web/api/upload)
t "Webseite hochladen landet im Bereich" '[[ "$up" == *"\"ok\":true"* && -f areas/web/versions/v9/index.php && ! -d versions/v9 ]]' || echo "$up"
as=$(curl -s -b "$CK" -H "X-CSRF: $CS" -X POST -d '{"channel":"t","version":"v9"}' $B/control/@web/api/assign)
t "Webseite T auf v9, Server unberührt" '[[ "$as" == *"\"ok\":true"* && "$(cat areas/web/data/channels.json)" == *"v9"* && "$(cat data/channels.json)" != *"v9"* ]]' || echo "$as"
t "Verlauf je Bereich" '[[ -f areas/web/data/history.jsonl && "$(cat areas/web/data/history.jsonl)" == *"v9"* ]]'
up=$(curl -s -b "$CK" -H "X-CSRF: $CS" -F "zip=@$TMP/web-v9.zip" $B/control/@main/api/upload)
t "Webseiten-ZIP im Server-Bereich abgelehnt" '[[ "$up" == *"\"ok\":false"* && ! -d versions/v9 ]]'

# Cron
out=$(php cron.php prod web 2>&1 || true)
t "Cron für den Bereich (ohne Automationen)" '[[ "$out" == *"keine Automationen"* ]]'
out=$(php cron.php prod 2>&1 || true)
t "Cron des Servers unverändert" '[[ "$out" == *"Mom Watch"* ]]'

# Abnahme der Webseite (statisch und live)
st=$(php -r 'require "weiche/Weiche.php"; require "weiche/Abnahme.php"; Weiche::setArea("web"); $r = Abnahme::static($argv[1]);
  foreach ($r["items"] as $i) if ($i["level"] === "fail") echo "FAIL ", $i["test"], ": ", $i["msg"] ?? "", "\n";
  echo "STATUS ", $r["status"], "\n";' "$WV" 2>&1)
t "Abnahme statisch (Webseite) nicht rot" '[[ "$st" != *"FAIL"* && "$st" == *"STATUS"* ]]'
[[ "$st" == *"FAIL"* ]] && echo "$st"
lv=$(php -r 'require "weiche/Weiche.php"; require "weiche/Abnahme.php"; Weiche::setArea("web"); $r = Abnahme::live("prod", $argv[1], null, $argv[2]);
  foreach ($r["items"] as $i) echo strtoupper($i["level"]), " ", $i["test"], ": ", $i["msg"] ?? "", "\n";
  echo "STATUS ", $r["status"], "\n";' "$B/web" "$WV" 2>&1)
t "Abnahme live (Webseite) nicht rot" '[[ "$lv" != *"FAIL"* && "$lv" == *"STATUS"* ]]'
echo "$lv" | grep -E "^(FAIL|WARN)" || true
t "Abnahme liegt im Bereich" '[[ -f areas/web/data/abnahme/$WV.json && ! -f data/abnahme/$WV.json ]]'

# Weiche per ZIP aktualisieren (ab 1.6.0)
WOLD=$(php -r 'require "weiche/Weiche.php"; echo Weiche::VERSION;')
st=$(curl -s -b "$CK" -H "X-CSRF: $CS" -X POST -d '{}' $B/control/@main/api/state)
t "Verwaltung meldet die Weiche-Version" '[[ "$st" == *"\"weiche\":\"$WOLD\""* ]]'
mkw() { rm -rf "$TMP/wz" "$TMP/$1.zip"; cp -r "$REPO/deploy/weiche" "$TMP/wz"; sed -i "s/const VERSION = '[0-9.]*'/const VERSION = '$2'/" "$TMP/wz/weiche/Weiche.php"; (cd "$TMP/wz" && eval "${3:-true}" && zip -qr "$TMP/$1.zip" .); }
cp data/channels.json "$TMP/ch-before.json"
mkw bad 9.9.9 'echo "<?php if (" > weiche/Kaputt.php'
r=$(curl -s -b "$CK" -H "X-CSRF: $CS" -F "zip=@$TMP/bad.zip" $B/control/@main/api/weiche-update)
t "Weiche-Update mit PHP-Fehler abgelehnt, nichts geändert" '[[ "$r" == *"\"ok\":false"* && "$r" == *"PHP-Fehler"* && ! -f weiche/Kaputt.php && "$(curl -s $B/control)" == *"Weiche $WOLD"* ]]' || echo "$r"
mkw old 1.0.0
r=$(curl -s -b "$CK" -H "X-CSRF: $CS" -F "zip=@$TMP/old.zip" $B/control/@main/api/weiche-update)
t "Weiche-Downgrade nur mit Bestätigung" '[[ "$r" == *"Downgrade"* && "$(curl -s $B/control)" == *"Weiche $WOLD"* ]]' || echo "$r"
r=$(curl -s -b "$CK" -H "X-CSRF: $CS" -F "zip=@$TMP/web-v9.zip" $B/control/@main/api/weiche-update)
t "Webseiten-ZIP ist keine Weiche" '[[ "$r" == *"kein Weiche-Paket"* ]]'
mkw new 9.1.0 'mkdir -p x && echo nein > x/fremd.txt && echo "APP_URL=boese" > env/prod.env'
r=$(curl -s -b "$CK" -H "X-CSRF: $CS" -F "zip=@$TMP/new.zip" -F profiles=1 $B/control/@web/api/weiche-update)
t "Weiche-Update per ZIP (auch aus dem Bereich Webseite)" '[[ "$r" == *"\"ok\":true"* && "$r" == *"\"to\":\"9.1.0\""* && "$(curl -s $B/control)" == *"Weiche 9.1.0"* ]]' || echo "$r"
t "…Selbsttest grün" '[[ "$r" == *"\"selftest\":{\"status\":\"ok\""* ]]'
t "…alte Weiche gesichert" 'compgen -G "data/weiche-backup/$WOLD-*/index.php" >/dev/null && grep -q "VERSION = '"'"'$WOLD" data/weiche-backup/$WOLD-*/weiche/Weiche.php'
t "…Kanäle, env/, Versionen und fremde Dateien unberührt" '[[ "$(cat data/channels.json)" == "$(cat $TMP/ch-before.json)" && "$(cat env/prod.env)" != *"boese"* && -f versions/$SV/index.php && -f areas/web/versions/$WV/index.php && ! -e x ]]'
t "…Server und Webseite laufen weiter" '[[ "$(curl -s $B/)" == *"Kurz Bescheid sagen."* && $(code $B/api/state) == 401 ]]'
t "…im Verlauf" '[[ "$(cat areas/web/data/history.jsonl)" == *"\"action\":\"weiche\""* ]]'

# Von GitHub holen (ab Weiche 1.7.0): Releases build-11 (gut) und build-12 (falsche Prüfsumme) auf der nachgebauten API
api() { curl -s -b "$CK" -H "X-CSRF: $CS" -X POST -d "${3:-{\}}" "$B/control/@$1/api/$2"; }
for b in 11 12; do
  mkdir -p "$TMP/gh/$b" "$TMP/ghz/$b/s/v$b" "$TMP/ghz/$b/w/v$b"
  cp -r "$REPO/server/." "$TMP/ghz/$b/s/v$b/"; rm -rf "$TMP/ghz/$b/s/v$b/tests"
  sed -i "s/define('MW_VERSION', 'v0')/define('MW_VERSION', 'v$b')/" "$TMP/ghz/$b/s/v$b/src/bootstrap.php"
  cp -r "$REPO/website/." "$TMP/ghz/$b/w/v$b/"; rm -rf "$TMP/ghz/$b/w/v$b/tests"
  sed -i "s/define('MWW_VERSION', 'v0')/define('MWW_VERSION', 'v$b')/" "$TMP/ghz/$b/w/v$b/src/bootstrap.php"
  (cd "$TMP/ghz/$b/s" && zip -qr "$TMP/gh/$b/momwatch-server.zip" "v$b")
  (cd "$TMP/ghz/$b/w" && zip -qr "$TMP/gh/$b/momwatch-website.zip" "v$b")
  mkw "w$b" "9.$((b - 9)).0" && cp "$TMP/w$b.zip" "$TMP/gh/$b/momwatch-weiche.zip"
  echo "9.$((b - 9)).0" > "$TMP/gh/$b.weiche"
done
g=$(api main gh-state)
t "GitHub: ohne Token Hinweis statt Fehler" '[[ "$g" == *"\"ok\":true"* && "$g" == *"Kein GitHub-Token"* && "$g" == *"\"enabled\":true"* ]]' || echo "$g"
echo -n "github_pat_test_0123456789abcdefghij" > shared/prod/storage/github-token.txt
g=$(api main gh-state)
t "GitHub: nutzt das Token der App (Server › System)" '[[ "$g" == *"\"token\":\"app\""* && "$g" == *"\"build\":12"* && "$g" == *"\"release\":\"0.11.0\""* ]]' || echo "$g"
t "GitHub: Token taucht nie in der Antwort auf" '[[ "$g" != *"github_pat_"* && "$(curl -s -b "$CK" $B/control)" != *"github_pat_"* ]]'
t "GitHub: neueste Weiche aus dem Release" '[[ "$g" == *"\"weiche\":\"9.3.0\""* ]]'
w=$(api web gh-state)
t "GitHub Webseite: eigene Datei, gleiches Repo und Token" '[[ "$w" == *"momwatch-website.zip"* && "$w" == *"\"token\":\"app\""* && "$w" == *"\"build\":11"* ]]' || echo "$w"
r=$(api main gh-fetch '{"build":12}')
t "GitHub: falsche Prüfsumme → nichts übernommen" '[[ "$r" == *"\"ok\":false"* && "$r" == *"Prüfsumme"* && ! -d versions/v12 ]]' || echo "$r"
before=$(cat data/channels.json)
r=$(api main gh-fetch '{"build":11,"to_t":true}')
t "GitHub: Server v11 geholt wie ein Upload (Abnahme, auf T)" '[[ "$r" == *"\"ok\":true"* && "$r" == *"\"version\":\"v11\""* && "$r" == *"\"audit\""* && -f versions/v11/index.php ]]' || echo "$r" | head -c 600
t "…nur T umgeschaltet, Q und Prod unverändert" '[[ "$(php -r "echo json_decode(file_get_contents(\"data/channels.json\"),true)[\"channels\"][\"t\"][\"version\"];")" == v11 && "$(php -r "\$c=json_decode(file_get_contents(\"data/channels.json\"),true)[\"channels\"]; echo \$c[\"prod\"][\"version\"],\$c[\"q\"][\"version\"];")" == "$(php -r "\$c=json_decode(\$argv[1],true)[\"channels\"]; echo \$c[\"prod\"][\"version\"],\$c[\"q\"][\"version\"];" "$before")" ]]'
t "…im Verlauf „von GitHub build-11 (0.11.0)“" '[[ "$(tail -n 3 data/history.jsonl)" == *"von GitHub build-11 (0.11.0)"* ]]'
t "…keine Download-Reste" '! compgen -G "data/.gh-*" >/dev/null'
r=$(api main gh-fetch '{"build":11}')
t "GitHub: schon vorhandene Version nicht doppelt" '[[ "$r" == *"schon vorhanden"* ]]'
g=$(api main gh-state)
t "GitHub: v11 jetzt als vorhanden markiert" '[[ "$g" == *"\"build\":11,"*"\"have\":true"* ]]'
r=$(api web gh-fetch '{"build":11}')
t "GitHub Webseite: v11 landet im Bereich Webseite" '[[ "$r" == *"\"ok\":true"* && -f areas/web/versions/v11/index.php ]]' || echo "$r" | head -c 600
r=$(api main gh-token '{"token":"kein-token"}')
t "GitHub: ungültiges Token abgelehnt" '[[ "$r" == *"\"ok\":false"* && ! -f data/github-token.txt ]]'
r=$(api main gh-token '{"token":"github_pat_eigen_0123456789abcdefghij"}')
t "GitHub: eigenes Token der Weiche gespeichert und geprüft" '[[ "$r" == *"\"ok\":true"* && -f data/github-token.txt && "$(api main gh-state)" == *"\"token\":\"weiche\""* ]]' || echo "$r"
t "…data/ für Besucher gesperrt" '[[ $(code $B/data/github-token.txt) != 200 || "$(curl -s $B/data/github-token.txt)" != *"github_pat_"* ]]'
r=$(api main gh-weiche '{"build":12,"profiles":true}')
t "GitHub: Weiche mit falscher Prüfsumme abgelehnt" '[[ "$r" == *"Prüfsumme"* && "$(curl -s $B/control)" == *"Weiche 9.1.0"* ]]' || echo "$r"
r=$(api web gh-weiche '{"build":11,"profiles":true}')
t "GitHub: Weiche 9.1.0 → 9.2.0 (Sicherung, Selbsttest)" '[[ "$r" == *"\"ok\":true"* && "$r" == *"\"to\":\"9.2.0\""* && "$r" == *"\"selftest\":{\"status\":\"ok\""* && "$(curl -s $B/control)" == *"Weiche 9.2.0"* ]]' || echo "$r"
t "…Server und Webseite laufen weiter" '[[ "$(curl -s $B/)" == *"Kurz Bescheid sagen."* && $(code $B/api/state) == 401 ]]'
r=$(api main gh-weiche '{"build":11}')
t "GitHub: gleiche Weiche nicht noch einmal" '[[ "$r" == *"schon installiert"* ]]'
t "GitHub: ohne Anmeldung kein Zugriff" '[[ "$(curl -s -X POST -d "{}" $B/control/@main/api/gh-state)" == *"\"ok\":false"* ]]'

if grep -qiE "fatal|warning|deprecated|notice" "$TMP/server.log"; then echo "  ✗ PHP-Fehler im Log:"; grep -iE "fatal|warning|deprecated|notice" "$TMP/server.log" | head; fail=1; else echo "  ✓ keine PHP-Fehler im Log"; fi
[[ -f data/weiche.log ]] && { echo "  ✗ Weiche-Fehlerprotokoll:"; head data/weiche.log; fail=1; }
exit $fail
