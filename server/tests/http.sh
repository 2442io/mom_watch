#!/usr/bin/env bash
# HTTP-Rauchtest mit dem eingebauten PHP-Server (SQLite, ohne SSO und ohne echte Push-Dienste).
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
# Standard: SQLite. Mit MW_TEST_MYSQL=1 wird über den Einrichtungs-Assistenten mit MySQL eingerichtet (CI).
if [[ -z "${MW_TEST_MYSQL:-}" ]]; then
cat > "$TMP/.env" <<ENV
APP_URL=http://127.0.0.1:8765
DB_DRIVER=sqlite
DB_PATH=$TMP/db.sqlite
NTFY_SERVER=http://127.0.0.1:9/
CRON_KEY=geheim
SSO_URL=https://sso.example.at
ENV
fi
export MW_DATA_DIR=$TMP MW_ENV_FILE=$TMP/.env MW_TEST_SUB=sub-chris MW_TEST_NAME=Christoph
php -S 127.0.0.1:8765 -t public public/index.php >"$TMP/server.log" 2>&1 &
PID=$!
trap 'kill $PID; rm -rf "$TMP"' EXIT
sleep 1
B=http://127.0.0.1:8765
fail=0
t() { if eval "$2"; then echo "  ✓ $1"; else echo "  ✗ $1"; fail=1; fi; }

if [[ -n "${MW_TEST_MYSQL:-}" ]]; then
  t "Assistent erscheint ohne Konfiguration" '[[ "$(curl -s $B/)" == *"Mom Watch einrichten"* ]]'
  t "Assistent nur auf der Startseite (sonst 503)" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/api/state) == 503 && $(curl -s -o /dev/null -w "%{http_code}" $B/env/prod.env) == 503 ]]'
  t "Assistent ohne Konfigurations-Schlüssel im HTML" '! curl -s $B/ | grep -qiE "DB_PASS|<\\?php"'
  r=$(curl -s -X POST --data-urlencode "appurl=$B" -d "dbhost=127.0.0.1&dbport=3306&dbname=momwatch&dbuser=root&dbpw=root&dbprefix=mw_&ssourl=https://sso.example.at" --data-urlencode "ntfyserver=http://127.0.0.1:9/" $B/)
  t "Assistent richtet MySQL ein" '[[ "$r" == *"Eingerichtet"* && -f "$TMP/.env" ]]'
  sed -i 's/^CRON_KEY=.*/CRON_KEY="geheim"/' "$TMP/.env"
  t "Assistent danach gesperrt" '[[ "$(curl -s $B/)" != *"Mom Watch einrichten"* ]]'
