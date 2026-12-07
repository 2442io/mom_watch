# Mom Watch

Check-in- und Notfall-App für die Familie.

Mama tippt vor dem Weggehen auf **Garten / Einkaufen / Spazieren …** und wählt, wie lange sie ungefähr weg ist. Die Kinder bekommen eine Nachricht und bestätigen mit **„Gesehen“**. Ist die Zeit um, klingelt bei Mama ein lauter Alarm (**„Bin zurück“ / „+15 Min“ / „+30 Min“**). Reagiert sie 5 Minuten nicht, bekommen alle Kinder einen Alarm mit Standort. Wer übernimmt, drückt **„Ich kümmere mich“**. Der rote **NOTRUF**-Knopf zeigt große Kacheln zum Anrufen der Kinder, der Rettung (144), der Polizei (133) und des Euro-Notrufs (112) und alarmiert dabei gleichzeitig die Familie.

| Wer | Gerät | Was |
|---|---|---|
| Mama | Samsung (Android) | Android-App (APK) |
| Kinder mit Android | Android | Android-App (APK) mit lautem Vollbild-Alarm |
| Kinder mit iPhone | iPhone | Web-App (auf den Home-Bildschirm legen) und die kostenlose App **ntfy** für Meldungen |

## So funktioniert es technisch

