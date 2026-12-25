# Weiche 1.7.2 – Versionsverwaltung für blastified, snaff, das SSO und Mom Watch

## Neu in 1.7.2 – Zugangs-Link mit zwei Bereichen

- Der Zugangs-Link des Hauptbereichs (`/t/?zugang=…`, `/q/?zugang=…`) funktioniert auch, wenn die Startseite an der
  Wurzel einem anderen Bereich gehört (`root_paths`, z. B. Webseite). Vorher kam 403, und der Live-Test war auf
  geschütztem T und Q immer rot.

## Neu in 1.7.1 – SSO-Client 1.3.1

- `weiche/sso-client.php` auf SSO-Client 1.3.1: Anfragen ans SSO gehen zuerst über IPv4, bei Verbindungsfehler noch einmal automatisch (auch IPv6). Hilft bei Hostern, auf denen ein Server die eigene IPv6-Adresse nicht erreicht (SSO und App auf demselben Server). Fehlermeldungen im Log nennen jetzt den cURL-Grund.
- Eigene Anpassungen bleiben: eingetragener `SSO_ISSUER`/`SSO_NAME` und `kit_cookie` (`Sso::$cookieBase`, seit 1.4.2).

## Neu in 1.7.0 – Versionen von GitHub holen

- App-Profil kennt `github`: `['repo' => 'besitzer/repo', 'asset' => 'momwatch-server.zip', 'weiche_asset' => 'momwatch-weiche.zip', 'token_files' => [...]]`.
  Bereiche geben nur `asset` an; Repo, Token-Dateien und Weiche-Datei kommen vom Hauptbereich. Ohne `github` kein Knopf (wie 1.6.x).
- `/control` › **Von GitHub holen**: listet die letzten 8 Releases (Tag `build-N`, Titel mit Versionsnummer), markiert vorhandene. Aktion `gh-fetch`
  lädt die Datei des Releases, prüft die SHA-256 von GitHub und die Größe, prüft dass die ZIP wirklich `vN` enthält, und übernimmt sie über denselben Weg wie ein Upload (Abnahme, wahlweise auf T).
- `/control` › Weiche › **Weiche von GitHub aktualisieren** (`gh-weiche`): Version aus den Release-Notizen (`` `momwatch-weiche.zip`: Weiche X.Y.Z ``), dann derselbe Weg wie `weiche-update` (Sicherung, Selbsttest, Rücknahme). Kein Downgrade, keine gleiche Version.
- Token: `data/github-token.txt` der Weiche (`gh-token`, wird geprüft, nie ausgegeben) oder die erste vorhandene Datei aus `token_files` (z. B. das Token der App). Fine-grained, Contents: Read-only.
  `gh-fetch`, `gh-weiche` und `gh-token` verlangen bei „nur mit zweitem Faktor“ MFA. Tests: `WEICHE_GITHUB_API=http://127.0.0.1:<port>`.
- Neu: `Weiche::appFor($bereich)` liest das Profil eines anderen Bereichs.

## Neu in 1.6.1

- `/start` zeigt die Webseite (Bereich mit der Startseite an der Wurzel) auch dann, wenn das Profil noch aus einer älteren Weiche stammt. So kommen Angemeldete immer zur Webseite.

## Neu in 1.6.0 – Weiche per ZIP aktualisieren

- `/control` zeigt die installierte Weiche-Version oben neben dem Namen (auch auf der Anmeldeseite).
- `/control` › **Weiche**: neues Weiche-Paket (ZIP) hochladen. Aktion `weiche-update` (verlangt bei „nur mit zweitem Faktor“ MFA).
  - Prüft: sichere Pfade, `weiche/Weiche.php` mit `VERSION`, `weiche/Control.php`, `index.php`, PHP-Syntax aller Dateien. Ältere Version nur mit Bestätigung (`force`).
  - Übernimmt nur `weiche/`, `index.php`, `cron.php`, `.htaccess`, `.user.ini`, `README*.md`, `.htaccess` in `data/ env/ shared/ versions/`, `env/*.example` und (Häkchen „App-Profile“) `data/app.php` und `areas/<name>/data/app.php`. Nie: `channels.json`, `control.json`, `secret.key`, `env/*.env`, `shared/`, Versionen.
  - Sichert vorher nach `data/weiche-backup/<alte Version>-<Zeit>/` (die letzten 3 bleiben), tauscht `weiche/` per Umbenennen in einem Schritt, danach Selbsttest per HTTP (`/control/app.css` und Startseite). Selbsttest rot → alte Weiche sofort zurück. Server erreicht sich selbst nicht → Hinweis, Update bleibt.
  - Notfall von Hand: `weiche/` löschen und `data/weiche-backup/<…>/weiche/` zurückschieben.