fi
home=$(curl -s $B/)
t "Startseite für Kinder" '[[ "$home" == *"Alle sind zu Hause"* ]]'
csrf=$(curl -s $B/handy | grep -o 'name="csrf" value="[^"]*"' | head -1 | sed 's/.*value="//;s/"//' || true)
t "Formulare mit CSRF" '[[ -n "$csrf" ]]'
net=$(curl -s $B/netzwerke | grep -o '/netzwerke/[a-z0-9]\{16\}' | head -1 | sed 's#.*/##' || true)
t "Erstes Netzwerk „Familie“ angelegt" '[[ ${#net} -eq 16 && "$(curl -s $B/netzwerke/$net)" == *"Gründer"* ]]'
loc=$(curl -s -o /dev/null -w '%{redirect_url}' -X POST -d "csrf=$csrf&do=add_mama&name=Mama&phone=%2B43664" $B/netzwerke/$net)
code=$(echo "$loc" | sed 's/.*pair=//;s/&.*//')
t "Mama angelegt, Kopplungs-Code" '[[ ${#code} -eq 6 && "$(curl -s "$loc")" == *"Kopplungs-Code"* ]]'
t "POST ohne CSRF abgelehnt" '[[ $(curl -s -o /dev/null -w "%{http_code}" -X POST -d "do=profile&name=X" $B/handy) == 400 ]]'
loc=$(curl -s -o /dev/null -w '%{redirect_url}' -X POST -d "csrf=$csrf&do=invite" $B/netzwerke/$net)
inv=$(echo "$loc" | sed 's/.*link=//;s/#.*//')
t "Einladungs-Link" '[[ ${#inv} -ge 20 && "$(curl -s "$loc")" == *"/einladung/$inv"* ]]'
t "Einladung für Mitglieder leitet ins Netzwerk" '[[ "$(curl -s -o /dev/null -w "%{redirect_url}" $B/einladung/$inv)" == *"/netzwerke/$net" ]]'
t "Ungültige Einladung: 410" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/einladung/xxxxxxxxxxxxxxxxxxxxxxxx) == 410 ]]'
loc=$(curl -s -o /dev/null -w '%{redirect_url}' -X POST -d "csrf=$csrf&do=create&name=Wanderfreunde" $B/netzwerke)
t "Zweites Netzwerk" '[[ "$loc" == *"/netzwerke/"* && "$(curl -s $B/netzwerke)" == *"Wanderfreunde"* ]]'
t "Formular „unterwegs“" '[[ "$(curl -s $B/unterwegs)" == *"Zurück spätestens"* ]]'
until=$(TZ=Europe/Vienna date -d '+2 hours' +%Y-%m-%dT%H:%M)
loc=$(curl -s -o /dev/null -w '%{redirect_url}' -X POST -d "csrf=$csrf&activity=wandern&title=Hochschwab&when=now&networks[]=$net" --data-urlencode "until=$until" --data-urlencode "link=komoot.de/tour/1" $B/unterwegs)
mid=$(echo "$loc" | sed 's#.*/m/##')
trip=$(curl -s "$loc")
t "Eigene Meldung mit Tour-Link" '[[ "$trip" == *"Hochschwab"* && "$trip" == *"https://komoot.de/tour/1"* ]]'
t "Offene Tour zeigt Karte (OpenStreetMap)" '[[ "$trip" == *"id=\"karte-map\""* && "$trip" == *"leaflet.js"* ]]'
t "Route als JSON (noch leer)" '[[ "$(curl -s $B/m/${mid%%\?*}/route)" == *"\"points\":[]"* ]]'
t "Leaflet und Karten-Skript ausgeliefert" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/assets/leaflet/leaflet.js) == 200 && $(curl -s -o /dev/null -w "%{http_code}" $B/assets/track.js) == 200 ]]'
t "Fremde Route: 404" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/m/0123456789abcdef/route) == 404 ]]'
curl -s -o /dev/null -X POST -d "csrf=$csrf&do=extend&minutes=60&reason=Hütte+offen" $B/m/$mid
t "Verlängern mit Grund" '[[ "$(curl -s $B/m/$mid)" == *"Hütte offen"* ]]'
curl -s -o /dev/null -X POST -d "csrf=$csrf&do=cancel&reason=Wetter" $B/m/$mid
t "Abbrechen mit Grund" '[[ "$(curl -s $B/m/$mid)" == *"Abgebrochen"* ]]'
loc=$(curl -s -o /dev/null -w '%{redirect_url}' -X POST -d "csrf=$csrf&activity=eigen&activity_label=Auszeit&when=now&networks[]=$net" --data-urlencode "activity_emoji=🧘" --data-urlencode "until=$until" $B/unterwegs)
t "Eigene Aktivität im Web" '[[ "$(curl -s "$loc")" == *"Auszeit"* && "$(curl -s $B/unterwegs)" == *"eigen:Auszeit"* ]]'
curl -s -o /dev/null -X POST -d "csrf=$csrf&do=cancel&reason=Test" $B/m/$(echo "$loc" | sed 's#.*/m/##')
tok=$(curl -s -X POST -H 'Content-Type: application/json' -d "{\"code\":\"$code\",\"device\":\"Samsung\"}" $B/api/pair | php -r 'echo json_decode(stream_get_contents(STDIN),true)["token"] ?? "";')
t "App koppelt sich" '[[ ${#tok} -eq 64 ]]'
t "API ohne Token: 401" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/api/state) == 401 ]]'
st=$(curl -s -H "Authorization: Bearer $tok" -X POST -H 'Content-Type: application/json' -d '{"activity":"einkaufen","minutes":30,"lat":47.1,"lng":15.4}' $B/api/checkins)
t "Check-in über API" '[[ "$st" == *"\"status\":\"active\""* ]]'
t "Kinder sehen den Check-in" '[[ "$(curl -s $B/)" == *"Mama ist unterwegs"* ]]'
cid=$(echo "$st" | php -r 'echo json_decode(stream_get_contents(STDIN),true)["checkin"]["id"];')
st=$(curl -s -H "Authorization: Bearer $tok" -X POST -H 'Content-Type: application/json' -d '{"minutes":15}' $B/api/checkins/$cid/extend)
t "Verlängern" '[[ "$st" == *"\"extensions\":1"* ]]'
st=$(curl -s -H "Authorization: Bearer $tok" -X POST -H 'Content-Type: application/json' -d '{"reason":"Ruft Rettung (144)"}' $B/api/sos)
t "SOS" '[[ "$st" == *"\"status\":\"sos\""* ]]'
t "Alarm sichtbar für Kinder" '[[ "$(curl -s $B/)" == *"Mama braucht Hilfe"* ]]'
curl -s -o /dev/null -X POST -d "csrf=$csrf" $B/c/$cid/care
t "Ich kümmere mich" '[[ "$(curl -s $B/)" == *"Christoph kümmert sich"* ]]'
st=$(curl -s -H "Authorization: Bearer $tok" -X POST $B/api/checkins/$cid/finish)
t "Bin zurück" '[[ "$st" == *"\"checkin\":null"* ]]'
# App: Netzwerke verwalten (Christoph koppelt sein eigenes Handy)
loc=$(curl -s -o /dev/null -w '%{redirect_url}' -X POST -d "csrf=$csrf&do=pair_me" $B/handy)
mycode=$(echo "$loc" | sed 's/.*pair=//;s/&.*//')
ktok=$(curl -s -X POST -H 'Content-Type: application/json' -d "{\"code\":\"$mycode\",\"device\":\"Pixel\"}" $B/api/pair | php -r 'echo json_decode(stream_get_contents(STDIN),true)["token"] ?? "";')
t "Eigenes Handy gekoppelt" '[[ ${#ktok} -eq 64 ]]'
A=(-s -H "Authorization: Bearer $ktok" -H 'Content-Type: application/json')
r=$(curl "${A[@]}" $B/api/networks)
t "App: Netzwerke mit Mitgliedern" '[[ "$r" == *"\"can_manage\":true"* && "$r" == *"Mama"* ]]'
r=$(curl "${A[@]}" -X POST -d '{"name":"Laufgruppe"}' $B/api/networks)
t "App: Netzwerk anlegen" '[[ "$r" == *"Laufgruppe"* ]]'
r=$(curl "${A[@]}" -X POST $B/api/networks/$net/invite)
link=$(echo "$r" | php -r 'echo json_decode(stream_get_contents(STDIN),true)["link"] ?? "";')
t "App: Einladungs-Link" '[[ "$link" == "$B/einladung/"* ]]'
r=$(curl "${A[@]}" -X POST -d '{"name":"Oma","phone":"+43 1"}' $B/api/networks/$net/add_mama)
t "App: Oma anlegen mit Code" '[[ $(echo "$r" | php -r "echo strlen(json_decode(stream_get_contents(STDIN),true)[\"code\"] ?? \"\");") -eq 6 ]]'
r=$(curl "${A[@]}" -X POST -d "{\"token\":\"$link\"}" $B/api/invites/accept)
t "App: Einladung annehmen (schon Mitglied, bleibt gültig)" '[[ "$r" == *"\"ok\":true"* ]]'
r=$(curl "${A[@]}" -X POST -d '{"email":"freundin@beispiel.at"}' $B/api/networks/$net/invite_email)
t "App: per E-Mail einladen" '[[ "$r" == *"\"ok\":true"* && "$r" == *"freundin@beispiel.at"* && "$r" == *"\"link\""* ]]' || echo "$r"
t "App: Zustand enthält Einladungen" '[[ "$(curl "${A[@]}" $B/api/state)" == *"\"invites\":[]"* ]]'
t "App: unbekannte Einladung ablehnen → 404" '[[ $(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $ktok" -X POST $B/api/invites/0123456789abcdef/decline) == 404 ]]'
t "Kopplungscode mit Leerzeichen eingefügt" '[[ $(curl -s -o /dev/null -w "%{http_code}" -X POST -H "Content-Type: application/json" -d "{\"code\":\" 000 000 \"}" $B/api/pair) != 500 ]]'
r=$(curl "${A[@]}" $B/api/chats)
t "App: Chat-Übersicht" '[[ "$r" == *"\"key\":\"n-$net\""* ]]' || echo "$r"
r=$(curl "${A[@]}" -X POST -d '{"text":"Hallo zusammen"}' $B/api/chats/n-$net)
t "App: Nachricht ans Netzwerk" '[[ "$r" == *"Hallo zusammen"* && "$r" == *"\"mine\":true"* ]]' || echo "$r"
t "App: fremder Chat → 404" '[[ $(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $ktok" $B/api/chats/n-0123456789abcdef) == 404 ]]'
t "App: Mama hat keinen Chat" '[[ $(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $tok" $B/api/chats) == 404 ]]'
t "Web: Chat" '[[ "$(curl -s $B/nachrichten/n-$net)" == *"Hallo zusammen"* ]]'
mid=$(echo "$r" | php -r '$j=json_decode(stream_get_contents(STDIN),true); echo end($j["messages"])["id"];')
r=$(curl "${A[@]}" -X POST -d "{\"id\":\"$mid\",\"emoji\":\"👍\"}" $B/api/chats/n-$net/react)
t "App: Reaktion" '[[ "$r" == *"\"$mid\""* && "$r" == *"\"mine\":true"* ]]' || echo "$r"
t "App: Reaktionen beim Nachladen" '[[ "$(curl "${A[@]}" "$B/api/chats/n-$net?after=99999999999")" == *"\"reactions\":{\"$mid\""* ]]'
curl -s -o /dev/null -X POST -d "csrf=$csrf&react=$mid" --data-urlencode "emoji=❤️" $B/nachrichten/n-$net
t "Web: Reaktion an der Nachricht" '[[ "$(curl -s $B/nachrichten/n-$net)" == *"class=\"react"*"❤️"* ]]'
pngb64=iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==
r=$(curl "${A[@]}" -X POST -d "{\"text\":\"\",\"file\":{\"name\":\"berg.png\",\"data\":\"$pngb64\"}}" $B/api/chats/n-$net)
fid=$(echo "$r" | php -r '$j=json_decode(stream_get_contents(STDIN),true); foreach($j["messages"] as $g) if($g["file"]) echo $g["id"];')
t "App: Foto senden" '[[ -n "$fid" && "$r" == *"\"image\":true"* ]]'
curl -s -D "$TMP/img.h" -o "$TMP/img.png" -H "Authorization: Bearer $ktok" $B/api/chats/n-$net/file/$fid
t "App: Foto laden (nur mit Anmeldung)" '[[ "$(base64 -w0 "$TMP/img.png")" == "$pngb64" ]] && grep -qi "^content-type: image/png" "$TMP/img.h" && grep -qi "nosniff" "$TMP/img.h" && [[ $(curl -s -o /dev/null -w "%{http_code}" $B/api/chats/n-$net/file/$fid) != 200 ]]'
printf '<html><script>alert(1)</script>' > "$TMP/x.html"
loc=$(curl -s -o /dev/null -w '%{redirect_url}' -F "csrf=$csrf" -F "text=Plan" -F "file=@$TMP/x.html;type=text/html" $B/nachrichten/n-$net)
page=$(curl -s $B/nachrichten/n-$net)
t "Web: Datei hochladen" '[[ "$loc" != *"ok="* && "$page" == *"x.html"* && "$page" == *"<img src="* ]]'
wid=$(echo "$page" | grep -o "datei/[a-f0-9]\{16\}\"[^>]*>📎" | head -1 | cut -c7-22)
curl -s -D "$TMP/f.h" -o /dev/null $B/nachrichten/n-$net/datei/$wid
t "Web: HTML-Datei nur als Download" '[[ -n "$wid" ]] && grep -qi "^content-type: application/octet-stream" "$TMP/f.h" && grep -qi "content-disposition: attachment" "$TMP/f.h"'
nonce=$(php -r 'echo bin2hex(random_bytes(16));')
t "App-Login: wartet" '[[ "$(curl -s -X POST -H "Content-Type: application/json" -d "{\"nonce\":\"$nonce\"}" $B/api/login-poll)" == *"waiting"* ]]'
t "App-Login: im Browser angemeldet" '[[ "$(curl -s $B/app-login/$nonce)" == *"zur Mom-Watch-App zurückgehen"* ]]'
t "App-Login: App bekommt Token" '[[ "$(curl -s -X POST -H "Content-Type: application/json" -d "{\"nonce\":\"$nonce\",\"device\":\"Pixel\"}" $B/api/login-poll)" == *"\"token\""* ]]'
head -c 300000 /dev/urandom > public/mom-watch.apk
full=$(curl -s $B/mom-watch.apk | wc -c)
part=$(curl -s -H "Range: bytes=100000-" -D "$TMP/apk.h" $B/mom-watch.apk | wc -c)
t "APK-Download vollständig und fortsetzbar (Range)" '[[ $full -eq 300000 && $part -eq 200000 ]] && grep -qi "^HTTP/1.1 206" "$TMP/apk.h" && grep -qi "content-range: bytes 100000-299999/300000" "$TMP/apk.h"'
rm -f public/mom-watch.apk
t "App: Mama darf nicht verwalten" '[[ $(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $tok" $B/api/networks) == 404 ]]'
# Täglicher Check-in über die API
r=$(curl "${A[@]}" $B/api/daily/plans)
mid=$(echo "$r" | php -r '$j=json_decode(stream_get_contents(STDIN),true); foreach($j["people"]??[] as $p) if($p["kind"]==="mama") {echo $p["id"]; break;}')
t "App: Check-in einrichtbar für Mama" '[[ -n "$mid" ]]' || echo "$r"
r=$(curl "${A[@]}" -X POST -d '{"times":["09:00","20:00"],"days":"1234567"}' $B/api/daily/plans/$mid)
t "App: Check-in für Mama speichern" '[[ "$r" == *"\"ok\":true"* && "$r" == *"\"09:00\",\"20:00\""* ]]' || echo "$r"
r=$(curl -s -H "Authorization: Bearer $tok" -H "Content-Type: application/json" $B/api/state)
t "Mama-App: Zustand mit täglichem Check-in" '[[ "$r" == *"\"daily\":{\"plan\""* ]]' || echo "$r"
r=$(curl -s -H "Authorization: Bearer $tok" -H "Content-Type: application/json" -X POST -d '{"code":"problem","note":"Bitte ruft mich an"}' $B/api/daily/answer)
t "Mama-App: Gelb melden" '[[ "$r" == *"\"status\":\"problem\""* ]]' || echo "$r"
r=$(curl "${A[@]}" $B/api/state)
t "App: Übersicht zeigt Mamas Gelb" '[[ "$r" == *"\"daily_board\":[{"*"Bitte ruft mich an"* ]]' || echo "$r"
t "Mama-App: darf nichts einrichten" '[[ $(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $tok" $B/api/daily/plans) == 404 ]]'
t "App: falscher Code → 400" '[[ $(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $ktok" -H "Content-Type: application/json" -X POST -d "{\"code\":\"blau\"}" $B/api/daily/answer) == 400 ]]'
t "Web: Hilfe mit Check-in-Fragen" '[[ "$(curl -s $B/hilfe)" == *"Was ist der tägliche Check-in?"* && "$(curl -s $B/)" == *"/hilfe"* && "$(curl -s $B/)" == *"/taeglich"* ]]'
t "Web: Hilfe mit Suche (Skript, Synonyme, Frage als Ausweg)" 'h=$(curl -s $B/hilfe); [[ "$h" == *"id=\"faq-search\""* && "$h" == *"faq-search.js"* && "$h" == *"\"stumm\""* && "$h" == *"Frage senden"* && $(curl -s -o /dev/null -w "%{http_code}" $B/assets/faq-search.js) == 200 ]]'
t "Web: Seite täglicher Check-in" '[[ "$(curl -s $B/taeglich)" == *"Bitte ruft mich an"* ]]'
# App: Verwaltung (Admin) und eigenes Profil
r=$(curl "${A[@]}" $B/api/admin)
t "App-Admin: Status" '[[ "$r" == *"\"status\""* && "$r" == *"Firebase-Werte für die App"* ]]'
t "App-Admin: GitHub-Status ohne Token" '[[ "$r" == *"\"github\":{"*"mom_watch"*"\"token\":false"* ]]'
t "App-Admin: falscher GitHub-Token abgelehnt" '[[ "$(curl "${A[@]}" -X POST -H "Content-Type: application/json" -d "{\"token\":\"abc\"}" $B/api/admin/github)" == *"nicht wie ein GitHub-Token"* ]]'
t "App-Admin: Mama hat keinen Zugriff" '[[ $(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $tok" $B/api/admin) == 403 ]]'
gs='{"project_info":{"project_id":"mw-test","project_number":"123456"},"client":[{"client_info":{"mobilesdk_app_id":"1:123456:android:abc","android_client_info":{"package_name":"at.momwatch.mom_watch"}},"api_key":[{"current_key":"AIzaTest"}]}]}'
r=$(curl "${A[@]}" -X POST --data-binary "$(php -r 'echo json_encode(["json" => $argv[1]]);' "$gs")" $B/api/admin/fcm-client)
t "App-Admin: google-services.json einfügen" '[[ "$r" == *"App-Werte gespeichert"* ]]'
t "App bekommt Firebase-Werte" '[[ "$(curl "${A[@]}" $B/api/state)" == *"\"apiKey\":\"AIzaTest\""* ]]'
r=$(curl "${A[@]}" -X POST -d '{"json":"kaputt"}' $B/api/admin/fcm)
t "App-Admin: falscher Schlüssel wird abgelehnt" '[[ "$r" == *"keine Dienstkonto"* ]]'

