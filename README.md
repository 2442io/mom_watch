# Mom Watch

Check-in- und Notfall-App für die Familie. Sie läuft auf dem **eigenen Server (PHP)** und meldet sich über das **eigene SSO** an.

Mama tippt vor dem Weggehen auf **Garten / Einkaufen / Spazieren …** und wählt, wie lange sie ungefähr weg ist. Die Kinder bekommen eine Meldung und bestätigen mit **„Gesehen“**. Ist die Zeit um, klingelt auf Mamas Handy ein lauter Vollbild-Alarm (**„Bin zurück“ / „+15 Min“ / „+30 Min“**). Reagiert sie 5 Minuten nicht, bekommen alle Kinder einen Alarm mit Standort. Wer übernimmt, drückt **„Ich kümmere mich“**. Der rote **NOTRUF**-Knopf hat große Kacheln für die Kinder, die Rettung (144), die Polizei (133) und den Euro-Notruf (112) und alarmiert dabei gleichzeitig die Familie.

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
  lib/sso-client.php   SSO-Kit (unverändert aus dem SSO v48)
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
- **Android-App:** https://github.com/2442io/mom_watch/releases/latest/download/mom-watch.apk
- **Server:** https://github.com/2442io/mom_watch/releases/latest/download/momwatch-server.zip

Das Repo ist privat. Die Links funktionieren deshalb nur, wenn du bei GitHub angemeldet bist. Für Mamas Handy nimmst du den Link, den dir später deine eigene Seite anzeigt (`https://mom.2442.io/mom-watch.apk`, ohne Anmeldung).

### 1. Server (easyname)
1. **Subdomain mit SSL anlegen**, z. B. `mom.2442.io`, und eine **MySQL-Datenbank** anlegen. Die des SSO geht auch, weil alle Tabellen mit `mw_` beginnen.
2. **Server-ZIP hochladen:**
   - **Mit Weiche:** Lade die ZIP in `/control` hoch.
   - **Ohne Weiche:** Entpacke sie, lade den Ordner `vNN` hoch und stelle den Webspace der Subdomain auf `…/vNN/public/`.
3. **Die Adresse im Browser öffnen.** Der **Einrichtungs-Assistent** prüft PHP, den Speicherordner und die Verbindung nach außen. Danach fragt er die Datenbank, die SSO-Adresse und den ntfy-Server ab, legt die Tabellen an und schreibt die `.env`, samt `CRON_KEY` und geheimem Schlüssel. Hinter der Weiche zeigt er den Inhalt der `.env` zum Kopieren an, falls er `env/<kanal>.env` nicht selbst schreiben darf.
4. **Cron alle 5 Minuten:** `php /pfad/zu/momwatch/cron.php`. Optional richtest du [cron-job.org](https://cron-job.org) für jede Minute ein. Den Link zeigt die Seite unter Einstellungen › Technik.
5. Unter **Einstellungen › Einrichtung** siehst du ab jetzt jederzeit, was noch fehlt: Cron, Firebase-Schlüssel, Mama gekoppelt.

### 2. Mit dem SSO verbinden
1. Öffne `https://mom.2442.io/` und klicke auf **„Mit SSO verbinden“**. Im SSO vergleichst du den Prüfcode und klickst auf **Verbinden**. Die Zugangsdaten landen in `data/sso/` und überleben jedes Update.
2. Stelle im SSO unter Verwaltung › Webseite › Einstellungen den Zugang auf **„Nur eingeladene Personen“**. Unter Zugriff hakst du dich und deine Brüder an.
3. Wer sich als Erstes anmeldet, wird Verwalter. Weitere Verwalter legst du in der Webseite fest, oder über die SSO-Rolle `admin`.

### 3. Push für die Android-App (Firebase, gratis, einmalig ca. 10 Min)
1. Lege unter <https://console.firebase.google.com> ein Projekt an. Analytics brauchst du nicht, und es bleibt beim **Spark-Tarif (gratis)**.
2. Wähle **App hinzufügen › Android** mit dem Paketnamen `at.momwatch.mom_watch`. Die Datei `google-services.json` brauchst du nicht.
3. Trage im GitHub-Repo unter **Settings › Secrets and variables › Actions › Variables** diese vier Werte ein. Du findest sie in Firebase unter Projekteinstellungen › Allgemein, und sie sind nicht geheim:
   `FIREBASE_PROJECT_ID`, `FIREBASE_APP_ID` (1:…:android:…), `FIREBASE_API_KEY`, `FIREBASE_SENDER_ID` (Projektnummer).
   Optional kommt `SERVER_URL` dazu (Standard `https://mom.2442.io`).
4. Gehe in Firebase zu Projekteinstellungen › Dienstkonten › **Neuen privaten Schlüssel generieren**. Öffne die JSON-Datei und füge ihren Inhalt in der Mom-Watch-Webseite unter **Einstellungen › Push an die Android-App** ein. Die Datei ist geheim: Sie gehört nur auf deinen Server.
5. Starte den GitHub-Build neu, damit die APK mit Push gebaut wird.

### 4. Handys
- **Mama:** Lege sie in der Webseite unter Einstellungen › **Mama hinzufügen** an. Du bekommst einen Code. Installiere die APK (`https://mom.2442.io/mom-watch.apk`) und gib den Code in der App ein. Erlaube alle Berechtigungen (Benachrichtigungen, Standort, Wecker, Vollbild). Stelle unter **Akku „Nicht eingeschränkt“** ein und löse in der App einmal den **Test-Alarm** aus.
- **Android-Kinder:** Melde dich in der Webseite an und hole dir unter Einstellungen › **„Kopplungs-Code für mein Handy“** einen Code. Installiere die APK und gib den Code ein.
- **iPhone-Kinder:** Melde dich in der Webseite an und folge unter Einstellungen dem Abschnitt **„iPhone: Meldungen über ntfy“**. Erlaube in den iPhone-Einstellungen für ntfy die „Zeitkritischen Mitteilungen“.

> Ehrlicher Hinweis zum iPhone: Ein Alarm, der auch im **Lautlos-Modus** klingelt, geht nur mit Apples „Critical Alerts“. Das braucht einen Apple-Developer-Account (99 $/Jahr) und eine eigene iOS-App. ntfy kommt als zeitkritische Mitteilung durch, ist aber im Lautlos-Modus nicht zu hören.

## Entwicklung & Tests
Alles läuft in GitHub Actions. Lokal geht es, falls gewünscht, so:
```
php server/tests/run.php      # Ablauf-Tests (SQLite, Push abgefangen)
bash server/tests/http.sh     # HTTP-Tests mit dem eingebauten PHP-Server
```

Die Android-App wird mit `android/app/mom-watch-release.jks` signiert. Der Schlüssel liegt im privaten Repo, damit sich Updates über die alte Version installieren lassen.

## Datenschutz
- Gespeichert werden nur der Name, die Telefonnummer, die Check-ins und der Standort beim Check-in, beim Verlängern, bei SOS und alle 3 Minuten, solange Mamas App offen ist. Alles liegt auf deinem Server.
- Die Webseite sehen nur angemeldete, im SSO freigeschaltete Personen. Mamas Handy ist über einen Geräte-Token verbunden, den du in der Webseite jederzeit entkoppeln kannst.
- ntfy-Themen sind zufällig und wirken wie ein Passwort. Ein neues Thema erstellst du unter Einstellungen.