## Neu in 1.5.0 – Bereiche (eine Weiche, mehrere Uploads)

- Eine Weiche kann mehrere **Bereiche** führen, z. B. Server und Webseite. Jeder Bereich hat eigene Versionen,
  eigenes T/Q/Prod, eigene Domains, eigene SSO-Kopplung und eigenen Verlauf. Die Anmeldung an `/control` gilt für alle.
- Hauptbereich wie bisher im Wurzelordner. Jeder weitere Bereich liegt in `areas/<name>/` mit derselben Struktur
  (`data/app.php`, `versions/`, `env/`, `shared/`). Ohne `areas/` verhält sich die Weiche genau wie 1.4.2.
- Erreichbar über eine eigene Domain (unter `/control/@<name>` › Domains eintragen) oder auf jeder Domain unter
  dem Pfad aus dem Profil (`'mount' => '/web'`, Standard `/<name>`), z. B. `/web/`, `/web/q/`.
- Einzelne Seiten an der Wurzel der Hauptdomain können einem Bereich gehören (`'root_paths' => ['/', '/impressum']`),
  mit `'root_visitors_only' => true` die Startseite nur für Besucher, die beim SSO des Hauptbereichs nicht angemeldet sind.
  Dateien kommen dann über `/<mount>/assets/` (Konstante `<P>_ASSET_BASE`).
- Verwaltung: oben Umschalter zwischen den Bereichen; `/control/@main` ist der Hauptbereich.
- Cron eines Bereichs: `php cron.php prod <name>` (nur nötig, wenn die Version eine `cron.php` hat).
- Neue Konstante `<P>_AREA` (leer im Hauptbereich).


## Neu in 1.4.2 – Weiche vor dem SSO selbst

- App-Profil kennt `kit_cookie`: eigener Cookie-Name für die Anmeldung an `/control`. Nötig, wenn die Weiche vor dem SSO
  steht (sso.2442.io) – sonst würden sich Kit und SSO auf derselben Domain das Cookie `__Host-sso` teilen.
  Ohne `kit_cookie` (blastified, snaff, Junels) ändert sich nichts.
- App-Profil kennt `live_home`: welche Seite der Live-Test als Startseite prüft (Standard `/`). Das SSO leitet `/` zur
  Anmeldung weiter, ohne `live_home` wäre der Live-Test rot und das Befördern nach Prod gesperrt.
- Profil fürs SSO: `data/app.php` im Paket `sso-weiche`.


**Ein Paket für beide Apps.** Der Code ist identisch; worin sich die Apps unterscheiden (Name, Präfix
der Konstanten und Cookies, Health-Pfad, Asset-Ordner, Kanal-Pfade, Versionserkennung), steht im
App-Profil `weiche/app.php`:

| App | `weiche/app.php` | Konfiguration je Kanal |
|---|---|---|
| **blastified** | **keine** anlegen (Standardwerte = blastified) | `env/beispiel-blastified/*.env.example` |
| **snaff** | `weiche/app.snaff.php` → als `weiche/app.php` speichern | `env/beispiel-snaff/*.env.example` |

Die Vorlagen nach `env/prod.env`, `env/q.env`, `env/t.env` kopieren und ausfüllen
(Kommentare immer in eigene Zeilen, nie hinter einen Wert).

