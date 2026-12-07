#!/usr/bin/env bash
# Test hinter der echten Weiche (deploy/weiche): Version hochladen wie /control, Health-Check wie vor dem Umschalten,
# Kanäle Prod und T, Cron über cron.php, Abnahme (statisch + live). SQLite, ohne SSO und ohne echte Push-Dienste.
set -euo pipefail
cd "$(dirname "$0")/.."
SRV=$(pwd)
TMP=$(mktemp -d)
R=$TMP/root
V=v7
cp -r ../deploy/weiche "$R"
mkdir -p "$R/versions/$V"
cp -r "$SRV/." "$R/versions/$V/"
rm -rf "$R/versions/$V/tests"
sed -i "s/define('MW_VERSION', 'v0')/define('MW_VERSION', '$V')/" "$R/versions/$V/src/bootstrap.php"
cd "$R"
# Wie Apache mit der .htaccess der Weiche: alles läuft über /index.php (der eingebaute Server setzt SCRIPT_NAME sonst anders)
printf '<?php $_SERVER["SCRIPT_NAME"] = "/index.php"; $_SERVER["SCRIPT_FILENAME"] = "%s/index.php"; chdir("%s"); require "%s/index.php";\n' "$R" "$R" "$R" > "$TMP/router.php"
php -S 127.0.0.1:8766 "$TMP/router.php" >"$TMP/server.log" 2>&1 &
PID=$!
trap 'kill $PID; rm -rf "$TMP"' EXIT
sleep 1
B=http://127.0.0.1:8766
fail=0
t() { if eval "$2"; then echo "  ✓ $1"; else echo "  ✗ $1"; fail=1; fi; }
# Gesundheits-Check genau so, wie die Weiche ihn vor dem Umschalten aufruft (Konstanten des Ziel-Kanals, migrate=true)
check() {
  php -r 'require "weiche/Weiche.php"; [$ch,$v]=[$argv[1],$argv[2]];
    Weiche::defineFor($ch, $v, ["base" => $ch === "prod" ? "" : "/$ch", "dir" => "", "origin" => "https://mom.example.at"]);
    chdir("versions/$v"); ob_start(); require "health.php"; $h = Health::check(true, true); ob_end_clean();
    echo json_encode($h, JSON_UNESCAPED_UNICODE);' "$1" "$V"
}

h=$(check t)
t "Erste Version: Health ok ohne Konfiguration (blockiert das Umschalten nicht)" '[[ "$h" == *"\"ok\":true"* && "$h" == *"Einrichtungs-Assistent"* ]]'
t "Health meldet Versionsnummer = Ordner" '[[ "$h" == *"\"version\":\"$V\""* ]]'
t "Monitoring /health ohne Konfiguration: nicht ok (503)" '[[ "$(curl -s $B/health)" == *"\"configured\":false"* && $(curl -s -o /dev/null -w "%{http_code}" $B/health) == 503 ]]'
t "Ohne Konfiguration: andere Pfade 503, kein Assistent" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/env/prod.env) == 503 && "$(curl -s $B/api/state)" != *"einrichten"* ]]'
t "Assistent erscheint auf Prod" '[[ "$(curl -s $B/)" == *"Mom Watch einrichten"* ]]'
t "T ist privat (Zugangs-Link nötig)" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/t/) == 403 ]]'
t "T: /health bleibt offen" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/t/health) != 403 ]]'