r=$(curl "${A[@]}" -X POST -d '{"badge":"Test-Hinweis","impressum":"Muster, Wien"}' $B/api/admin/site)
t "App-Admin: Webseite speichern" '[[ "$r" == *"Webseite gespeichert"* && "$r" == *"site_fields"* ]]'
t "Webseite holt Texte öffentlich (/api/site)" '[[ "$(curl -s $B/api/site)" == *"Test-Hinweis"* && "$(curl -s $B/api/site)" == *"Muster, Wien"* ]]'
r=$(curl "${A[@]}" -X POST -d '{"name":"Christoph","phone":"+43 650 1"}' $B/api/me)
t "App: eigenes Profil speichern" '[[ "$r" == *"+43 650 1"* ]]'
t "App: Test-Meldung" '[[ "$(curl "${A[@]}" -X POST -d "{}" $B/api/me/test)" == *"\"msg\""* ]]'
t "Cron ohne Schlüssel verboten" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/cron) == 403 ]]'
t "Cron mit Schlüssel" '[[ "$(curl -s "$B/cron?key=geheim")" == *"\"ok\":true"* ]]'
t "Health antwortet" '[[ "$(curl -s $B/health)" == *"\"version\""* ]]'
# SSO-Kopplung: nach „Mit SSO verbinden“ muss der Prüfcode erscheinen (nicht wieder dieselbe Seite)
loc=$(curl -s -o /dev/null -w '%{redirect_url}' "$B/sso.php?sso=pair")
t "SSO koppeln: Weiterleitung zur Kopplungsseite" '[[ "$loc" == "$B/sso.php" ]]'
t "SSO koppeln: Prüfcode wird angezeigt" '[[ "$(curl -s $B/sso.php)" == *"Prüfcode"* ]]'
for pg in / /einrichtung /handy /netzwerke /unterwegs /admin; do
  t "Seite $pg" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B$pg) == 200 ]]'