```
<app>/                     ← alle Domains der App zeigen hierher
├─ index.php  cron.php     Einstieg (bindet die Version global ein)
├─ .htaccess  .user.ini    alles an die Weiche, interne Ordner gesperrt
├─ weiche/                 Weiche, Versionsverwaltung (/control), SSO-Client, app.php (nur snaff)
├─ data/                   channels.json, Verlauf, Zugang (legt die Weiche selbst an)
├─ env/                    prod.env, q.env, t.env
├─ shared/<kanal>/         storage/ und sso/ je Kanal
└─ versions/vNN/           reiner Code – nach dem Hochladen unverändert
```

| | blastified | snaff |
|---|---|---|
| Kanal-Pfade | `/_q/`, `/_t/` | `/q/`, `/t/` (und `/_q/`, `/_t/`) |
| Health der App | `/_b2s/health` | `/_snaff/health` |
| Versions-ZIP | `brand2social-vNN.zip` (Nummer aus `B2S_VERSION`) | `snaff_vNNN.zip` (Nummer aus `SNAFF_CODE_VERSION`) |
| Datenbank je Kanal | eigene Datenbank | eine Datenbank, `DB_PREFIX` geo_ / q_geo_ / t_geo_ |
| Notzugang im Passwort-Manager | `notzugang@blastified.ai` | `notzugang@snaff.ai` |

## Neu in 1.4.1 – App-Profil geht beim Update nicht mehr verloren

Bis 1.4.0 lag das App-Profil nur in `weiche/app.php`. Wurde beim Update der ganze Ordner `weiche/` ersetzt,
fehlte es – die Weiche fiel still auf blastified zurück (Titel „blastified“, CSS aus `assets/` statt `app/assets/`
→ Seiten ohne Layout, falscher Health-Pfad, andere Cookies).

- Die Weiche sucht das Profil jetzt zuerst in **`data/app.php`** (bleibt beim Ersetzen von `weiche/` erhalten), dann in `weiche/app.php`.
- Fehlt beides, aber die Versionen sind snaff-Versionen, nimmt sie automatisch `weiche/app.snaff.php` und zeigt in /control einen Hinweis.
- **snaff:** `weiche/app.snaff.php` einmal nach `data/app.php` kopieren. blastified: weiterhin keine Profil-Datei.

## Neu in 1.4.0 – Abnahme-Tests

Jede Version bekommt eine **Abnahme-Ampel** (grün ✓ · gelb ! · rot ✕), sichtbar unter „Versionen“ und in den Kanal-Karten.

**Code-Prüfung (statisch)** – automatisch nach dem Hochladen, erneut mit „Prüfen“. Die Version wird dabei nicht ausgeführt.
- Syntax aller PHP-Dateien (rot bei Fehlern)
- verbotene Dateien in der Version: `.env`, `.git/`, `*.sql`, Backups, Schlüsseldateien (rot)
- Zugangsdaten im Code: Anthropic/OpenAI/AWS/Google/GitHub/Slack/Stripe-Schlüssel, private Keys (rot)
- gefährliche Aufrufe **neu gegenüber der Vorversion**: `eval`, `exec`, `shell_exec`, `system`, `unserialize`, `$_GET` in SQL/echo … (gelb – ansehen)
- app-eigene Muster aus `weiche/app.php` → `audit_patterns` (snaff: `onclick` mit `esc()` statt `jsAttr()`)
- Versionsnummer im Code = Ordnername; Hinweis, ob ein `SECURITY-REVIEW.md` beiliegt

**Live-Test** – automatisch nach jedem Umschalten, erneut mit „Live-Test“ in der Kanal-Karte. Prüft den Kanal über HTTP wie ein Besucher (T/Q über den Zugangs-Link):
- Startseite: HTTP 200, Antwortzeit (Server-Timing), keine PHP-Meldungen in der Ausgabe
- Sicherheits-Header: nosniff, Clickjacking-Schutz, Referrer-Policy, COOP, HSTS (unter HTTPS); kein `X-Powered-By`
- 15 interne Pfade gesperrt (`.env`, `env/`, `data/`, `versions/`, `weiche/`, `shared/`, `.git` …)
- Health der App
- app-eigene Proben aus `weiche/app.php` → `live_probes` (snaff: JSON-Endpunkte gültig, Sandbox und Moderation lehnen fremde Anfragen ab …)

