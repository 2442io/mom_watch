# Mom Watch

Check-in- und Notfall-App für die Familie. Sie läuft auf dem **eigenen Server (PHP)** und meldet sich über das **eigene SSO** an.

**Jede Person kann „Ich bin unterwegs“ melden**, z. B. eine Wanderung mit **Link zur Tour** und **Zeitfenster** (Start, Rückkehr spätestens). Die Meldung geht an die gewählten **Netzwerke** (z. B. „Familie“, „Wanderfreunde“), man kann in mehreren sein. **Ein „Gesehen“ reicht**, die anderen erfahren, wer bestätigt hat. **15 Minuten vor Ende** bekommt nur, wer unterwegs ist, eine Erinnerung: **verlängern** oder **beenden/abbrechen**, jeweils **mit Grund**, das Netzwerk wird informiert. Ist die Zeit um, haben die anderen **5 Minuten mit Countdown**, dann bekommen alle einen Alarm mit Standort. Wer übernimmt, drückt **„Ich kümmere mich“**.

Mama (ohne eigenes Konto) bekommt die einfache App: **Garten / Einkaufen / Spazieren …**, ein lauter Vollbild-Wecker, wenn die Zeit um ist, und der rote **NOTRUF**-Knopf mit Kacheln für die Familie, Rettung (144), Polizei (133) und Euro-Notruf (112).

**Netzwerke:** Wer ein Netzwerk anlegt, ist **Gründer**. Gründer und **Moderatoren** laden per Link ein (7 Tage gültig) und nehmen Personen ohne Konto (Mama) mit Kopplungs-Code dazu. Nur der Gründer ernennt Moderatoren, benennt um oder löscht.

| Wer | Gerät | Wie |
|---|---|---|
| Mama | Samsung (Android) | Mom-Watch-App (APK) mit lautem Wecker, der auch ohne Netz klingelt |
| Kinder mit Android | Android | Mom-Watch-App: Push mit lautem Vollbild-Alarm |
| Kinder mit iPhone | iPhone | kostenlose App **ntfy** für die Meldungen, dazu die Webseite (SSO-Login) für Verlauf und Einstellungen |

## Aufbau

```
server/          PHP-App (läuft wie das SSO auf easyname, hinter der Weiche oder als Einzelordner)
  public/        Einstieg (index.php), sso.php (Rücksprung vom SSO), Assets, mom-watch.apk
  src/           Logik: Logic.php (Abläufe/Zeiten), Checkins.php, Api.php (für die App), Web.php (Webseite)
  migrations/    Datenbank (MySQL oder SQLite), Tabellen mit Präfix mw_
  health.php     Gesundheits-Check für die Weiche, prüft auch die Verbindung nach außen (ntfy)
  cron.php       Timer (Cron alle 5 Minuten)
website/         Öffentliche Webseite (eigenes Paket, ohne Datenbank, Texte kommen vom Server über /api/site)
deploy/weiche/   Weiche 1.7.1 mit zwei Bereichen: Server (data/app.php) und Webseite (areas/web/) → momwatch-weiche.zip
  lib/sso-client.php   SSO-Client 1.3.1 (unverändert aus dem SSO)
lib/             Android-App (Flutter)
.github/workflows/build.yml   Tests, APK und Server-ZIP – nichts lokal zu installieren
```

**Push:**
- **Android-App:** Push läuft über Firebase Cloud Messaging. Von Firebase wird nur der Zustelldienst genutzt (Gratis-Tarif). Der PHP-Server schickt die Meldungen selbst, Daten liegen bei Firebase keine.
- **iPhone:** Meldungen kommen über ntfy (ntfy.sh, gratis). Jedes Kind hat ein eigenes, zufälliges Thema. Die Knöpfe „Gesehen“ und „Ich kümmere mich“ funktionieren direkt aus der Meldung heraus.
- **Ersatzweg:** Wer keine gekoppelte Android-App hat oder dessen Push fehlschlägt, bekommt die Meldung automatisch über ntfy.

**Abläufe und Zeiten** (in `server/src/Logic.php`):