done
t "Alte Seiten leiten weiter" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/settings) == 303 && $(curl -s -o /dev/null -w "%{http_code}" $B/familie) == 303 ]]'
t "Einrichtung: Mama-Handy erledigt" '[[ "$(curl -s $B/einrichtung)" == *"done"* ]]'
r=$(curl -s -o /dev/null -w '%{redirect_url}' -X POST -d "csrf=$csrf&do=notify_ok" $B/handy)
t "Test bestätigt" '[[ "$(curl -s $B/handy)" == *"Du bekommst die Alarme"* ]]'
# Fokus Mode im Browser (/einfach): Code eingeben, dann große Knöpfe ohne SSO
J="$TMP/simple.jar"
t "Einfach: ohne Kopplung Code-Eingabe" '[[ "$(curl -s $B/einfach)" == *"Code eingeben"* ]]'
t "Einfach: falscher Code abgelehnt" '[[ "$(curl -s -X POST -d "code=ZZZZZZ" $B/einfach/koppeln)" == *"passt nicht"* ]]'
mama=$(curl -s $B/netzwerke/$net | grep -B3 'Code fürs Handy\|Weiteres Handy' | grep -o 'name="id" value="[a-f0-9]\{16\}"' | head -1 | sed 's/.*value="//;s/"//' || true)
loc=$(curl -s -o /dev/null -w '%{redirect_url}' -X POST -d "csrf=$csrf&do=pair&id=$mama" $B/netzwerke/$net)
scode=$(echo "$loc" | sed 's/.*pair=//;s/&.*//')
t "Einfach: Code für Mama" '[[ ${#scode} -eq 6 ]]'
t "Einfach: koppeln setzt Cookie nur für /einfach" '[[ "$(curl -s -i -c $J -X POST -d "code=${scode,,}" $B/einfach/koppeln)" == *"mw_simple="*"path=/einfach"*"HttpOnly"* ]]'
sp=$(curl -s -b $J $B/einfach)
t "Einfach: große Startseite für Mama" '[[ "$sp" == *"Mama!"* && "$sp" == *"Ich gehe weg"* && "$sp" == *"Notruf"* ]]'
scsrf=$(echo "$sp" | grep -o 'name="csrf" value="[^"]*"' | head -1 | sed 's/.*value="//;s/"//')
t "Einfach: Aktivitäten ohne Sport" '[[ "$(curl -s -b $J "$B/einfach?s=weg")" == *"Friseur"* && "$(curl -s -b $J "$B/einfach?s=weg")" != *"Skifahren"* ]]'
t "Einfach: Aktion ohne CSRF wirkt nicht" '[[ "$(curl -s -b $J -o /dev/null -w "%{redirect_url}" -X POST -d "do=weg&activity=garten&minutes=60" $B/einfach/tun)" != *"ok=weg"* ]]'
t "Einfach: weggehen" '[[ "$(curl -s -b $J -o /dev/null -w "%{redirect_url}" -X POST -d "csrf=$scsrf&do=weg&activity=garten&minutes=60" $B/einfach/tun)" == *"ok=weg"* ]]'
sp=$(curl -s -b $J "$B/einfach?ok=weg")
t "Einfach: unterwegs mit „Bin zurück“" '[[ "$sp" == *"Garten"* && "$sp" == *"Bin zurück"* && "$sp" == *"Gute Zeit"* ]]'
t "Einfach: Familie sieht Mama im Garten" '[[ "$(curl -s $B/)" == *"Garten"* ]]'
curl -s -b $J -o /dev/null -X POST -d "csrf=$scsrf&do=laenger" $B/einfach/tun
curl -s -b $J -o /dev/null -X POST -d "csrf=$scsrf&do=zurueck" $B/einfach/tun
t "Einfach: zurück" '[[ "$(curl -s -b $J $B/einfach)" == *"Ich gehe weg"* ]]'
t "Einfach: Notruf fragt nach" '[[ "$(curl -s -b $J "$B/einfach?s=sos")" == *"Ja, Notruf senden"* ]]'
curl -s -b $J -o /dev/null -X POST -d "csrf=$scsrf&do=sos" $B/einfach/tun
t "Einfach: Notruf gesendet" '[[ "$(curl -s -b $J $B/einfach)" == *"Notruf ist gesendet"* ]]'
curl -s -b $J -o /dev/null -X POST -d "csrf=$scsrf&do=zurueck" $B/einfach/tun
curl -s -b $J -c $J -o /dev/null -X POST -d "csrf=$scsrf&do=abmelden" $B/einfach/tun
t "Einfach: abmelden entfernt das Gerät" '[[ "$(curl -s -b $J $B/einfach)" == *"Code eingeben"* ]]'
t "Einfach: mit eigenem Konto" '[[ "$(curl -s -i $B/einfach/konto)" == *"mw_simple="* ]]'
# Web-App (PWA): Service Worker, Manifest, Push-Abo
t "Web-App: Service Worker" '[[ "$(curl -s -i $B/sw.js)" == *"application/javascript"*"showNotification"* ]]'
t "Web-App: Manifest startet mit Anmeldung" '[[ "$(curl -s $B/manifest.webmanifest)" == *"\"start_url\": \"./anmelden\""* ]]'
h=$(curl -s $B/handy)
t "Web-App: Push-Karte und VAPID-Schlüssel" '[[ "$h" == *"data-pwa"* && "$h" == *"mw-push"* && "$h" == *"pwa.js"* ]]'
t "Web-App: fremde Push-Adresse abgelehnt" '[[ $(curl -s -o /dev/null -w "%{http_code}" -X POST -d "csrf=$csrf&endpoint=https://evil.example/x&p256dh=a&auth=b" $B/push/abo) == 400 ]]'
t "Web-App: ohne CSRF abgelehnt" '[[ $(curl -s -o /dev/null -w "%{http_code}" -X POST -d "endpoint=x" $B/push/abo) == 400 ]]'
# System-Bereich nur für Verwalter: Christoph vorübergehend ohne Rechte
setadm() { MW_DATA_DIR=$TMP MW_ENV_FILE=$TMP/.env php -r 'require "src/bootstrap.php"; MomWatch\Db::run("UPDATE {members} SET is_admin = ? WHERE sub = ?", [(int) $argv[1], "sub-chris"]);' "$1"; }
setadm 0
t "Kein Admin: kein Reiter „Admin“" '[[ "$(curl -s $B/handy)" != *"/admin\""* ]]'
t "Kein Admin: /admin und /system gibt es nicht (404)" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/admin) == 404 && $(curl -s -o /dev/null -w "%{http_code}" $B/system) == 404 ]]'
t "Kein Verwalter: POST auf /system wirkt nicht" '[[ $(curl -s -o /dev/null -w "%{http_code}" -X POST -d "csrf=$csrf&do=site&badge=Hack" $B/system) == 404 && "$(curl -s $B/api/site)" != *"Hack"* ]]'
t "Kein Verwalter: App-API /admin gesperrt (403)" '[[ $(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $ktok" $B/api/admin) == 403 && $(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $ktok" -H "Content-Type: application/json" -X POST -d "{\"id\":\"x\",\"on\":true}" $B/api/admin/admins) == 403 ]]'
t "Kein Verwalter: App zeigt System nicht" '[[ "$(curl "${A[@]}" $B/api/state)" == *"\"is_admin\":false"* ]]'
setadm 1
t "Verwalter: Liste in System (Web und App)" '[[ "$(curl -s $B/admin)" == *">Admins</h3>"* && "$(curl "${A[@]}" $B/api/admin)" == *"\"admins\":[{"* ]]'
t "Admin: /system leitet auf /admin weiter" '[[ "$(curl -s -o /dev/null -w "%{redirect_url}" $B/system)" == *"/admin" ]]'
t "Admin: Betrieb und offene Fragen (Web und App)" '[[ "$(curl -s $B/admin)" == *"Betrieb"* && "$(curl -s $B/admin)" == *"Fragen von Nutzern"* && "$(curl "${A[@]}" $B/api/admin)" == *"\"ops\":{"* && "$(curl "${A[@]}" $B/api/admin)" == *"\"questions_open\":"* ]]'
t "Statistik zeigt Betrieb nicht mehr" '[[ "$(curl -s $B/statistik)" != *"nur Verwaltung"* ]]'
t "Verwalter: letzter bleibt" '[[ "$(curl "${A[@]}" -X POST -d "{\"id\":\"$(curl "${A[@]}" $B/api/admin | php -r "echo json_decode(stream_get_contents(STDIN),true)[\"me\"];")\",\"on\":false}" $B/api/admin/admins)" == *"mindestens ein Admin"* ]]'
# Akku und Schritte (0.36.0): App meldet, Tour zeigt es, Statistik in App und Web
TODAY=$(TZ=Europe/Vienna date +%F)
st=$(curl "${A[@]}" -X POST -d '{"activity":"wandern","minutes":120,"meter":{"battery":88,"charging":false,"steps":5000}}' $B/api/checkins)
t "Tour mit Akku und Schritten gestartet" '[[ "$st" == *"\"battery_start\":88"* && "$st" == *"\"steps\":0"* ]]'
t "App meldet Akku und Schritte" '[[ "$(curl "${A[@]}" -X POST -d "{\"level\":80,\"charging\":false,\"steps_life\":7300,\"steps_days\":{\"$TODAY\":7300}}" $B/api/battery)" == *"\"ok\":true"* ]]'
st=$(curl "${A[@]}" $B/api/state)
t "Laufende Tour zeigt Akku und Schritte" '[[ "$st" == *"\"battery_end\":80"* && "$st" == *"\"steps\":2300"* ]]'
t "Schritte-Statistik (App): nur Tour-Schritte, kein Ganztag" '[[ "$(curl "${A[@]}" "$B/api/steps?period=week")" == *"\"total\":2300"* && "$(curl "${A[@]}" "$B/api/steps?period=year")" == *"\"buckets\":["* ]]'
for z in day week month year; do t "Schritte-Seite im Web ($z)" '[[ "$(curl -s "$B/schritte?zeit='$z'")" == *"<h1>Schritte"* ]]'; done
t "Schritte-Seite: zurückblättern" '[[ "$(curl -s "$B/schritte?zeit=week&zurueck=1")" == *"Letzte Woche"* ]]'
t "Assets" '[[ $(curl -s -o /dev/null -w "%{http_code}" $B/assets/app.css) == 200 ]]'
if grep -qiE "fatal|warning|deprecated" "$TMP/server.log"; then echo "  ✗ PHP-Fehler im Log:"; grep -iE "fatal|warning|deprecated" "$TMP/server.log" | head; fail=1; else echo "  ✓ keine PHP-Fehler im Log"; fi
exit $fail