**Sperren:** Rot bei der Code-Prüfung sperrt das Umschalten auf Q und Prod. Für Prod braucht die Version
außerdem einen Live-Test auf Q, der nicht rot ist. Beides lässt sich bewusst mit „trotzdem“ übergehen –
das steht dann im Verlauf. Zurückschalten (Rollback) ist nie gesperrt. Ergebnisse: `data/abnahme/vNN.json`.

Außerdem entfernt die Weiche ab 1.4.0 den Header `X-Powered-By`.

**Update auf 1.4.0:** `weiche/` ersetzen (neu: `Abnahme.php`). Bei snaff `weiche/app.php` durch die neue
`app.snaff.php` ersetzen (enthält `audit_patterns` und `live_probes`), bei blastified weiterhin keine `app.php`.

## Update einer bestehenden Installation (1.2.4 / 1.3.x / 1.4.0 → 1.4.1)

`index.php`, `cron.php` und `weiche/` (Weiche.php, Control.php, control.js, control.css,
sso-client.php) ersetzen. `data/`, `env/`, `shared/`, `versions/` nicht anfassen. Bei snaff
`weiche/app.php` behalten bzw. aus `app.snaff.php` anlegen; bei blastified **keine** `app.php`.

## Ersteinrichtung

1. Datenbank sichern. Paket in einen neuen Ordner hochladen.
2. `weiche/app.php` (nur snaff) und `env/<kanal>.env` anlegen (siehe oben).
3. Domains (Prod, www., q., t.) mit SSL auf den Ordner zeigen lassen.
4. `/control` öffnen → Ersteinrichtung mit dem Schlüssel aus `data/install-key.txt`.
5. /control → Domains zuordnen; erste Version als ZIP hochladen und zuweisen.
6. SSO einmal je Domain koppeln: `https://<domain>/sso.php` (Rücksprung fest `…/sso.php?sso=callback`).
7. Cron: `php /pfad/zu/<app>/cron.php prod` (alle 5 Min.; q/t nur bei Bedarf).
8. Prüfen: `/_weiche/health` und der Health-Pfad der App.

**snaff zusätzlich:** Google-OAuth-Rücksprünge `https://q.snaff.ai/oauth/gsc/callback` und
`https://t.snaff.ai/oauth/gsc/callback` ergänzen. Beim Umzug werden angemeldete Nutzer einmal
abgemeldet (Sitzungen liegen jetzt in `shared/prod/storage`).
**blastified zusätzlich:** Inhalt von `storage/` der bisherigen Version nach `shared/prod/storage/`.

## Neue Version ausrollen

1. /control → **Neue Version hochladen** → `<app>-vNN.zip` wählen (so wie geliefert, Ordner `vNNN/`).
   Die Weiche prüft Pfade und Inhalt, liest die Versionsnummer aus `app/index.php`
   (`SNAFF_CODE_VERSION`) und entpackt nach `versions/vNNN`. `.env`, `.sso`, `storage/`,
   `app/lang/cache/` und Datenbank-Dateien werden ausgelassen.
   Mit „danach direkt auf T aktivieren“ läuft sie sofort auf T.
2. Auf `t.<domain>` testen. Passt alles: **T → Q**, abnehmen, dann **Q → Prod**.
3. Probleme? **„Zurück auf vNNN“** – sofort, ohne Datenverlust.

Jedes Aktivieren prüft vorher die Version mit Konfiguration und Datenbank des Ziel-Kanals
(`app/health.php`): Syntax aller PHP-Dateien, PHP-Version und Erweiterungen, Speicher beschreibbar,
Datenbank erreichbar – und führt offene Migrationen aus. Schlägt etwas fehl, wird **nicht** umgeschaltet.
Auf Prod geht nur, was vorher auf Q war (bewusst übergehbar mit Rückfrage).

**Vorschau:** In der Versionsliste „Vorschau“ wählen → nur du siehst 2 Stunden lang auf der echten
Domain eine andere Version; unten links steht „Vorschau vNNN · beenden“.