| Ereignis | Wer bekommt was |
|---|---|
| Check-in gestartet | Kinder: „Mama: Einkaufen, zurück bis ca. 11:30“ |
| 5 Min ohne „Gesehen“ | Kinder, die noch nicht bestätigt haben: Erinnerung |
| Zeit abgelaufen | Mama: lauter Wecker (lokal auf dem Handy, zusätzlich Push vom Server) |
| 5 Min ohne Reaktion | Alle Kinder: 🚨 Alarm mit Kartenlink |
| 10 Min danach kümmert sich niemand | Alle Kinder: zweiter Alarm |
| Hilfe / 144 / 133 / 112 | Alle Kinder: 🆘 Alarm mit Kartenlink |
| „Ich kümmere mich“ | Die anderen Kinder und Mama: „Christoph kümmert sich“ |
| „Bin zurück“ / „+15 Min“ | Kinder: Entwarnung |

**Timer:** Der easyname-Cron läuft alle 5 Minuten. Mamas Wecker klingelt trotzdem pünktlich, weil er lokal auf ihrem Handy läuft. Für einen genaueren Alarm an die Kinder kann [cron-job.org](https://cron-job.org) (gratis) jede Minute `https://…/cron?key=CRON_KEY` aufrufen. Zusätzlich läuft der Timer bei jedem Aufruf der App mit.

---

## Einrichtung

### Downloads (immer die neueste Version)

**Versionen:** Server und App kommen immer aus demselben Build und tragen dieselbe Nummer, z. B. **0.5.0 (v21)**. „v21“ ist auch der Name der Version in der Weiche (`/control`). Du siehst die Nummer im Dateinamen (`momwatch-server-0.5.0-v21.zip`, `mom-watch-0.5.0-v21.apk`), unten auf jeder Webseite und in der App unter Einstellungen › Version. Was sich geändert hat, steht in [CHANGELOG.md](CHANGELOG.md) und in den Release-Notizen.
- **Android-App:** https://github.com/2442io/mom_watch/releases/latest/download/mom-watch.apk
- **Server-Version (für /control):** https://github.com/2442io/mom_watch/releases/latest/download/momwatch-server.zip
- **Webseite (für /control › Webseite):** https://github.com/2442io/mom_watch/releases/latest/download/momwatch-website.zip
- **Weiche-Grundpaket (nur einmal):** https://github.com/2442io/mom_watch/releases/latest/download/momwatch-weiche.zip

Das Repo ist privat. Die Links funktionieren deshalb nur, wenn du bei GitHub angemeldet bist. Für Mamas Handy nimmst du den Link, den dir später deine eigene Seite anzeigt (`https://mom.2442.io/app`, ohne Anmeldung).

### App-Updates direkt von GitHub (ab 0.15.0)

Damit du für ein neues App-Build nicht jedes Mal den Server neu hochladen musst, holt sich der Server die App selbst:

1. github.com › Settings › Developer settings › **Fine-grained tokens** › „Generate new token“.
2. Repository access: **nur `2442io/mom_watch`**. Permissions › Repository › **Contents: Read-only**. Sonst nichts.
3. Token kopieren und in der App unter **System › App-Updates von GitHub › Token einfügen** speichern (oder im Web unter System). Er bleibt nur auf deinem Server (Datenordner, Datei nur für den Server lesbar) und wird nie wieder angezeigt.

Danach schaut der Timer höchstens einmal pro Stunde nach dem neuesten Release (`build-N`), lädt `mom-watch.apk`, prüft die SHA-256-Prüfsumme von GitHub und bietet die App den Handys an. „Jetzt prüfen“ macht das sofort. Ein Server-ZIP brauchst du nur noch für Änderungen am Server. Die APK im Server-ZIP bleibt als Rückfall; angeboten wird immer die mit der höheren Build-Nummer. Ein anderes Repo stellst du mit `GITHUB_REPO=besitzer/repo` in der env-Datei ein.

### Sicherung

Chat, Tour-Links und Standorte sind Ende-zu-Ende verschlüsselt (Schlüssel nur auf den Handys und in den Browsern, Tabelle `e2e_keys` enthält nur öffentliche Schlüssel). Ältere Chat-Nachrichten und -Dateien liegen zusätzlich verschlüsselt. Der Schlüssel ist `vault.key` im Datenordner des Kanals (hinter der Weiche `shared/<kanal>/storage/`). Sichere ihn zusammen mit der Datenbank, sonst sind die Nachrichten nach einer Wiederherstellung nicht mehr lesbar.

### 1. Server mit Weiche (easyname)

Wie beim SSO: Konfiguration, SSO-Kopplung, Firebase-Schlüssel und Datenbank gehören dem **Kanal** (T, Q, Prod), nicht der Version. Neue Versionen kommen nur noch als ZIP über `/control`.

**Einmalig: Weiche aufsetzen**
1. **Subdomain `mom.2442.io` mit SSL** und eine **MySQL-Datenbank** anlegen. Die des SSO geht auch, alle Tabellen beginnen mit `mw_` (T: `t_mw_`, Q: `q_mw_`).
2. **`momwatch-weiche.zip` entpacken** und den Inhalt (inkl. `.htaccess` und `.user.ini`) in einen neuen Ordner hochladen, z. B. `/app/app24_prod/momwatch/`. Das Mom-Watch-Profil liegt schon in `data/app.php`.
3. **Webspace-Pfad** von `mom.2442.io` auf genau diesen Ordner stellen (nicht auf einen Unterordner).
4. `https://mom.2442.io/control` öffnen → Ersteinrichtung mit dem Schlüssel aus `data/install-key.txt` (per FTP öffnen), deine E-Mail als Admin, Notzugang-Passwort in den Passwort-Manager.
5. Anmeldung an `/control` übers SSO: „Jetzt mit SSO koppeln“ → im SSO verbinden.

**T – erste Version testen**
1. `/control` → **Neue Version hochladen** → `momwatch-server.zip` (Ordner `vNN/` darin), Haken „danach direkt auf T aktivieren“. Abnahme-Ampel und Gesundheits-Check laufen; „noch nicht eingerichtet“ ist nur ein Hinweis.
2. In der Kanal-Karte von T den **Zugangs-Link** öffnen (oder direkt aus /control heraus) → `https://mom.2442.io/t/`.
3. Der **Einrichtungs-Assistent** erscheint: Datenbank eintragen, Rest passt. Er schreibt **`env/prod.env`** – diese eine Datei gilt für alle Kanäle, T und Q bekommen automatisch eigene Tabellen und eigenen Speicher.
4. `https://mom.2442.io/t/sso.php` öffnen → **Mit SSO verbinden** (Kopplung je Kanal, landet in `shared/t/sso/`).
5. Testen. Für Tests mit Handys (App-Serveradresse `https://mom.2442.io/t`) in /control bei T **„öffentlich“** einschalten – die App kann keinen Zugangs-Link öffnen. Push auf T braucht den Firebase-Schlüssel auch in T (Einstellungen › Push).
6. In /control **Abnahme → Live-Test** für T.

**Q – abnehmen**
1. /control → **T → Q**. Kein neuer Assistent (nutzt `env/prod.env`, Tabellen `q_mw_…`).
2. `https://mom.2442.io/q/sso.php` koppeln, kurz durchklicken, **Live-Test** für Q (muss grün/gelb sein, sonst sperrt die Weiche Prod).

**Prod – live**
1. /control → **Q → Prod**. Der Gesundheits-Check legt die Prod-Tabellen an.
2. `https://mom.2442.io/sso.php` → mit SSO verbinden. Danach unter `https://mom.2442.io/` anmelden – wer zuerst kommt, wird Verwalter.
3. **Cron alle 5 Minuten** (easyname): `php /app/app24_prod/momwatch/cron.php prod` (Pfad zeigt die Seite unter Einstellungen › Einrichtung). Optional cron-job.org jede Minute auf `https://mom.2442.io/cron/<CRON_KEY>` (steht in `env/prod.env` und unter Einstellungen › Technik).
4. Firebase-Schlüssel hochladen, Mama anlegen, Handys koppeln (Abschnitte 3 und 4).

**Updates:** ab Weiche 1.7.0 in `/control` unter **Von GitHub holen** die gewünschte Version wählen (z. B. „0.27.0 (v140)“) → **Holen** → landet auf T → Q → Prod. Oder wie bisher `momwatch-server.zip` hochladen. Zurück ist ein Klick („Zurück auf vNN“). Für GitHub nutzt die Weiche das Token aus System › App-Updates von GitHub (oder ein eigenes in `/control`).

**Ohne Weiche** (Einzelordner): ZIP entpacken, Ordner `vNN` hochladen, Webspace auf `…/vNN/public/` stellen, Adresse öffnen → Assistent schreibt `data/.env`. Cron: `php /pfad/zu/vNN/cron.php`.

### 1b. Webseite in derselben Weiche

Die Weiche hat ab 1.5.0 **zwei Bereiche**: **Server** und **Webseite**. Beide lädst du getrennt hoch, beide haben eigenes T, Q und Prod, eigene Domains und eigene SSO-Kopplung. Oben in `/control` schaltest du zwischen „Server“ und „Webseite“ um (`/control/@web`).

1. **Weiche aktualisieren:** ab Weiche 1.6.0 in `/control` ganz unten unter **Weiche** die `momwatch-weiche.zip` hochladen. Die Weiche prüft das Paket, sichert die bisherige nach `data/weiche-backup/`, tauscht sie aus und testet sich danach selbst; ist der Test rot, kommt die alte sofort zurück. Ersetzt werden nur `weiche/`, `index.php`, `cron.php`, `.htaccess`, `.user.ini` und (abwählbar) die Profile `data/app.php`, `areas/web/data/app.php`. Kanäle, Versionen, Domains, `env/` und `shared/` bleiben. Ältere Weichen (bis 1.5.0) einmalig per FTP: ZIP über den Weiche-Ordner entpacken. Die installierte Version steht in `/control` oben neben dem Namen.
2. `/control` → oben **Webseite** → `momwatch-website.zip` hochladen, auf T aktivieren. Besucher sehen sie dann direkt unter `https://mom.2442.io/` (Startseite, `/impressum`, `/datenschutz`); „Anmelden“ führt in den Server, Angemeldete sehen unter `/` ihre Übersicht und kommen über `/start` (Link „Webseite“ unten im Server) zur Webseite. Zusätzlich immer unter `/web/` (T: `/web/t/`, Q: `/web/q/`). Dann T → Q → Prod wie beim Server.
3. **Eigene Domain (optional):** Domain beim Hoster auf denselben Weiche-Ordner zeigen lassen und in `/control` › Webseite › Domains eintragen (z. B. `momwatch.at → Prod`, `q.momwatch.at → Q`). Dann braucht die Webseite die Adresse des Servers: `areas/web/env/prod.env` mit `BACKEND_URL=https://mom.2442.io` (Vorlage liegt daneben).
4. **Texte:** Überschrift, Kontakt, Impressum und Datenschutz-Zusatz stellst du im Server unter **System › Webseite** ein (Web und App). Die Webseite holt sie sich alle 5 Minuten, ebenso den App-Download.
5. Die Webseite hat keine Datenbank und keinen Cron. „Anmelden“ und „Mein Konto“ führen zum Server.

### 2. SSO-Zugang
1. Gekoppelt wird je Kanal über `…/sso.php` (siehe oben). Im SSO vergleichst du den Prüfcode und klickst auf **Verbinden**.
2. Stelle im SSO unter Verwaltung › Webseite › Einstellungen den Zugang auf **„Offen“** (mit Selbst-Registrierung). Dann bekommt jeder, der einen Einladungs-Link öffnet, automatisch Zugang. Mom Watch selbst lässt nur Personen mit Einladung in ein Netzwerk hinein; ohne Einladung sieht man nur „Du brauchst eine Einladung“.
3. Wer sich als Erstes anmeldet, wird Verwalter (System) und Gründer des Netzwerks „Familie“.

### 3. Push für die Android-App (Firebase, gratis, einmalig ca. 10 Min)
1. Lege unter <https://console.firebase.google.com> ein Projekt an. Analytics brauchst du nicht, und es bleibt beim **Spark-Tarif (gratis)**.
2. Wähle **App hinzufügen › Android** mit dem Paketnamen `at.momwatch.mom_watch`. Die Datei `google-services.json` brauchst du nicht.
3. Trage im GitHub-Repo unter **Settings › Secrets and variables › Actions › Variables** diese vier Werte ein. Du findest sie in Firebase unter Projekteinstellungen › Allgemein, und sie sind nicht geheim:
   `FIREBASE_PROJECT_ID`, `FIREBASE_APP_ID` (1:…:android:…), `FIREBASE_API_KEY`, `FIREBASE_SENDER_ID` (Projektnummer).
   Optional kommt `SERVER_URL` dazu (Standard `https://mom.2442.io`).
4. Gehe in Firebase zu Projekteinstellungen › Dienstkonten › **Neuen privaten Schlüssel generieren**. Öffne die JSON-Datei und füge ihren Inhalt in der Mom-Watch-Webseite unter **System › Push an die Android-App** ein. Die Datei ist geheim: Sie gehört nur auf deinen Server.
5. Seit 0.6.0 reicht der Schlüssel: Der Server holt sich damit die App-Werte aus Firebase (und legt die Android-App dort bei Bedarf an), die App übernimmt sie automatisch. Die GitHub-Variablen aus Schritt 3 sind dann nicht mehr nötig. Klappt das automatische Holen nicht, unter System die google-services.json einfügen.

### 4. Handys
- **Mama:** Lege sie in der Webseite unter **Netzwerke › Familie › Jemanden ohne eigenes Konto dazunehmen** an. Du bekommst einen Code. Installiere die APK (`https://mom.2442.io/mom-watch.apk`) und gib den Code in der App ein. Erlaube alle Berechtigungen (Benachrichtigungen, Standort, Wecker, Vollbild). Stelle unter **Akku „Nicht eingeschränkt“** ein und löse in der App einmal den **Test-Alarm** aus.
- **Android-Kinder:** Öffne den Einladungs-Link, melde dich an und hole dir unter **Mein Handy** einen Code. Installiere die APK und gib den Code ein.
- **iPhone-Kinder:** Öffne den Einladungs-Link, melde dich an und folge unter **Mein Handy** dem Abschnitt **„iPhone: Meldungen über ntfy“**. Erlaube in den iPhone-Einstellungen für ntfy die „Zeitkritischen Mitteilungen“.

> Ehrlicher Hinweis zum iPhone: Ein Alarm, der auch im **Lautlos-Modus** klingelt, geht nur mit Apples „Critical Alerts“. Das braucht einen Apple-Developer-Account (99 $/Jahr) und eine eigene iOS-App. ntfy kommt als zeitkritische Mitteilung durch, ist aber im Lautlos-Modus nicht zu hören.

## Entwicklung & Tests
Alles läuft in GitHub Actions. Lokal geht es, falls gewünscht, so:
```
php server/tests/run.php      # Ablauf-Tests (SQLite, Push abgefangen)
bash server/tests/http.sh     # HTTP-Tests mit dem eingebauten PHP-Server
bash server/tests/weiche.sh   # hinter der echten Weiche: Health, Kanäle, Cron, Abnahme
bash website/tests/weiche.sh  # eine Weiche, zwei Bereiche: Server und Webseite getrennt hochladen, je T/Q/Prod
```

Die Android-App wird mit `android/app/mom-watch-release.jks` signiert. Der Schlüssel liegt im privaten Repo, damit sich Updates über die alte Version installieren lassen.

## Datenschutz
- Gespeichert werden nur der Name, die Telefonnummer, die Check-ins und der Standort beim Check-in, beim Verlängern, bei SOS und alle 3 Minuten, solange Mamas App offen ist. Alles liegt auf deinem Server.
- Die Webseite sehen nur angemeldete, im SSO freigeschaltete Personen. Mamas Handy ist über einen Geräte-Token verbunden, den du in der Webseite jederzeit entkoppeln kannst.
- ntfy-Themen sind zufällig und wirken wie ein Passwort. Ein neues Thema erstellst du unter Einstellungen.