- **App:** Flutter. Eine Codebasis für Android und Web.
- **Server:** Firebase. Dazu gehören die Anmeldung (anonym), die Datenbank (Firestore), Cloud Functions und Firebase Cloud Messaging für Push.
- **Server-Timer:** Eine Cloud Function prüft jede Minute alle offenen Check-ins. Der Alarm kommt also auch dann, wenn Mamas Handy aus ist, kein Netz hat oder leer ist.
- **Zusätzlich auf Mamas Handy:** Ein lokaler Wecker klingelt, auch wenn sie gerade kein Netz hat.
- **iPhone:** Meldungen kommen über [ntfy.sh](https://ntfy.sh) (kostenlos) und, wenn aktiviert, über Web-Push der Web-App.
- **Builds:** GitHub Actions baut bei jedem Push die APK und die Web-App und spielt beides automatisch auf Firebase. Du brauchst lokal nichts zu installieren.

Abläufe und Zeiten (in `functions/logic.js`):

| Ereignis | Wer bekommt was |
|---|---|
| Check-in gestartet | Kinder: Info „Mama: Einkaufen, zurück bis ca. 11:30“ |
| 5 Min ohne „Gesehen“ | Kinder, die noch nicht bestätigt haben: Erinnerung |
| Zeit abgelaufen | Mama: lauter Vollbild-Alarm, der klingelt, bis sie reagiert |
| 5 Min ohne Reaktion | Alle Kinder: 🚨 Alarm mit Kartenlink |
| 10 Min danach kümmert sich niemand | Alle Kinder: zweiter Alarm |
| Hilfe-Knopf / 144 / 133 / 112 | Alle Kinder: 🆘 Alarm mit Kartenlink |
| „Bin zurück“ | Kinder: „Mama ist zurück“ bzw. Entwarnung |

---

## Einrichtung (einmalig, ca. 20 Minuten, nur im Browser)

### 1. Firebase-Projekt anlegen
1. Öffne <https://console.firebase.google.com> und tippe auf **Projekt erstellen**. Als Name passt z. B. `mom-watch`. Google Analytics brauchst du nicht.
2. Wechsle links unten zum Tarif **Blaze (Pay as you go)**. Den braucht es für den Server-Timer (Cloud Functions). Bei einer Familie bleibt man praktisch immer im Gratis-Kontingent. Lege trotzdem gleich ein **Budget-Limit von 1 €** mit E-Mail-Warnung an.
3. Gehe zu **Build › Authentication › Jetzt starten** und aktiviere bei den Anmeldeanbietern **Anonym**.
4. Gehe zu **Build › Firestore Database › Datenbank erstellen**. Wähle als Standort **`europe-west3` (Frankfurt)** und den Produktionsmodus.

### 2. Apps registrieren (dabei entstehen die Konfigurationswerte)
1. Öffne **Projekteinstellungen (Zahnrad) › Allgemein › App hinzufügen › Android**. Paketname: `at.momwatch.mom_watch`. Die Datei `google-services.json` brauchst du nicht herunterzuladen.
2. Füge dort noch eine **Web-App** hinzu. Name: `Mom Watch`, und hake **Firebase Hosting** an.
3. Öffne **Projekteinstellungen › Cloud Messaging › Web-Push-Zertifikate** und tippe auf **Schlüsselpaar generieren**.
4. Schick Claude diese Werte (sie sind nicht geheim, sie stehen in jeder App öffentlich drin):
   - `projectId`, `apiKey`, `messagingSenderId`
   - `appId` der Android-App und `appId` der Web-App
   - den Web-Push-Schlüssel (beginnt meist mit `B…`)

   Claude trägt sie in `lib/firebase_config.dart`, `web/firebase-config.js` und `.firebaserc` ein.

### 3. Automatisches Hochladen erlauben (GitHub-Secret)
1. Öffne **Projekteinstellungen › Dienstkonten › Neuen privaten Schlüssel generieren**. Dabei wird eine JSON-Datei heruntergeladen.
2. Gib diesem Dienstkonto in der [Google Cloud IAM-Seite](https://console.cloud.google.com/iam-admin/iam) (dein Projekt auswählen) über den Stift die Rollen **Bearbeiter**, **Cloud Functions-Administrator** und **Dienstkontonutzer**.
3. Öffne im GitHub-Repo **Settings › Secrets and variables › Actions › New repository secret**. Name: `FIREBASE_SERVICE_ACCOUNT`, Inhalt: den gesamten Text der JSON-Datei.
   **Diese Datei ist geheim. Schick sie niemandem, auch nicht Claude.**

Ab dann spielt jeder Push auf `main` automatisch alles auf Firebase. In der Zusammenfassung des Actions-Laufs stehen danach die Links:
- Web-App: `https://<projectId>.web.app`
- Android-APK: `https://<projectId>.web.app/mom-watch.apk`

### 4. Handys einrichten
**Erste Person (z. B. du):** Installiere die APK, wähle „Ich passe auf“ und dann „Neu anlegen“. Du bekommst einen **6-stelligen Familien-Code**.

**Mamas Samsung:**
1. Öffne `https://<projectId>.web.app/mom-watch.apk` im Browser und installiere die Datei. Unbekannte Quellen musst du dafür einmal erlauben.
2. Öffne die App und wähle „Ich bin unterwegs (Mama)“ und dann „Beitreten“. Gib den Code, den Namen und die Telefonnummer ein.
3. Erlaube alle Berechtigungen: Benachrichtigungen, Standort (*„Immer“* oder *„Bei Nutzung“*), Wecker & Erinnerungen sowie Vollbild-Benachrichtigungen.
4. **Wichtig bei Samsung:** Stelle unter Einstellungen › Apps › Mom Watch › Akku die Option **„Nicht eingeschränkt“** ein. Sonst können Alarme verspätet kommen.
5. Löse unter Einstellungen in der App einmal einen **Test-Alarm** aus.

**Android-Kinder:** APK installieren, „Ich passe auf“ wählen, beitreten, Akku auf „Nicht eingeschränkt“ stellen.

**iPhone-Kinder:**
1. Öffne `https://<projectId>.web.app` in **Safari** und lege die Seite über **Teilen › Zum Home-Bildschirm** ab.
2. Öffne die Web-App vom Home-Bildschirm, wähle „Ich passe auf“, tritt bei und tippe auf „Benachrichtigungen aktivieren“.
3. Installiere die App **ntfy** aus dem App Store. Tippe dort auf **+** und abonniere das Thema, das in der Web-App unter **Einstellungen › ntfy** steht.
4. Erlaube in den iPhone-Einstellungen unter Mitteilungen › ntfy die **Zeitkritischen Mitteilungen**. Nimm ntfy außerdem in den Fokus-Modi als erlaubte App auf.

> Ehrlicher Hinweis: Ein Alarm, der auch im **Lautlos-Modus** klingelt, geht auf dem iPhone nur mit Apples „Critical Alerts“. Das braucht einen Apple-Developer-Account und eine eigene iOS-App. ntfy kommt als zeitkritische Mitteilung durch, ist aber im Lautlos-Modus nicht zu hören. Eine Alternative für später ist Pushover (einmalig ca. 5 €), weil es Notfall-Alarme mit Wiederholung kann.

---

## Projektstruktur

```
lib/                       Flutter-App
  screens/traveler_home    Mamas Ansicht (große Knöpfe)
  screens/emergency_screen Notruf-Kacheln
  screens/child_home       Ansicht der Kinder
  services/                Firestore, Push, Standort
functions/                 Cloud Functions (Timer, Benachrichtigungen, ntfy)
  logic.js                 Abläufe und Zeiten (mit Tests)
firestore.rules            Zugriffsregeln: nur Familienmitglieder sehen Daten
android/app/src/main/AndroidManifest.xml  Berechtigungen (Alarm, Standort)
web/                       Web-Push Service Worker, PWA-Manifest
.github/workflows/build.yml  Build (APK + Web) und Deploy
```

Die restlichen Android- und Web-Dateien (Gradle, Icons, index.html) erzeugt `flutter create` im Build automatisch passend zur Flutter-Version.

Die Android-App wird mit dem Schlüssel `android/app/mom-watch-release.jks` signiert. Er liegt im (privaten) Repo, damit sich Updates über die alte Version installieren lassen. Wer Zugriff auf das Repo hat, kann damit Updates signieren.

## Datenschutz
- Gespeichert werden nur Vorname, Telefonnummer, Check-ins und der Standort zum Zeitpunkt des Check-ins bzw. Alarms (EU-Rechenzentrum Frankfurt).
- Nur Mitglieder der Familie (mit Code beigetreten) können die Daten lesen.
- Das ntfy-Thema ist ein zufälliger, 20-stelliger Name. Wer ihn kennt, kann mitlesen. Gib ihn deshalb nur in der Familie weiter.