**Löschen:** Aktive Versionen und die letzten zwei Rückfall-Ziele je Kanal sind gesperrt.
## T und Q vor Suchmaschinen verstecken

- **Zugangsschutz (Standard):** T und Q sehen nur Admins (nach dem Öffnen von /control, 12 Std.) und wer
  den **Zugangs-Link** der Kanal-Karte öffnet (`…/?zugang=…`). Alle anderen – auch Bots – bekommen 403.
- **Immer, auch wenn öffentlich:** `X-Robots-Tag: noindex`, `<meta name="robots" content="noindex">`,
  eigene `robots.txt` mit `Disallow: /`. snaff liefert auf T/Q kein `sitemap.xml`, `llms.txt`, `ai.txt`
  und keinen IndexNow-Schlüssel aus.
- **Prod:** `robots.txt` (von snaff) sperrt zusätzlich `/q/`, `/t/`, `/_q/`, `/_t/` und `/control`.
- Erreichbar bleiben `/_snaff/health` (Monitoring), Favicons und `/assets/…`.
## Wartungsmodus

Pro Kanal in /control (Kanal-Karte → „Wartungsmodus“): Wartungsseite (HTTP 503, DE/EN), Hinweis und
voraussichtliches Ende frei wählbar, Admins und Tester-Link (`…/?wartung=…`) kommen durch, Cron pausiert
(Standard). Notfall per FTP: in `data/channels.json` beim Kanal `"maintenance": {"on": false}` setzen.
snaffs eigener Wartungsschalter im Admin (Datenbank) funktioniert weiterhin – je Kanal getrennt.
## Zugang

- Anmeldung mit dem SSO der Domain. Zugriff haben Konten mit der SSO-Rolle `admin` und die E-Mails unter
  „Zugang“. Im snaff-Admin führt der Reiter **Versions** direkt hierher.
- Optional: Umschalten/Hochladen/Löschen nur mit zweitem Faktor.
- **Notzugang**, falls das SSO nicht erreichbar ist: Passwort aus der Einrichtung, max. 5 Versuche je
  15 Minuten, gilt 30 Minuten. Zurücksetzen: `data/control.json` per FTP löschen.
## Für Notfälle per FTP

- Version eines Kanals hart umstellen: `data/channels.json` bearbeiten (`"prod": {"version": "v566"}`).
- Fehler der Weiche bzw. abgestürzter Versionen: `data/weiche.log`. Verlauf: `data/history.jsonl`.

## Für App-Entwicklung

- **Datenbank nur erweitern** (Migrationen `app/migrations/NNNN_name.php`), nie umbenennen/löschen in
  derselben Version – sonst funktioniert der Rollback nicht.
- **Dateien nur in den Kanal-Speicher** schreiben (`<PRÄFIX>_STORAGE`), nie in den Versionsordner.
- **Keine `.env`** im ZIP. Versionsnotizen als `## Neu in vNN` in `README.md` der Version.
- Die Weiche setzt `<PRÄFIX>_CHANNEL`, `_STORAGE`, `_ENV_FILE`, `_BASE`, `_SSO_FILE`, `_SSO_STATE`,
  `_SSO_URL`, `_CONTROL_URL`, `_CRON_CLI`, `_WEICHE`, `_ACTIVE_VERSION`, `_NOINDEX` (Präfix aus `app.php`).
- Neue App anbinden: eigenes `weiche/app.php` nach dem Muster von `app.snaff.php`.

## Änderungen

- **1.3.2:** Version wird im **globalen** Bereich eingebunden (`Weiche::route()`, `Weiche::cliFile()`)
  – nötig für Apps mit globalen Variablen (snaff zeigte vorher rohe Übersetzungsschlüssel).
  `Weiche::run()`/`cli()` bleiben für alte Einstiege. Ein Paket für blastified und snaff.
- **1.3.1:** Festes Benutzerfeld je App beim Notzugang (Passwort-Manager trennt die Einträge).
- **1.3.0:** App-Profil `weiche/app.php`, Kanal-Pfade `/q/`, `/t/`.