# Einrichtung wie durch den Assistenten (env/prod.env gilt für alle Kanäle)
cat > env/prod.env <<ENV
APP_URL=https://mom.example.at
DB_DRIVER=sqlite
DB_PATH=$TMP/db.sqlite
NTFY_SERVER=http://127.0.0.1:9/
CRON_KEY=geheim
ENV
h=$(check prod)
t "Prod: Health mit Datenbank und Migration" '[[ "$h" == *"\"ok\":true"* && "$h" == *"001_init"* ]]'
h=$(check t)
t "T: nutzt env/prod.env mit eigenen Tabellen" '[[ "$h" == *"\"ok\":true"* && "$h" == *"001_init"* ]]'
tables=$(php -r '$p=new PDO("sqlite:".$argv[1]); echo implode(",", $p->query("SELECT name FROM sqlite_master WHERE type=\"table\"")->fetchAll(PDO::FETCH_COLUMN));' "$TMP/db.sqlite")
t "Tabellen mw_ (Prod) und t_mw_ (T) getrennt" '[[ "$tables" == *"mw_members"* && "$tables" == *"t_mw_members"* ]]'

hdr=$(curl -s -D - -o "$TMP/app.html" $B/app)
t "Öffentliche App-Seite (Abnahme-Startseite)" '[[ "$hdr" == *" 200"* ]] && grep -q "Android-App\|Anmelden" "$TMP/app.html"'
t "Sicherheits-Header" '[[ "$hdr" == *"X-Frame-Options: DENY"* && "$hdr" == *"Cross-Origin-Opener-Policy"* && "$hdr" != *"X-Powered-By"* ]]'
t "Assets über die Weiche" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/assets/app.css) == 200 ]]'
t "API ohne Kopplung: 401" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/api/state) == 401 ]]'
t "Web-Timer /cron/<Schlüssel>" '[[ "$(curl -s $B/cron/geheim)" == *"\"ok\":true"* ]]'
t "Web-Timer auf T (offen trotz Zugangsschutz)" '[[ "$(curl -s $B/t/cron/geheim)" == *"\"ok\":true"* ]]'
t "Web-Timer mit falschem Schlüssel: 403" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/cron/falsch) == 403 ]]'
out=$(php cron.php prod 2>&1 || true)
t "Cron über die Weiche (php cron.php prod)" '[[ "$out" == *"Mom Watch"* ]]'
out=$(php cron.php t 2>&1 || true)
t "Cron für T" '[[ "$out" == *"Mom Watch"* ]]'
t "Gemerkte Adresse für den Cron" '[[ "$(cat shared/t/storage/app-url.txt)" == "$B/t" ]]'

st=$(php -r 'require "weiche/Weiche.php"; require "weiche/Abnahme.php"; $r = Abnahme::static($argv[1]);
  foreach ($r["items"] as $i) if ($i["level"] === "fail") echo "FAIL ", $i["test"], ": ", $i["msg"] ?? $i["text"] ?? json_encode($i), "\n";
  echo "STATUS ", $r["status"], "\n";' "$V" 2>&1)
t "Abnahme statisch nicht rot" '[[ "$st" != *"FAIL"* && "$st" == *"STATUS"* ]]' || true
[[ "$st" == *"FAIL"* ]] && echo "$st"
lv=$(php -r 'require "weiche/Weiche.php"; require "weiche/Abnahme.php"; $r = Abnahme::live("prod", $argv[1], null, $argv[2]);
  foreach ($r["items"] as $i) echo strtoupper($i["level"]), " ", $i["test"], ": ", $i["msg"] ?? $i["text"] ?? "", "\n";
  echo "STATUS ", $r["status"], "\n";' "$B" "$V" 2>&1)
t "Abnahme live nicht rot" '[[ "$lv" != *"FAIL"* && "$lv" == *"STATUS"* ]]'
echo "$lv" | grep -E "^(FAIL|WARN)" || true

if grep -qiE "fatal|warning|deprecated|notice" "$TMP/server.log"; then echo "  ✗ PHP-Fehler im Log:"; grep -iE "fatal|warning|deprecated|notice" "$TMP/server.log" | head; fail=1; else echo "  ✓ keine PHP-Fehler im Log"; fi
[[ -f data/weiche.log ]] && { echo "  ✗ Weiche-Fehlerprotokoll:"; head data/weiche.log; fail=1; }
exit $fail
