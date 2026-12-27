# Änderungen

Jede Version hat eine Nummer (z. B. **0.5.0**) und eine Build-Nummer (z. B. **v21**).
Server-ZIP und App aus demselben Build tragen immer dieselbe Build-Nummer.
Die Build-Nummer ist auch der Name der Version in der Weiche (`/control`).

## 0.41.0
- **Die Ortung fällt nach dem Losfahren nicht mehr still aus.** Bei einer Autofahrt war statt des Wegs nur der Startpunkt gespeichert. Im Code gab es zwei Wege dorthin, beide sind jetzt mit Tests abgesichert (`test/live_location_test.dart`):
  - *Funkloch gleich nach dem Start:* Die App zeigte dann den zuletzt gespeicherten Stand. Der war von vor der Tour, und damit schaltete sie die Ortung ab. Jetzt wird jeder Stand gespeichert, und nur der Server beendet die Ortung.
  - *Verspätete Antwort:* Eine Abfrage von kurz vor „Ich bin unterwegs“, die erst danach ankam, wirkte genauso. Ältere Antworten werden jetzt verworfen.
  - War der Bildschirm da schon aus, durfte Android die Ortung nicht neu starten, und die App merkte das nicht. Jetzt öffnet sie eine unterbrochene oder stumme Ortung neu, sobald man die App wieder ansieht.
- **Fehler-Log** unter **Einstellungen › App › Fehler-Log**: Start und Ende der Ortung, gesendete Punkte, Verbindungsfehler, Abstürze. „Probleme“ oder „Alles“, teilen als Textdatei. Höchstens 14 Tage und 3000 Einträge, nur auf dem Handy, ohne Koordinaten, Namen und Nachrichten.
- **Karte ohne Weg:** Statt zweier grauer Knöpfe steht dort „Kein Weg aufgezeichnet“ mit dem Grund. Bei der eigenen Tour öffnet ein Knopf das Log genau dieser Zeit.
- Nur neue App nötig (Server- und Webseiten-ZIP haben nur die neue Nummer).

## 0.40.3
- **Weiche 1.7.2: Zugangs-Link für T und Q funktioniert wieder.** Ist die Webseite als zweiter Bereich eingerichtet, gehört ihr die Startseite, und der Zugangs-Link des Servers (`/t/?zugang=…`) wurde dort mit 403 abgelehnt. Dadurch war auch der Live-Test auf geschütztem T und Q immer rot, obwohl die Version in Ordnung war.
- Nötig ist nur die neue Weiche (/control › Weiche › Von GitHub holen). Server, Webseite und App haben nur die neue Nummer.

## 0.40.2
- **Weniger Akkuverbrauch unterwegs.** Der Standort-Dienst hält die App während einer Tour auch bei ausgeschaltetem Bildschirm wach. Dabei lief bisher alles weiter, was nur für die Anzeige da ist. Jetzt gilt:
  - *Bildschirm aus:* kein Abfragen des Servers alle 20 Sekunden mehr (Chat sogar alle 4). Der aktuelle Stand kommt mit der Antwort auf jeden gesendeten Standort, sonst fragt die App alle 5 Minuten nach. Alarme kommen wie bisher per Push und Wecker.
  - *Standort „Live“:* GPS misst alle 25 statt 15 Sekunden. Gesendet wird zu Fuß etwa jede Minute (bisher alle 30 Sekunden), mit Rad oder Auto alle 25 Sekunden, an einem Ort nach 2 und später alle 5 Minuten. GPS-Rauschen in Gebäuden zählt nicht mehr als Bewegung. Die Route hat zu Fuß dadurch etwas weniger Punkte.
  - *Standort „alle 5/15/30 Min.“:* GPS misst nur noch so oft wie eingestellt (bisher trotzdem alle 15 Sekunden). Mit sicheren Orten alle 2 Minuten, mit Sturzerkennung alle 25 Sekunden.
  - *Sturzerkennung:* die Messwerte kommen gebündelt einmal pro Sekunde statt 50-mal einzeln. Schwellen und Auswertung sind gleich. Nach einem harten Schlag in Fahrt misst die App das Tempo gezielt nach.
  - *Bildschirm an:* Schnee, Szenen und pulsierende Punkte laufen mit 20 statt bis zu 120 Bildern pro Sekunde und halten an, wenn sie verdeckt sind. Schon entschlüsselte Standorte werden nicht jedes Mal neu entschlüsselt.
- Nur neue App nötig (Server- und Webseiten-ZIP haben nur die neue Nummer).

## 0.40.1
- **Sturzerkennung löst nicht mehr beim Einstecken oder Ablegen aus.** Bisher reichte ein einziger kurzer „fast schwerelos“-Messwert mit einem leichten Stoß danach, oder ein harter „Klack“ ganz ohne Fall. Jetzt gilt:
  - *Sturz:* Das Handy muss wirklich fallen (mindestens 2 m/s, etwa 20 cm freier Fall), dann mit über 3,5 g aufschlagen (bisher 2,7 g) und danach 10 Sekunden still liegen (bisher 6).
  - *Zusammenstoß:* Ein harter Schlag ohne Fall zählt nur, wenn das GPS in den 30 Sekunden davor mindestens 15 km/h gemeldet hat. Fährt man danach weiter, kommt keine Frage. Ist „Standort teilen“ auf „Aus“, gibt es kein GPS-Tempo und damit nur die Sturz-Erkennung.
  - Sehr sanfte Stürze (langsam zusammensinken) erkennt das Handy so nicht.
- Nur neue App nötig (Server- und Webseiten-ZIP haben nur die neue Nummer).

## 0.40.0
- **„Was ist neu“ nach jedem Update.** Startet die App zum ersten Mal mit einer neuen Version, zeigt sie einmal ein Fenster mit den Neuerungen (Emoji, kurzer Titel, ein Satz). Wurden mehrere Versionen übersprungen, stehen die Neuerungen aller dazwischen drin – höchstens 4, der Rest über „Alle Neuerungen anzeigen“.
  - Jederzeit wieder unter **Einstellungen › App › Was ist neu** (alle Versionen, neueste oben, „deine Version“ markiert).
  - Nach einer frischen Installation kommt kein Fenster. Kommt das Fenster, wartet das „Neue Version verfügbar“-Fenster bis zum nächsten Mal.
  - Fokus Mode (Mama): nur Punkte, die für sie gedacht sind – bei dieser Version keine, also kein Fenster.
  - Deutsch und Englisch. Die Texte stehen in `lib/services/whats_new.dart`; ein Test verlangt für jede Nummer in `VERSION` einen Eintrag (darf leer sein, wenn nichts Sichtbares dazukam).
- Nur neue App nötig (Server- und Webseiten-ZIP haben nur die neue Nummer).

## 0.39.0
- **Schritte zählen nur noch unterwegs.** Mom Watch erfasst Schritte ausschließlich, solange du selbst eine Tour laufen hast („Ich bin unterwegs“). Vor dem Start merkt sich die App nur den Zählerstand als Ausgangswert, nach dem Ende zählt nichts mehr – auch nicht im Hintergrund.
- **Tages-Statistik nur aus Touren.** Schritte pro Tag, Woche, Monat und Jahr entstehen jetzt auf dem Server aus den Tour-Schritten (am Tag, an dem sie gegangen wurden). Ganztags-Werte älterer App-Versionen (0.36–0.38) werden ignoriert.
- **Einmalig beim Update:** Die bisher gespeicherten Ganztags-Schritte werden gelöscht und aus den Touren neu aufgebaut. Die Schritte im Verlauf jeder Tour bleiben unverändert.
- Texte in Einstellungen › Schritte zählen, Schritte-Seite (App und Web), Hilfe und Webseite sagen das jetzt dazu.

## 0.38.3
- **Neuer SSO-Client 1.3.1** (Server und Weiche). Die Anmeldung über das SSO fragt das SSO jetzt zuerst über IPv4 an und versucht es bei einem Verbindungsfehler automatisch noch einmal. Hilft, wenn der Hoster einen Server die eigene IPv6-Adresse nicht erreichen lässt (SSO und Mom Watch auf demselben Server) – dann scheiterte der Login bisher mit „http request failed“. Im Fehlerlog steht jetzt auch der genaue Grund.
- **Weiche 1.7.1**: enthält denselben SSO-Client (für die Anmeldung an `/control`). Eigene Anpassungen (SSO-Adresse, eigener Cookie-Name) bleiben erhalten.

## 0.38.2
- **Verlauf: Antippen springt direkt zum Weg.** In der Übersicht hatte der Verlauf keine Angabe, ob es eine gespeicherte Route gibt – deshalb tat ein Tippen auf „col · Gassi gehen“ nichts. Jetzt zeigen Einträge mit Route auch in der Übersicht das grüne **„Weg“** und öffnen beim Antippen gleich die Karte (nachgehen, Google Maps, GPX). Im Web führt der Eintrag direkt zur Karte (`/m/…#karte`).
- **Schritte-Statistik: kein Geister-Balken mehr.** Beim Wechsel von *Woche* auf *Monat* wurden kurz noch die 7 Wochen-Balken gezeichnet – der Donnerstag (17.12.) landete so am 4. des Monats und verschwand, sobald die Monatszahlen da waren. Jetzt bleiben die alten Zahlen blass und die Balken erscheinen erst mit den richtigen Daten. Eine verspätete Antwort für einen anderen Zeitraum überschreibt die neue nicht mehr.
- **Schritte heute gleich wie in der Übersicht.** Die Statistik meldet beim Öffnen (und beim Herunterziehen) zuerst den aktuellen Schrittzähler an den Server; vorher konnte sie bis zu 30 Minuten hinterher sein (5 567 in der Übersicht, 5 412 in der Statistik). Die Übersicht liest den Zähler ebenfalls frisch.

## 0.38.1
- **Lauter Alarm: jede Zeile ist antippbar.** Die grünen Haken sind keine Schalter, sie zeigen nur, was Android erlaubt. Jetzt öffnet ein Tippen auf eine Zeile direkt die passende Android-Einstellung, auch wenn der Haken schon grün ist (kleiner Pfeil rechts, darunter steht, wo es in Android liegt):
  - *Benachrichtigungen* → Benachrichtigungen von Mom Watch, *Alarm-Meldungen* und *„Nicht stören“ überschreiben* → Meldungsart „Alarm“, *Vollbild-Alarm* → Vollbild-Meldungen, *Wecker-Lautstärke* → Töne & Lautstärke, *Akku* → App-Info (dort „Akku“).
  - Unter der Liste steht kurz: Ausschalten geht nur in Android, dann klingelt der Alarm bei Lautlos vielleicht nicht mehr.
  - Bei offenen (orangen) Punkten öffnet jetzt auch ein Tippen auf die ganze Zeile dasselbe wie der Knopf.

## 0.38.0
- **„Ich bin unterwegs“ viel kürzer** – fast alles passt jetzt auf einen Bildschirm, statt etwa viermal scrollen:
  - Die Aktivitäten stehen in **drei Reihen, die man seitlich wischt**: *Alltag*, *Sport & Natur*, *Wege & Eigene* (dort auch die eigenen Aktivitäten und „Eigenes …“). Die nächste Kachel schaut am Rand heraus, damit man sieht, dass es weitergeht. Kacheln etwas kleiner, lange Namen („Gassi gehen“) werden verkleinert statt abgeschnitten.
  - **Zuletzt genutzt zuerst:** Die zuletzt gemeldete Aktivität ist schon ausgewählt, und zuletzt genutzte stehen in ihrer Reihe vorne. Auch die Standort-Einstellung bleibt wie beim letzten Mal (nur auf diesem Handy gespeichert).
  - **„Wer & wie“ eingeklappt mit Zusammenfassung:** *Wer soll es wissen?* („Alle 4 Netzwerke · 7 Personen“), *Wer ist mit dabei?* („Nur ich“), *Standort teilen* („Live“) und *Details* (Titel, Link, Notiz). Antippen klappt die Auswahl auf. Fehlt ein Netzwerk, wird die Zeile rot und klappt beim Melden von selbst auf.
  - **Wann?** kompakter: die Dauer steht direkt bei „Zurück spätestens“, die Schnellknöpfe +1/+3/+6 Std und „Dauer“ sind gleich breit (vorher wurde „Dauer“ abgeschnitten).
- Der Fokus Mode (Mama) ist unverändert: dort gibt es weiterhin nur die großen Alltags-Kacheln.

## 0.37.0
- **„System“ heißt jetzt „Admin“** (App und Web, Deutsch und Englisch). Im Web ist der Reiter jetzt `/admin`; alte Links auf `/system` leiten weiter. Wer kein Admin ist, sieht den Bereich weiterhin nicht (404 bzw. 403).
- Behoben: **Admin-Bereich in der App nicht zu finden.** Er war ein unauffälliger Knopf mitten in den Einstellungen und erschien erst nach einem Reiterwechsel, wenn der Server-Stand später kam. Jetzt steht „Admin“ als eigene Karte ganz oben in den Einstellungen und erscheint sofort, sobald der Server antwortet.
- **Einstellungen neu geordnet** in Gruppen: *Du* (Profil, Täglicher Check-in, Statistik, Schritte), *Alarme auf diesem Handy* (Lauter Alarm, Benachrichtigungen, Tests, Berechtigungen), *Auf Tour* (Sturzerkennung, Sichere Orte, Wetter, Schritte zählen), *App* (Sprache, Hilfe, Version, Update), Entkoppeln.
- Alles, was nicht den einzelnen Nutzer betrifft, ist jetzt im **Admin-Bereich**:
  - **Fragen von Nutzern** (vorher oben in der Hilfe der Admins) – in der App mit Zähler, im Web neu mit Antwort-Formular.
  - **Betrieb** (Zustellung, Handys, Personen; vorher in der Statistik).
  - Server-Version und Server-Adresse, Push-Einrichtung am Server.
  - Entfernt: „Netzwerke verwalten (Webseite)“ (gibt es als Reiter in der App) und der Server-Hinweis „siehe System“ beim Push.
- „Verwalter“ heißt in Texten jetzt „Admin“.

## 0.36.0
- Neu: **Akku und Schritte pro Tour.** Die Android-App merkt sich beim Start einer Unterwegs-Meldung den Akkustand und den Schrittzähler des Handys und meldet beides während der Tour etwa alle 5 Minuten (mit dem Standort bzw. im Hintergrund).
  - **Verlauf** (App und Web): bei jeder Tour „Akku −9 %“ und „4.210 Schritte“. Wurde unterwegs geladen, steht „Akku 41 → 88 % (geladen)“ dabei.
  - **Laufende Tour**: Das Netzwerk sieht den aktuellen Akkustand (unter 20 % in Orange) und die Schritte bisher.
  - Beim Beenden ohne Netz wird der Stand beim Drücken mitgeschickt. Beenden Mitreisende die Tour, zählen die zuletzt gemeldeten Werte.
- Neu: **Schritte pro Person und Netzwerk** für **Tag, Woche, Monat und Jahr** (App: Übersicht › „Schritte“, Statistik › 👣, Einstellungen › Schritte; Web: `/schritte`, verlinkt bei Verlauf und Statistik).
  - Große Zahl mit ungefährer Strecke, Ø pro Tag und bester Tag; Balken pro Tag (Woche, Monat) bzw. pro Monat (Jahr), heute hervorgehoben; Rangliste aller im Netzwerk. Beim Tag Vergleich mit dem Schnitt der 7 Tage davor.
  - Mit den Pfeilen zurückblättern (Vorwoche, Vormonat, Vorjahr), bei mehreren Netzwerken eines auswählen.
  - Es sieht nur, wer in einem gemeinsamen Netzwerk ist. Mama-Handys zählen mit.
- **Schritte gibt es nur mit der Android-App** (Schrittzähler des Handys, wie bei Samsung Health; ab Android 10 mit der Freigabe „Körperliche Aktivität“, die App fragt beim ersten Unterwegs einmal). Am iPhone (Web-App) und im Browser gibt es weder Schritte noch Akku, dort steht „Ohne Schritte“. Abschalten: Einstellungen › Schritte zählen.
- Hilfe (App und Web): zwei neue Fragen zu Schritten und Akku. Webseite: „Das ist neu“ zeigt „Schritte und Akku“.
- Server-Upload (Datenbankänderung `019_meters`, läuft von selbst), Webseiten-Upload und neue App nötig.

## 0.35.1
- Fehler behoben: Wer **früher einmal Verwalter** geworden war (z. B. über eine alte SSO-Rolle), blieb es auch ohne die Rolle „admin“ im SSO und sah weiter „System“. 0.35.0 hat das nur für Rollen erkannt, die ab 0.35.0 vergeben wurden.
- Jetzt merkt sich Mom Watch, woher die Rechte kommen: **erste Person** (richtet ein), **in System › Verwalter ernannt** oder **SSO-Rolle „admin“**. Rechte aus dem SSO gelten nur, solange die Rolle besteht, und werden bei jedem Aufruf im Browser abgeglichen. Der letzte Verwalter bleibt immer.
- Aufräumen beim Update (Datenbankänderung `018_admin_by`, läuft von selbst): Die zuerst angelegte Person bleibt Verwalter, alle anderen alten Verwalter verlieren die Rechte. Wer im SSO die Rolle „admin“ hat, bekommt sie beim nächsten Öffnen im Browser zurück. Wer Verwalter sein soll, ohne die SSO-Rolle zu haben, wird unter System › Verwalter ernannt.
- Nur Server-Upload nötig, die App bleibt.

## 0.35.0
- **System nur für Verwalter**, im Web und in der App. Wer kein Verwalter ist, sieht den Reiter bzw. den Eintrag „System“ nicht, und der Server sperrt ihn auch, wenn jemand die Adresse direkt aufruft: `/system` antwortet mit „Nicht gefunden“ (auch Formulare per POST wirken nicht), die App-Schnittstelle `/api/admin…` mit 403. Ein Mama-Handy ist nie Verwalter. Bekommt die App ein 403, schließt sie den System-Bildschirm.
- Neu in System: Karte **„Verwalter“** (Web und App) mit allen Personen, die ein eigenes Konto haben. Dort lässt sich jemand „Zum Verwalter machen“ oder die Rechte entziehen. Der letzte Verwalter bleibt immer.
- SSO-Rolle „admin“ gilt jetzt nur noch, solange sie im SSO besteht: Wird sie dort entfernt, verliert die Person beim nächsten Anmelden die Verwaltung (außer sie ist der letzte Verwalter). Wer über das SSO Verwalter ist, kann nur dort entzogen werden, das steht dann auch bei der Person.
- Server-Upload und neue App nötig, keine Datenbankänderung.

## 0.34.3
- Web-App in **Chrome, Edge und Firefox** (Computer und Android): Die Karte „Mitteilungen auf diesem Gerät“ unter „Handy“ erscheint jetzt in jedem Browser, der Push kann. Bisher kam sie nur am iPhone oder in der schon installierten Web-App.
- Neu in Chrome und Edge: Knopf **„Als App installieren“** auf dieser Karte, sobald der Browser die Installation anbietet. Bisher ging das nur über das kleine Symbol in der Adresszeile bzw. das Menü.
- Hinweis bei blockierten Mitteilungen auch für Chrome/Edge (Symbol links neben der Adresse › Benachrichtigungen › Zulassen).
- `sw.js` und andere Skripte werden mit `charset=utf-8` ausgeliefert.
- Nur Server-Upload nötig, keine Datenbankänderung.

## 0.34.2
- Webseite, Abschnitt „iPhone“: statt des Bildschirmfotos der Web-App jetzt ein **iPhone mit Dynamic Island und Sperrbildschirm**, auf dem Mitteilungen von Mom Watch liegen (Alarm „Anna ist überfällig“, Chat, täglicher Check-in von Mama). Deutsch und Englisch, passt zu hell und dunkel.
- Nur Webseiten-Upload nötig.

## 0.34.1
- Webseite: neuer Abschnitt **„iPhone“** (`#iphone`, auch im Menü): Mom Watch als Web-App ohne App Store, Anleitung in 4 Schritten (Safari, „Zum Home-Bildschirm“, öffnen und anmelden, Mitteilungen einschalten), was geht und was nicht (laut trotz Lautlos, Standort im Hintergrund → ntfy dazu), Bild der Push-Karte. Deutsch und Englisch, hell und dunkel. Der „Neu“-Hinweis oben nennt jetzt die Web-App fürs iPhone.
- Nur Webseiten-Upload nötig.

## 0.34.0
- Neu: **Mom Watch als Web-App fürs iPhone** (PWA), ohne App Store und ohne Apple-Konto. In Safari die Adresse des Servers öffnen, Teilen › **„Zum Home-Bildschirm“**, Mom Watch vom Home-Bildschirm öffnen, einmal anmelden und unter „Handy“ **„Mitteilungen einschalten“** tippen (ab iOS 16.4). Geht genauso in Chrome, Edge und Firefox am Computer.
  - **Push direkt in die Web-App:** Erinnerungen, Alarme, Check-in und Chat kommen als Mitteilung mit Mom-Watch-Symbol. Tippen öffnet die passende Seite in der Web-App (Tour, Check-in, Chat).
  - Normale Meldungen gehen nur über die Web-App. **Alarme** (überfällig, Notruf, roter oder verpasster Check-in, „Nochmal erinnern“) gehen zusätzlich über ntfy, wer es eingerichtet hat, denn nur ntfy darf am iPhone durch „Nicht stören“ klingeln. Klappt der Web-Push nicht, übernimmt ntfy wie bisher.
  - **Nichts einzurichten:** Der Server erzeugt seine VAPID-Schlüssel selbst und speichert sie verschlüsselt. Die Mitteilungen sind für jedes Gerät einzeln verschlüsselt (RFC 8291), Apple, Google und Mozilla sehen den Text nicht.
  - Übersicht: Hinweis „Mom Watch aufs iPhone holen“ bzw. „Mitteilungen einschalten“, nur am iPhone und solange Push fehlt. „Handy“: neue Karte mit dem Stand auf diesem Gerät (Einschalten, Test, Ausschalten), Anleitung für iPhone mit Web-App zuerst und ntfy als Zusatz für laute Alarme, Web-App-Geräte in „Verbundene Geräte“ (entfernbar). Unter Netzwerke steht bei der Person „Web-App“.
  - Was die Web-App am iPhone nicht kann: lauter Alarm trotz Lautlos/„Nicht stören“ und Standort im Hintergrund während einer Tour.
- Hilfe (Web und App): neue bzw. angepasste Fragen zum iPhone, die Suche findet sie auch mit „Safari“, „Web-App“, „PWA“ und „Home-Bildschirm“. Webseite: „Das ist neu“ zeigt „Web-App fürs iPhone“, iPhone-Texte und Datenschutz angepasst.
- Server-Upload (Datenbankänderung `017_webpush`, läuft von selbst), Webseiten-Upload und neue App (nur Hilfetext) nötig.

## 0.33.2
- Hilfe: der Link **„Nicht das Richtige? Frage an die Verwalter senden“** unter den Suchtreffern ist weg, ebenso „Nichts gefunden? Frage an die Verwalter senden“ unter der Liste der häufigen Fragen (App und Web). Eine Frage an die Verwalter gibt es nur noch, wenn die Suche gar nichts findet.
- Server-Upload und neue App nötig, keine Datenbankänderung.

## 0.33.1
- **„Pensionistenmodus“ heißt jetzt „Fokus Mode“** (englisch „Focus Mode“): auf der Webseite (Menü, Abschnitt, „Das ist neu“, Bildtexte), im Browser unter `/einfach`, in der Hilfe und als Status bei Mama, Oma, Opa unter Netzwerke (in App und Web, bisher „Einfache App“).
- Die Adresse `/einfach` bleibt gleich. Auf der Webseite heißt der Abschnitt jetzt `#fokus`, alte Links auf `#pensionisten` funktionieren weiter.
- Die Hilfe-Suche findet die Frage mit „fokus“, „focus“ und weiterhin mit „pensionist“.

## 0.33.0
- Neu: **Weg im Verlauf nachgehen.** Unter Übersicht › Verlauf haben Touren mit gespeicherter Route ein grünes „Weg“. Antippen öffnet die Karte mit dem ganzen gegangenen Weg (Start, Ende, km, Datum).
  - **„Mein Standort“** zeigt dich als blauen Punkt auf der Karte und sagt, wie weit du vom Weg weg bist („Du bist 260 m vom Weg entfernt“). So kann man den Weg im Notfall direkt in der App abgehen.
  - **„Google Maps“** öffnet den Weg als Fußweg-Route (Start, bis zu 8 Zwischenpunkte, Ende). Google legt die Route auf Wege, sie ist also nur ungefähr der gegangene Weg.
  - **„GPX-Datei“** gibt den genauen Weg mit Uhrzeiten über das Teilen-Menü weiter: speichern, an Komoot, OsmAnd, Google My Maps, Garmin oder per WhatsApp schicken.
- Neu auf der **Live-Karte**: Knopf **„Folgen“** (Karte bleibt bei der Person, lädt alle 15 Sekunden nach; selbst verschieben beendet das Folgen) und **„Mein Standort“** (blauer Punkt, Abstand zur Person). Weg nach Google Maps oder als GPX gibt es dort im Menü (⋮).
- **Routen bleiben jetzt 90 Tage** nach dem Ende gespeichert (bisher 1 Tag), danach werden sie automatisch gelöscht. Bei Ende-zu-Ende bleibt der Weg verschlüsselt, entschlüsselt wird nur am Handy bzw. im Browser.
- Web (`/m/<id>#karte`, z. B. für die iPhones): dieselben Knöpfe „folgen“, „Mein Standort“, „Weg in Google Maps“ und „GPX-Datei“. Mit Karte lädt sich die Seite nicht mehr hart neu, solange man folgt oder den eigenen Standort zeigt.
- Hilfe: neue Frage „Kann ich den Weg später nachgehen?“. Webseite: „Das ist neu“ zeigt „Weg nachgehen“, Datenschutz-Text auf 90 Tage angepasst.
- Server-Upload, Webseiten-Upload und neue App nötig, keine Datenbankänderung.

## 0.32.0
- Neu: **Teilen-Knopf** bei jeder Unterwegs-Meldung, kostenlos und ohne Konto. Er öffnet das Teilen-Menü von Android mit einem fertigen Text, man wählt WhatsApp, Signal, SMS oder E-Mail und den Empfänger selbst und sieht den Text vor dem Senden:
  - eigene Tour: „Ich bin unterwegs: 🥾 Wandern – Rax-Runde. Seit 13:00, zurück um ca. 16:00. Tour: <Link>“ (geplant: „Ich bin ab 13:00 unterwegs …“, mit Begleitung: „Ich bin mit Peter unterwegs …“, Reise/Besuch: „Ankunft ca. …“)
  - Tour von jemand anderem: „Mama ist unterwegs: …“
  - bei Alarm: „⚠️ Mama wollte um 16:00 zurück sein und hat sich noch nicht gemeldet.“ bzw. „🆘 … hat Hilfe gerufen“, dazu der **letzte Standort** (nur im Alarmfall), z. B. für Nachbarn ohne App.
  - Wo: eigene Tour unter „Verlängern/Abbrechen“, bei anderen der runde Knopf neben Anrufen/Tour/Karte, in der einfachen App (Mama) ein großer Knopf „Teilen“. Deutsch und Englisch.
- Web und Pensionistenmodus im Browser (`/einfach`): Knopf „Teilen“. Am Handy öffnet er das Teilen-Menü, sonst WhatsApp (wa.me). Ein verschlüsselter Tour-Link wird im Browser entschlüsselt und angehängt.
- Kein Empfangen von Nachrichten, keine WhatsApp-Business-API, nichts Kostenpflichtiges. Hilfe hat eine neue Frage dazu.
- Server-Upload und neue App nötig, keine Datenbankänderung.

## 0.31.0
- Neu: **Suche in der Hilfe** statt „Frage senden“, in der App und im Web (`/hilfe`). Oben ein großes Suchfeld, die Treffer erscheinen schon beim Tippen, der beste ist gleich aufgeklappt, die passenden Wörter sind markiert.
  - Funktioniert wie Elasticsearch, aber ohne Server: **Tippfehler** („alram“, „verschlüselt“, „sturtzerkennung“), **Wortanfänge** („akk“ → Akku), **Teilwörter** („warnung“ → Akku-Warnung, „QR“ → QR-Code), **Synonyme** („stumm“ → lautlos, „Telefon“ → Handy, „hingefallen“ → Sturzerkennung, „Funkloch“ → ohne Netz), **Umlaute** egal (ä = ae), Füllwörter („wie“, „ich“) zählen nicht. Ranking nach Relevanz (Treffer in der Frage zählen mehr, alle Suchwörter gefunden zählt mehr, seltene Wörter zählen mehr).
  - Auf Englisch wird englisch und deutsch gesucht („lautlos“ findet auch „silent“).
  - In der App läuft die Suche auf dem Handy, also **auch ohne Netz**. Im Pensionistenmodus groß wie alles andere.
  - **Nichts gefunden?** Dann kommt „Dazu gibt es noch keine Antwort“ mit dem Knopf „Frage an die Verwalter senden“, der Suchtext steht schon drin. Unter den Treffern gibt es „Nicht das Richtige? Frage an die Verwalter senden“. Ohne Suche steht wie bisher die Liste der häufigen Fragen da.
  - Die Synonyme stehen in einer Datei (`server/src/faq_synonyms.json`), App und Web nutzen dieselbe Liste (Test prüft das).
- Server-Upload und neue App nötig, keine Datenbankänderung.

## 0.30.0
- Neu: **Pensionistenmodus im Browser** unter `<Server-Adresse>/einfach`, für alle ohne Android-Handy (Tablet, Computer, iPhone). Dieselben großen Knöpfe wie die einfache App:
  - **„Ich gehe weg“** → Wohin? (14 große Kacheln, wie in der Mama-App) → Wie lange? (½, 1, 2 oder 3 Stunden). Unterwegs: großer Knopf **„Bin zurück“** bzw. „Bin angekommen“ und „Noch ½ Stunde länger“, dazu wer schon „Gesehen“ getippt hat.
  - **Täglicher Check-in** mit Grün, Gelb (mit Grund, z. B. „Bitte ruft mich an“) und Rot. Schon gemeldet: nur die Uhrzeit und „Nochmal melden“.
  - **Notruf** mit Rückfrage („Ja, Notruf senden“ / „Nein, doch nicht“), Rot im Check-in wird wie in der App ein Notruf. Darunter Rettung 144 und Notruf 112.
  - **Anrufen**: große Knöpfe für alle aus dem Netzwerk mit Telefonnummer.
  - Schrift 21 px, Knöpfe mindestens 72 px hoch, hell und dunkel. Die Seite aktualisiert sich jede Minute.
- **Verbinden ohne Konto:** mit demselben Kopplungs-Code wie das Mama-Handy (Netzwerke › „Code fürs Handy“). Der Browser wird ein eigenes Gerät („Browser (einfach)“), das man unter „Handy“ bzw. beim Netzwerk entfernen kann, oder unten mit „In diesem Browser abmelden“. Wer ein eigenes Konto hat, kommt mit „Mit Konto anmelden“ in dieselbe große Ansicht.
- Sicherheit: das Merk-Cookie gilt nur für `/einfach` (HttpOnly, Secure, SameSite=Lax), Aktionen brauchen ein Formular-Token, Code-Versuche sind wie in der App begrenzt (10 pro Viertelstunde und Adresse). Kein Standort und keine lauten Alarme im Browser.
- Beim Kopplungs-Code steht jetzt auch der Weg ohne App, die Hilfe (`/hilfe`) hat eine neue Frage dazu.
- Webseite: neue Karte „Pensionistenmodus im Browser“ ganz oben bei „Das ist neu“, Hinweis und Link im Abschnitt Pensionistenmodus und bei „Geht auch ganz ohne App“.
- Server- und Webseiten-Upload nötig, keine neue App, keine Datenbankänderung.

## 0.29.0
- **Mehr Aktivitäten zum Auswählen** unter „Ich bin unterwegs“, in App und Web, Deutsch und Englisch. Bisher 9, jetzt 20:
  - Alltag: Garten, Einkaufen, Spazieren, **Gassi gehen 🐕**, Arzt, **Apotheke 💊**, **Friseur 💇‍♀️**, Besuch, **Kirche ⛪**, **Friedhof 🕯️**, **Post & Bank 🏦**
  - Sport: Wandern, Radfahren, **Laufen 🏃**, **Schwimmen 🏊**, **Skifahren ⛷️**
  - Wege: **Autofahrt 🚗**, **Arbeit 💼**, Reise, Unterwegs
- **Mama-Ansicht:** zeigt nur den Alltag (14 große Kacheln, ohne Sport und Arbeit), damit die Liste übersichtlich bleibt. Lange Namen werden verkleinert statt abgeschnitten.
- Beim Zurückkommen heißt der Knopf wie gewohnt „Bin zurück“ (Gassi, Friseur, Kirche …), bei Autofahrt, Arbeit, Besuch und Reise „Bin angekommen“.
- Gassi gehen hat eine eigene kleine Animation (Pfotenabdrücke neben den Fußspuren), wo sonst die Spazier-Spuren laufen. Laufen und Friedhof bekommen die Fußspuren. In der Advent-Zeit bleibt oben wie gewünscht das Fest-Motiv.
- „Eigenes …“: Symbole, die jetzt eine eigene Kachel haben (Auto, Schwimmen, Ski, Kirche), sind dort durch neue ersetzt (Theater, Musik, Karten, Handarbeit, Zelten).
- Server-Upload und neue App nötig (der Server kennt die neuen Aktivitäten erst ab 0.29.0, ältere Server machen daraus „Unterwegs“). Keine Datenbankänderung.

## 0.28.4
- Neu (Webseite): **Die App zum Ausprobieren.** Das Handy oben auf der Seite zeigt jetzt sechs echte Bildschirme (Übersicht, Unterwegs melden, Karte, „Gesehen“, Chat, Pensionistenmodus). Wischen (Handy), mit der Maus ziehen oder antippen blättert weiter, links antippen zurück, Pfeiltasten und Punkte gehen auch. Darunter steht, was man gerade sieht. Von selbst blättert es langsam weiter, bis man selbst etwas tut (nicht bei „weniger Bewegung“).
- Neu (Webseite): **Jedes Handy-Bild lässt sich antippen** und öffnet groß. In der Großansicht wischen oder mit Pfeilen zum nächsten Bild derselben Reihe („Das ist neu“, Galerie), Esc oder × schließt. Mit der Maus neigen sich die Handys leicht mit.
- Deutsch und Englisch, mit Tastatur bedienbar. Nur Webseiten-Upload nötig.

## 0.28.3
- Behoben: **Samsung vibriert bei Lautlos nur, statt laut zu klingeln.** Samsung schaltet den Ton von Benachrichtigungen bei Lautlos stumm, auch wenn sie den Wecker-Ton nutzen. Jetzt spielt die App den Alarm-Ton selbst ab, genau wie eine Wecker-App (eigener Dienst auf dem Wecker-Stream, Wecker-Lautstärke mindestens 85 %). Das gilt für Alarme, „Zeit ist um“, Notruf, den fälligen täglichen Check-in, „Jetzt testen“ und (als kurzer Ton) für „Bitte bestätigen“. Geplante Wecker (Mamas „Zeit ist um“, Check-in-Erinnerung) läuten auch bei geschlossener App und nach einem Neustart.
- Der Ton hört auf, sobald man reagiert: Meldung antippen, „Ton aus“ in der Meldung „Alarm-Ton läuft“, App öffnen (bei Alarmen über andere), „Bin zurück“ bzw. Check-in melden (bei Mama und beim eigenen Check-in), spätestens nach 5 Minuten.
- Darf die App den Ton ausnahmsweise nicht selbst starten, kommt die Meldung wie bisher mit Ton (Meldungsart „Alarm (Ersatz mit Ton)“). Neue Meldungsarten „Alarm“ und „Bitte bestätigen“ ohne eigenen Ton, damit es nicht doppelt klingt.
- Nur App-Update nötig. Server und Webseite unverändert, keine Datenbankänderung.

## 0.28.1
- Behoben (Webseite): **Handy-Bilder waren abgeschnitten.** Bei „Das ist neu“ und „Jahreszeit und Wetter“ fehlte der untere Teil des Handys. Jetzt sieht man jedes App-Bild ganz, mit Rahmen rundherum. „Das ist neu“ zeigt die vier Neuheiten nebeneinander (am Handy untereinander).
- Neu (Webseite): Abschnitt **„Pensionistenmodus · Alles größer. Alles einfacher.“** mit Mamas einfacher App: Schrift und Symbole 40 % größer, nur „Ich gehe weg“, „Bin zurück“ und Check-in, großer Notruf-Knopf, kein Konto, die Familie richtet alles ein. Im Menü als „Pensionisten“.
- Neu (Webseite): Abschnitt **„Geht auch ganz ohne App“**: Android-App, iPhone (ntfy + Browser) und im Browser am Computer, mit Link zum Anmelden.
- Der tägliche Check-in hat jetzt eine eigene Kachel unter dem Pensionistenmodus. Alles auf Deutsch und Englisch.
- Nur Webseiten-Upload nötig.

## 0.28.0
- **Webseite neu gestaltet.** Sie sah aus wie eine Standard-Vorlage. Jetzt wirkt sie ruhig, warm und eigenständig, damit Familien, die auf ihre Eltern aufpassen, ihr vertrauen:
  - Eigene Schrift: Überschriften in einer Serifen-Schrift (Fraunces), Text in Inter. Beide liegen im Paket, nichts wird von Google geladen.
  - Warmer Papier-Ton statt Weiß, feine **Höhenlinien** als Motiv (wie auf einer Wanderkarte), schwebende Kopfleiste. **Sprachauswahl DE/EN oben im Kopf**, auch am Handy (unten im Fuß bleibt sie zusätzlich).
  - Oben ein **echtes App-Bild** im Handy, daneben drei schwebende Meldungen („Anna ist zurück“, „Mama · Check-in 9:02“, „Paul · Alarm in 4:59“ mit laufendem Countdown).
  - Neue Leiste direkt darunter: Ende-zu-Ende verschlüsselt, Daten auf eigenem Server, kostenlos ohne Abo, Made in Austria.
  - „Das ist neu“ als Kachel-Raster mit großen App-Bildern.
  - Neu: **„Was passiert, wenn sich jemand nicht meldet?“** als Zeitleiste in vier Schritten (Bescheid sagen → Erinnerung 15 Min vorher → Countdown 5 Min → Alarm), mit wanderndem Punkt.
  - Neu: Abschnitt **„Für Mama, Papa und alle, die allein leben“** mit Mamas einfacher App und dem täglichen Check-in.
  - Funktionen als Kacheln statt sieben gleicher Abschnitte untereinander.
  - Neu: dunkler Abschnitt **„Eure Daten gehören eurer Familie“** (Verschlüsselung, eigener Server, Standort nur unterwegs, kein Tracking), im Menü als „Sicherheit“.
  - Fragen zweispaltig, Schritte mit großen Ziffern, Schluss-Aufruf dunkel, größerer Fuß mit Spalten.
  - Hell und dunkel, Handy, Deutsch und Englisch. Bei „weniger Bewegung“ steht alles still.
- Nur Webseiten-Upload nötig. Kein Server-Upload (nur die Versionsnummer zieht mit), keine Datenbankänderung, keine neue App.

## 0.27.0
- Neu (Weiche 1.7.0): **Versionen in `/control` direkt von GitHub holen.** Kein Herunterladen und wieder Hochladen der ZIP mehr. Getrennt für **Server**, **Webseite** (oben umschalten) und die **Weiche** selbst.
  - Vor dem Holen siehst du genau, was kommt: „Neueste auf GitHub: **0.27.0 (v140)**“, ob sie schon da ist, und eine Liste der letzten 8 Releases zur Auswahl.
  - Die geholte ZIP läuft genau wie ein Upload: Prüfsumme von GitHub, Prüfung, Code-Abnahme, auf Wunsch gleich auf **T**. Nach Q und Prod kommt sie nur über die Kanäle mit Abnahme, live geht nichts von selbst. Im Verlauf steht „von GitHub build-140 (0.27.0)“.
  - **Weiche von GitHub aktualisieren:** gleicher sicherer Weg wie die hochgeladene ZIP (Sicherung, Selbsttest, bei Fehler sofort die alte zurück), nur nach Bestätigung, nie eine ältere oder dieselbe Version.
  - Token: Die Weiche nimmt das Token, das du schon im Server unter **System › App-Updates von GitHub** eingetragen hast. Optional ein eigenes direkt in `/control`. Das Token wird nie angezeigt.
- Release-Notizen nennen jetzt die echte Weiche-Version (bisher fest „1.6.1“).
- Einmalig nötig: `momwatch-weiche.zip` wie gewohnt in `/control` › Weiche hochladen (Häkchen „App-Profile mit ersetzen“ lassen). Ab dann geht alles per Knopf. Kein Server- oder Webseiten-Upload nötig, keine Datenbankänderung, keine neue App.

## 0.26.3
- Behoben (App): **Ohne Verbindung zum Server war die Übersicht leer** („Keine Verbindung zum Server.“). Die App speichert jetzt den zuletzt geladenen Stand auf dem Handy und zeigt ihn weiter an, oben mit dem Hinweis „Keine Verbindung · Stand von 17:42“. Sie versucht es alle 20 Sekunden wieder, Meldungen warten wie gewohnt im Postausgang. Beim Öffnen der App ist der letzte Stand sofort da, bevor der Server antwortet. Gilt auch für Mamas einfache App. Deutsch und Englisch.
- Auch eine Antwort, die nicht vom Mom-Watch-Server kommt (z. B. Sperrseite des Hosters bei abgelehnter IP, Wartungsseite), gilt jetzt als „nicht erreichbar“ statt als Fehler.
- Nur die App ist neu (Update in der App). Kein Server- oder Webseiten-Upload nötig, keine Datenbankänderung.

## 0.26.2
- Behoben (Webseite): **Bildergalerie „So sieht die App aus“ ließ sich am Computer nicht bewegen.** Auf breiten Bildschirmen waren die Handys links und rechts abgeschnitten, aber weder Wischen noch Scrollen ging. Jetzt ist es ein richtiges Karussell: Pfeile links und rechts, mit der Maus ziehen, Pfeiltasten, Punkte darunter zum Springen, sanft ausgeblendete Ränder. Fährt man mit der Maus über ein Handy, hebt es sich leicht an. Am Handy wischt man wie gewohnt. Deutsch und Englisch.
- Nur Webseiten-Upload nötig.

## 0.26.1
- **Webseite: „Das ist neu“ ganz oben.** Direkt unter dem Überblick stehen jetzt die neuesten Funktionen mit Bildern aus der App: Karte mit Route (0.26), lauter Alarm trotz Lautlos (0.25), „Gesehen“ direkt aus der Meldung und die große einfache App mit „Nochmal erinnern“ (0.25). Oben im Menü der neue Punkt „Neu“. Die Bildergalerie hat zusätzlich die Karte. Deutsch und Englisch.
- Behoben (App): In der einfachen App (große Schrift) war der Knopf „Nochmal erinnern ab …“ zu niedrig, der Text wurde abgeschnitten. Der Knopf wächst jetzt mit.
- Webseiten-Upload nötig (und App für den Knopf). Kein Server-Upload nötig, keine Datenbankänderung.

## 0.26.0
- Neu: **Karte mit Route direkt in der App** statt nur ein Link zu Google Maps. Bei jeder Unterwegs-Meldung mit geteiltem Standort zeigt die Tour-Karte eine kleine Karte mit dem bisherigen Weg und dem letzten Standort (Avatar mit pulsierendem Ring, Uhrzeit und km). Antippen öffnet die große Karte: ganze Route, Weg in km, Start und Rückkehrzeit, „Ganze Route“, „Hinfahren“ (Navigation) und Anrufen. Sie aktualisiert sich alle 30 Sekunden. Bei Alarm ist die Route rot. Auf deiner eigenen Tour siehst du dieselbe Karte, also genau das, was dein Netzwerk sieht.
- Kartenbild von **OpenStreetMap**: kostenlos, ohne Google, ohne Schlüssel. Im Dunkelmodus abgedunkelt.
- **Webseite (iPhones/ntfy):** Die Seite der Tour hat jetzt die Karte mit Route (Leaflet, im Paket enthalten). In der ntfy-Meldung führt der Knopf „📍 Karte“ direkt dorthin. Bei Ende-zu-Ende entschlüsselt der Browser jeden Punkt selbst.
- **Datenschutz:** Jeder geteilte Standort wird während der Tour als Punkt der Route gespeichert (bei Ende-zu-Ende verschlüsselt, der Server sieht keine Orte). Einen Tag nach dem Ende wird die Route gelöscht, bei „Standort nicht teilen“ sofort. Höchstens 5000 Punkte pro Tour; die Karte lädt höchstens 600, gleichmäßig ausgedünnt, und danach nur neue Punkte.
- Hilfe: neue Frage „Wo sehe ich, wo jemand unterwegs gerade ist?“ (App und Web). Webseite: „Live-Standort mit Karte“.
- Datenbank: neue Tabelle `track` (Migration 016, läuft beim Server-Update automatisch). Server- und Webseiten-Upload nötig.
## 0.25.1
- Behoben: **Einfache App (Mama/Oma): Schrift und Icons waren klein, nur die Knöpfe groß.** Jetzt ist alles groß, auf jeder Seite der einfachen App (Startseite, Einstellungen, Hilfe, Notruf, täglicher Check-in, Hinweise und Fenster): kleine Schrift wird um 40 % größer, große Überschriften bleiben, wie sie sind. Icons wachsen mit, die Kopfzeile ist höher. Hat jemand am Handy selbst noch größere Schrift eingestellt, gilt die. Die Felder „Gut / Problem / Alarm“ im Check-in verkleinern ihre Schrift notfalls, statt abgeschnitten zu werden.
- Behoben: **Push „Anna ist unterwegs“ antippen führte ins Leere** (Sperrbildschirm bzw. die Seite, auf der man zuletzt war). Jetzt öffnet sich direkt die Seite „Bitte bestätigen“ mit genau dieser Tour und dem Knopf „Gesehen“, auch wenn die App ganz zu war. Danach „Danke! Anna sieht jetzt, dass du es gesehen hast“ und „Zur Übersicht“. Bei Alarm (keine Rückmeldung, SOS) steht dort „Ich kümmere mich“. Meldungen zur eigenen Tour („Zeit ist um“, „Noch 15 Minuten“) öffnen die Übersicht mit „Bin zurück“ und „Verlängern“; Chat-Meldungen den Reiter Chat.
- Neu: **Knopf „👍 Gesehen“ direkt in der Benachrichtigung** (bei „ist unterwegs“, Erinnerung und „Bitte bestätigen“), bei Alarm „🏃 Ich kümmere mich“. Wirkt, ohne die App zu öffnen, auch am Sperrbildschirm.
- Nur App. Kein Server-Upload nötig, keine Datenbankänderung (Versionsnummer von Server und Webseite trotzdem mitgezogen).

## 0.25.0
- Neu: **Lauter Alarm trotz Lautlos (Android).** Alarme (Zeit abgelaufen, Notruf, keine Rückmeldung, täglicher Check-in fällig) klingeln wie ein Wecker, auch wenn das Handy auf Lautlos oder Vibrieren steht. Bei jedem Alarm stellt die App die Wecker-Lautstärke selbst auf mindestens 85 % (auch schon beim Planen von Mamas Wecker und der Check-in-Erinnerung, damit sie ohne Netz laut läuten). Normale Meldungen bleiben leise.
- Neu: **Einstellungen › „Lauter Alarm“** prüft Schritt für Schritt: Benachrichtigungen, Alarm-Kanal mit Ton, Vollbild-Alarm, Wecker-Lautstärke, Akku „nicht eingeschränkt“ und (empfohlen) „Nicht stören“ überschreiben. Jeder offene Punkt hat einen Knopf, der direkt die richtige Android-Einstellung öffnet (Akku: direkt das Fenster „Zulassen“). Bei Samsung zusätzlich der Hinweis auf „Apps im Standby / Tiefschlaf“. Dazu „Jetzt testen“, am besten bei Lautlos.
- Solange ein nötiger Punkt fehlt, steht auf der Übersicht (auch bei Mama, groß) die Karte „Alarm noch nicht laut eingerichtet“. Sie verschwindet von selbst, sobald alles passt.
- Neu: **„Nochmal erinnern“.** Hat bei deiner Unterwegs-Meldung noch niemand „Gesehen“ getippt, steht auf deiner Tour-Karte „Noch hat niemand bestätigt“ mit dem Knopf „Nochmal erinnern“ (ab 3 Minuten nach dem Melden, danach höchstens alle 5 Minuten, sonst „Nochmal erinnern ab 10:39“). Alle, die noch nicht bestätigt haben, bekommen „🔔 Christoph bittet um Bestätigung“: auf Android einmal laut mit Ton, auch bei Lautlos (eigene Meldungsart „Bitte bestätigen“, kein Dauerklingeln, kein Vollbild), auf dem iPhone über ntfy mit höchster Priorität und Knopf „Gesehen“. Gibt es auch bei Mama (groß), für Mitreisende und im Web. Die automatische Erinnerung nach 10 Minuten bleibt.
- Hilfe: neue Fragen „Klingelt der Alarm auch, wenn das Handy lautlos ist?“ und „Was mache ich, wenn niemand meine Meldung bestätigt?“ (App und Web). Im Web steht für iPhones (ntfy), was dort geht: durch einen Fokus kommen ja, durch den Stumm-Schalter leider nicht (nur mit eigenem Apple-Account und „Critical Alerts“).
- Die App fragt neu nach „Nicht stören“-Zugriff und Akku-Ausnahme (nur wenn du auf den Knopf tippst). Keine Datenbankänderung. Server-Upload nötig (Erinnern-Knopf, Hilfe); die Webseite ist unverändert.

## 0.24.0
- Neu: **Update-Hinweis.** Gibt es eine neue App-Version, fragt die App einmal mit einem Fenster „Neue Version verfügbar · Jetzt installieren / Später“ (nach „Später“ erst in 3 Tagen wieder). Im Hintergrund kommt einmal pro Version eine Meldung „Neue Version von Mom Watch“, Antippen installiert. Dazu ein Punkt am Reiter „Einstellungen“ und das Banner oben, jetzt auch bei Mama (bei ihr ohne Fenster und ohne Meldung, nur das Banner).
- Neu: **Verlauf nach Woche, Monat oder Jahr.** Übersicht › Verlauf › „Alle“: Touren pro Zeitraum mit Zusammenfassung (Touren, SOS, abgebrochen), ältere Zeiträume werden beim Scrollen nachgeladen („Ältere laden“). Auf der Übersicht stehen nur noch die letzten 5.
- Neu: **Saisonales Banner.** Die Statuskarte hat Farben und eine gezeichnete, bewegte Landschaft je Jahreszeit bzw. Fest: Tulpen und Vögel (Frühling), Sonne und Schmetterling (Sommer), Bäume und fallende Blätter (Herbst), Tannen und Schneemann (Winter), Christbaum, Geschenke, Lichterkette und Rentierschlitten (Advent bis Stefanitag), Skyline mit Feuerwerk (31.12.–2.1.), Osterhase und Eier (Gründonnerstag bis Ostermontag). Das Wetter liegt darüber: klar, bewölkt, Nebel, Regen, Starkregen, Gewitter, Schnee, Glätte (Eiszapfen), Hitze, Sturm. Das Fest bleibt, z. B. Christbaum mit Schirm im Regen, ohne Schnee am Boden. Bei Alarm bleibt sie rot und schlicht.
- **Webseite:** neuer Abschnitt „Jahreszeit und Wetter“, Verlauf bei der Statistik, neue App-Bilder (Übersicht im Advent, Verlauf, Jahreszeiten) auf Deutsch und Englisch.
- Neu: **Wetter-Hinweis** auf der Übersicht und bei Mama: „Regen möglich. Schirm mitnehmen.“, Starkregen, Schnee, Glättegefahr, Gewitter, Sturm (Böen ab 60 km/h), Nebel, Hitze. Temperatur neben dem Datum, echter Regen oder Schnee auch in der Animation. Quelle Open-Meteo (kostenlos), nur mit Standort-Erlaubnis, Ort auf etwa 1 km gerundet. Abschaltbar unter Einstellungen › Wetter-Hinweise.

## 0.23.0
- Behoben: **Banner „Alle sind zu Hause“, obwohl du unterwegs bist.** Die eigene Meldung zählt jetzt mit: „Du bist unterwegs · sonst ist niemand aus … unterwegs“ bzw. „Du und Brigitte seid unterwegs“.
- Behoben: **Reihenfolge auf der Übersicht.** Was als Nächstes etwas von dir braucht, steht oben: Alarme und fälliger Check-in zuerst, dann nach Frist (eigene Tour, Touren der anderen, täglicher Check-in nach seinem nächsten Termin).
- Behoben: **Beantwortete Hilfe-Fragen sahen aus wie offene.** Offene stehen oben (orange), beantwortete sind abgehakt „erledigt“ und eingeklappt unter „Erledigt (n)“. Im Web ebenso markiert.
- Behoben: **Fotos im Chat waren in einer riesigen grünen Blase.** Fotos ohne Text stehen jetzt ohne Blase da (Uhrzeit auf dem Bild), Text-Blasen sind nur so breit wie der Text.
- **Verlängern mit eigener Zeit:** neben +30 Min / +1 Std / +2 Std jetzt „Andere Dauer“ und „Bis Uhrzeit“, mit Anzeige der neuen Endzeit. Im Web: „Bis Uhrzeit“.
- **„Bin angekommen“ statt „Bin zurück“** bei Reise, Besuch, Unterwegs und eigenen Aktivitäten (z. B. Arbeitsweg). Bei Garten, Einkaufen, Spazieren, Arzt, Wandern und Rad bleibt „Bin zurück“. Push und ntfy sagen entsprechend „ist angekommen“.
- Neu: **Ohne Netz.** „Bin zurück“, Verlängern, Abbrechen, täglicher Check-in, Notruf und Chat-Texte werden auf dem Handy gespeichert und automatisch gesendet, sobald wieder Netz da ist (auch nach einem Neustart der App). Oben steht orange „Kein Netz · 2 Meldungen warten“ mit Liste, danach grün „nachträglich gesendet“. Wartende Chat-Nachrichten stehen grau mit Uhr im Chat, die Tour-Karte zeigt „wird gesendet, sobald Netz da ist“. Zeit von „Bin zurück“ und Check-in wird mitgeschickt (höchstens 12 Std. zurück).
- Neu: **Einladung per QR-Code.** „Jemanden einladen“ zeigt einen QR-Code (plus Teilen/Kopieren). Das andere Handy scannt ihn mit der Kamera (öffnet die Einladung im Browser) oder in Mom Watch unter „Einladung annehmen › QR-Code scannen“ bzw. beim Anmelden.
- Neu: **Standort pro Tour wählbar:** live, alle 5/15/30 Min. oder aus. Während der Tour gut sichtbar („Dein Standort wird alle 15 Min. geteilt ●“) und mit „Ändern“ umstellbar. Das Netzwerk sieht, wie geteilt wird (App und Web).
- Neu: **Sichere Orte** (Einstellungen): z. B. Zuhause speichern. Kommst du während einer Tour dort an (nachdem du weg warst), erinnert die App „Bist du angekommen?“ oder beendet die Meldung automatisch (einstellbar). Die Orte bleiben nur auf dem Handy.
- Neu: **Sturzerkennung** (Einstellungen, standardmäßig aus): während einer Unterwegs-Meldung erkennt das Handy Sturz oder harten Aufprall mit anschließendem Stillliegen, fragt „Bist du gestürzt?“ und schickt ohne Antwort nach 45 Sekunden einen Notruf mit Standort.
- Neu: **Gemeinsame Tour:** beim Melden „Wer ist mit dabei?“ wählen. Alle Mitreisenden sehen „Du bist dabei“ und dürfen beenden oder verlängern (App und Web). Push nennt alle („Christoph + Brigitte“).
- Neu: **Spenden-Link (optional):** unter System › Webseite einen https-Link eintragen (z. B. PayPal.me), dann erscheint „☕ Mom Watch unterstützen“ in den App-Einstellungen, in der Web-Fußzeile und auf der Webseite. Leer = nichts sichtbar.
- Hilfe: neue Fragen zu ohne Netz, Standort, sicheren Orten, Sturzerkennung und gemeinsamer Tour (App und Web).
- Datenbank: Migrationen `014_loc_every` (Spalte `loc_every` in `checkins`) und `015_companions` (Tabelle `checkin_companions`). Server- **und** Webseiten-Upload nötig. Die App braucht neu die Kamera (nur zum Scannen).

## 0.22.2
- **Hilfe mit den neuen Funktionen:** In der App erklären neue Fragen den schnellen Check-in aus der Erinnerung, eigene Aktivitäten und Dauer, den Live-Standort, Reaktionen im Chat und was zu tun ist, wenn das Update nicht fertig lädt (alles auch auf Englisch). Im Web (`/hilfe`) zwei neue Fragen zu Reaktionen und eigenen Aktivitäten.
- Server-Upload genügt, die Webseite ist unverändert. Keine Datenbankänderung.

## 0.22.1
- Behoben: **Update auf alten Handys bricht ab** („Connection reset by peer“). Der Server legt die APK jetzt zusätzlich als normale Datei ab (`dl/mom-watch-<build>-….apk`), die der Webserver direkt ausliefert – stabiler als der Weg über PHP. Das klappt automatisch, sobald der Server prüft, dass die Datei erreichbar ist; sonst bleibt alles wie bisher. Die App versucht einen abgebrochenen Download jetzt bis zu 3-mal selbst neu und schlägt sonst „Im Browser laden“ vor (der Browser setzt abgebrochene Downloads fort).
- Webseite für Google verbessert: `sitemap.xml` (Deutsch + Englisch), `robots.txt` mit Sitemap, eindeutige Adresse (canonical) und Sprachverweise pro Seite, besserer Titel und Beschreibung, Vorschaubild für geteilte Links, App-Beschreibung für Suchmaschinen. Die Server-Seiten mit Anmeldung bleiben für Suchmaschinen gesperrt.
- Weiche-Profil der Webseite: `/robots.txt` und `/sitemap.xml` werden auch an der Wurzel der Domain von der Webseite beantwortet (Profil in `/control` aktualisieren).
- **Täglicher Check-in direkt aus der Erinnerung:** Antippen der Erinnerung öffnet sofort den Bildschirm „Wie geht es dir?“ mit dem Slider. Das gilt auch, wenn die App beim Antippen geschlossen war oder du die App öffnest, während die Erinnerung läutet. Bisher kam der Bildschirm oft erst nach bis zu 5 Minuten, weil der Server den Termin erst beim nächsten Cron-Lauf „offen“ gesetzt hat. Jetzt ist er sofort offen, sobald die App fragt. Meldungen über die anderen (z. B. „noch nicht gemeldet“) öffnen den Reiter **Check-in**.
- Behoben: **Chat im Web schlecht lesbar.** Im dunklen Modus stand die eigene Nachricht weiß auf Hellgrün, jetzt dunkel auf Hellgrün. Das Eingabefeld zeigt normale, große Schrift statt kleiner Schreibmaschinenschrift (auch bei „Frage stellen“). Reaktions-Zahlen sind im dunklen Modus lesbar.
- Server- **und** Webseiten-Upload nötig. Keine Datenbankänderung.

## 0.22.0
- Neu: **Reaktionen im Chat.** Nachricht lange drücken → Smiley-Leiste (👍 ❤️ 😂 😮 😢 🙏, mit ➕ jeder andere Smiley) und „Text kopieren“. Doppeltippen = ❤️. Die Reaktion hängt direkt unter der Nachricht und springt animiert auf; mehrere gleiche werden gezählt, eigene sind hervorgehoben, nochmal antippen entfernt sie, lange drücken zeigt, wer reagiert hat. Eine Reaktion pro Person und Nachricht (eine neue ersetzt die alte). Im Web (`/nachrichten`) genauso über „☺︎+“.
- Reaktionen sind Smileys ohne Text und werden nicht Ende-zu-Ende verschlüsselt (der Server sieht, wer mit welchem Smiley reagiert hat, nicht den Nachrichtentext).
- Webseite: neuer Abschnitt **Täglicher Check-in**, Live-Standort, eigene Aktivitäten, Dauer frei wählen und Reaktionen beschrieben; Frage „Sieht mein Netzwerk, wo ich gerade bin?“ an den Live-Standort angepasst, zwei neue Fragen. App-Bilder (Unterwegs, Chat) erneuert. Alles auch auf Englisch.
- Datenbank: Migration `013_reactions` (Tabelle `message_reactions`). Server- **und** Webseiten-Upload nötig.

## 0.21.0
- Neu: **„Was?“ selbst definieren.** Unter „Ich bin unterwegs“ gibt es die Kachel **Eigenes …**: Name (z. B. Ruhe, Auszeit, Schlafen) und Symbol wählen. Die eigene Aktivität wird gemerkt und steht beim nächsten Mal neben Garten, Wandern usw. (bis zu 12, zuletzt benutzte zuerst; lange drücken zum Entfernen). Das Netzwerk sieht Name und Symbol in App, Push, ntfy und Web. Im Web genauso unter `/unterwegs`.
- Neu: **Dauer selbst einstellen.** Neben +1 / +3 / +6 Std gibt es den Knopf **Dauer** (Stunden und Minuten in 5-Minuten-Schritten). Bei Mama: „Andere Dauer …“ unter den festen Zeiten (bis 24 Std.). Im Web: Feld „Oder Dauer selbst einstellen“.
- Webseite: „0 € – keine einmaligen oder laufenden Kosten“ und „Zwei Klicks, und alle wissen, wo du bist.“ (auch Englisch).
- Smileys in Auswahl-Chips werden jetzt auch auf Handys ohne passende Schrift angezeigt.
- Datenbank: Migration `012_custom_activity` (Spalten `activity_label`, `emoji` in `checkins`, Tabelle `custom_activities`). Server- **und** Webseiten-Upload nötig.

## 0.20.1
- Fehler behoben: **Live-Standort war verspätet.** Bisher ging der Standort nur beim Melden mit (bei Mama alle 3 Min., solange die App offen war). Jetzt läuft während einer eigenen Unterwegs-Meldung ein Live-Standort: bei Bewegung höchstens alle 30 Sekunden, sonst spätestens alle 2 Minuten, auch bei geschlossener App (Hinweis „Mom Watch: du bist unterwegs“ in der Statusleiste). Beim Öffnen der App wird sofort neu gemessen.
- Der Standort trägt jetzt seine echte Messzeit: Ein alter „letzter bekannter Standort“ wird nicht mehr als „jetzt“ angezeigt und überschreibt keinen neueren.
- Fehler behoben: **Seiten unten abgeschnitten** (Chat, Netzwerke, Statistik, Chat-Eingabe in der Mitte, „Neues Netzwerk“ über „Einladung annehmen“). Ursache: Manche Samsung-Handys melden nach dem Schließen der Tastatur weiter deren Höhe. Die App ignoriert diesen Abstand jetzt, wenn kein Eingabefeld aktiv ist.
- „Verlängern“: +30 Min / +1 Std / +2 Std stehen in einer Zeile. Statistik: Zeitraum und Netzwerke in je einer wischbaren Zeile statt umgebrochen.
- Server-Upload empfohlen (Messzeit des Standorts), keine Datenbank-Änderung.

## 0.20.0
- Täglicher Check-in als Hauptfunktion: eigener Reiter **Check-in** unten (zweite Stelle, mit Zahl, wenn jemand Hilfe braucht oder dein Check-in fällig ist). Dort: dein Slider zum Melden (jederzeit), wer Hilfe braucht, alle von heute, die letzten 7 Tage und „Einrichten“.
- Übersicht: Karte „Täglicher Check-in“ ist immer da, mit einem farbigen Punkt pro Person und „Jetzt melden“. Ohne Einrichtung mit dem Knopf „Täglichen Check-in einrichten“. Gelb, Rot und verpasste Check-ins stehen ganz oben.
- Hilfe überall: Fragezeichen oben rechts auf jeder Seite der App (auch bei Mama), neue Fragen zum Check-in. Im Web ein Fragezeichen oben, Seite `/hilfe` mit häufigen Fragen und „Frage stellen“.
- Statistik ist jetzt über die Übersicht („Verlauf › Statistik“) und die Einstellungen erreichbar, im Web unten in der Fußzeile. Im Web ersetzt der Reiter „Check-in“ die Statistik.
- Server-Upload nötig (Web-Hilfe und Reiter), keine Datenbank-Änderung.

## 0.19.0
- Neu: **Täglicher Check-in**. Zu festen Zeiten (z. B. 9:00 und 20:00, Tage wählbar) meldet eine Person per Slider **Grün** (alles gut), **Gelb** (Problem) oder **Rot** (Alarm).
- Erinnerung: Auf Android geht zur Zeit ein Vollbild-Wecker auf (auch am Sperrbildschirm), der läutet und sich nicht wegwischen lässt, bis ein Code abgegeben ist. Der Server erinnert zusätzlich alle 1–10 Min. (iPhones über ntfy mit dem Knopf „Jetzt melden“, Seite `/taeglich`).
- Gelb: kurze Auswahl „Was ist los?“ (z. B. „Bitte ruft mich an“) oder eigene Nachricht, das Netzwerk bekommt einen Push mit „Anrufen“ und „Ich kümmere mich“.
- Rot: 5 Sekunden zum Abbrechen, dann derselbe Notruf wie der Hilfe-Knopf (Alarm an alle, Standort, „Ich kümmere mich“, zweiter Alarm). Knopf „Rettung 144 anrufen“.
- Ohne Meldung: nach der Frist (Standard 30 Min.) „hat sich noch nicht gemeldet“ ans Netzwerk, nach der doppelten Frist ein Alarm. Meldet sich die Person danach, gibt es Entwarnung. Grün ist sonst still (einstellbar).
- Übersicht in der App: Karte „Check-in heute“ mit allen Personen, Hinweis oben bei Gelb/Rot/verpasst, Verlauf der letzten 7 Tage. Mama sieht auf ihrer Startseite „Täglicher Check-in“ und kann sich jederzeit melden.
- Einrichten in der App: Einstellungen › Täglicher Check-in oder Netzwerke › Person antippen. Für sich selbst jede Person, für andere (z. B. Mama) Gründer und Moderatoren. Zeiten, Tage, Wiederholung, Frist, welche Netzwerke informiert werden, Pause (Urlaub, Spital).
- Bis 60 Min. vor einem Termin zählt eine Meldung schon für diesen Termin. Gelb oder Rot geht auch zwischendurch.
- Datenbank: Migration `011_daily` (Tabellen `daily_plans`, `daily_slots`). Der Grund bei Gelb wird wie die Gründe bei Touren im Klartext gespeichert (nicht Ende-zu-Ende).

## 0.18.0
- Ende-zu-Ende-Verschlüsselung für Chat (Text, Fotos, Dateien), Tour-Link und Standort, in der App und im Web. Jedes Handy und jeder Browser hat einen eigenen Schlüssel (X25519 + AES-256-GCM); der Server speichert nur Geheimtext und verteilt die öffentlichen Schlüssel.
- Alarme über ntfy (iPhones) enthalten keinen Standort mehr, nur den Knopf „Standort ansehen“, der die Seite im Web öffnet und dort entschlüsselt.
- Grenzen: Ein neues Handy oder neue Mitglieder können ältere Nachrichten nicht lesen. Apps bis 0.17 schicken unverschlüsselt, bis sie aktualisiert sind. iPhones brauchen ein aktuelles iOS (Safari mit X25519).
- Notruf: Falls die Schlüssel nicht geholt werden können, geht der Standort lieber unverschlüsselt raus als gar nicht.

## 0.17.0
- Chat: Nachrichten, Dateinamen und Dateien liegen verschlüsselt auf dem Server (libsodium, Schlüssel `vault.key` im Datenordner, nicht in der Datenbank). Ältere Nachrichten verschlüsselt der Timer nachträglich. Push-Meldungen zeigen keinen Inhalt mehr, nur „Neue Nachricht/Neues Foto/Neue Datei“ und von wem.
- Akku-Warnung: Android-Handys melden ihren Akkustand (im Hintergrund etwa alle 15 Minuten). Bei 15 % und nicht am Laden bekommen die Person selbst und alle aus ihren Netzwerken einmal eine Meldung; in der Übersicht steht ein Hinweis.
- Hilfe in der App (Einstellungen › Hilfe und Fragen): häufige Fragen und eigene Frage an die Verwalter. Verwalter sehen offene Fragen und antworten direkt, die Antwort kommt als Meldung.
- Webseite: Bilder der App (Deutsch/Englisch), Abschnitt Chat, Akku-Warnung, Hilfe und Updates, neue Fragen.
- Weiche 1.6.1: `/start` zeigt die Webseite auch mit einem älteren Profil; der Server leitet `/start` notfalls selbst zur Webseite (`/web/`) weiter. Damit kommen Angemeldete zuverlässig auf die Webseite.

## 0.16.0
- Chat: Fotos (Kamera oder Galerie, verkleinert), Dateien bis 10 MB (z. B. PDF) und eine Smiley-Auswahl. Bilder zum Antippen in groß mit Zoom, Dateien öffnen/teilen. Nachrichten nur aus Smileys werden groß gezeigt. Im Web-Chat (iPhones) Fotos ansehen und hochladen.
- Dateien liegen im Datenordner des Servers und sind nur für Leute im jeweiligen Chat abrufbar. Die Art wird am Inhalt erkannt; nur echte Bilder werden angezeigt, alles andere nur heruntergeladen.
- Statuskarte mit Animation: Haus mit Rauch und Sonne bzw. Mond und Sternen (alle zu Hause), Wanderer am Berg, Fahrrad, Fußspuren, Flugzeug, Blumen, Einkaufswagen, Alarm-Glocke. Sind mehrere unterwegs, wechseln die Szenen. „Bewegung reduzieren“ hält sie an.

## 0.15.0
- App-Updates ohne Server-Upload: Der Server holt neue App-Versionen selbst von GitHub (höchstens stündlich über den Timer, oder „Jetzt prüfen“), prüft die SHA-256-Prüfsumme und bietet sie den Handys an. Dafür einmal ein GitHub-Token mit nur Lesezugriff unter System › App-Updates von GitHub einfügen (App oder Web). Der Token wird nie angezeigt und nur an GitHub geschickt.
- Ein Server-ZIP ist nur noch für Server-Änderungen nötig. Die APK im ZIP bleibt als Rückfall, angeboten wird immer die neuere.

## 0.14.0
- Neues App-Design: Schrift Inter, frischeres Grün mit Verläufen, Karten ohne Rahmen mit weichen Schatten, runde Knöpfe.
- Übersicht: Begrüßung mit Datum, große Statuskarte (ruhig, unterwegs oder Alarm, mit Pulsieren), eigene Meldung mit Restzeit-Ring, Karten der anderen mit Avatar, Status und schnellen Knöpfen (Anrufen, Tour, Karte), Verlauf als Liste mit Häkchen. „Ich bin unterwegs“ schwebt unten.
- „Ich bin unterwegs“: Aktivitäten als große Kacheln, Zeit mit Schnellwahl (+1/2/3/6 Std) und Dauer, Netzwerke zum Antippen, Melden-Knopf immer sichtbar.
- Chat mit Sprechblasen im neuen Stil, Anmelden-Seite mit Logo. Sanfte Übergänge und gestaffeltes Einblenden, das „Bewegung reduzieren“ respektiert.

## 0.13.1
- Fehler behoben: App-Update brach beim Herunterladen ab („Connection reset by peer“). Der Server liefert die APK jetzt ohne Zeitlimit und Puffer aus und kann abgebrochene Downloads fortsetzen. Die APK ist kleiner (nur ARM-Handys). Im Update-Fenster gibt es zusätzlich „Im Browser laden“.
- Fehler behoben: „Ich bin unterwegs“ scheiterte mit „exact_alarms_not_permitted“. Die App darf exakte Wecker jetzt ohne Rückfrage stellen (Android 13+) und fällt sonst auf eine ungefähre Erinnerung zurück, statt abzubrechen.

## 0.13.0
- Chat: Nachrichten ans ganze Netzwerk oder an einzelne Personen. In der App neuer Reiter „Chat“ mit Zahl der ungelesenen Nachrichten, neue Nachrichten kommen als Meldung. iPhones (ntfy) antworten über den Knopf „Antworten“ im Web-Chat. Die einfache App (Mama) hat keinen Chat.
- Anmelden direkt in der App: „Anmelden oder registrieren“ öffnet das Konto im Browser, danach verbindet sich die App von selbst. Kein Code aus dem Web mehr nötig. Optional mit Einladungs-Link; Einladungen erscheinen danach auf der Übersicht zum Beitreten.
- Koppeln mit Code bleibt für die einfache App (Mamas Handy).

## 0.12.0
- Einladen per E-Mail-Adresse (App: Netzwerk › „Per E-Mail einladen“, Web: Netzwerk › Jemanden einladen). Hat die Person schon ein Konto, steht die Einladung sofort in ihrer App (mit Meldung), sonst sobald sie sich mit dieser Adresse registriert und anmeldet. Beitreten oder Ablehnen direkt auf der Übersicht.
- Wer einen Einladungs-Link angemeldet öffnet, sieht die Einladung auch in der App.
- Kopplungscode kopierbar: „Code kopieren“ im Web (Mein Handy, Netzwerk) und in der App; in der App zum Koppeln „Einfügen“. Leerzeichen und Bindestriche im Code stören nicht mehr.

## 0.11.0
- Webseite auch angemeldet erreichbar: `/start` zeigt immer die Webseite, unten im Server gibt es den Link „Webseite“. Logo und Menü der Webseite führen dorthin zurück.
- Weiche 1.6.0: die installierte Weiche-Version steht in `/control` oben neben dem Namen (auch auf der Anmeldeseite).
- Weiche 1.6.0: Weiche per ZIP aktualisieren in `/control` › Weiche. Prüft Paket und PHP-Syntax, sichert die alte Weiche in `data/weiche-backup/`, tauscht sie aus, testet sich selbst und nimmt das Update bei einem Fehler sofort zurück. Ältere Version nur nach Rückfrage. Kanäle, Versionen, Domains und `env/` bleiben unberührt.

## 0.10.0
- Webseite auf Englisch: nach Browser-Sprache oder über den Umschalter „Deutsch | English“ unten (merkt sich die Wahl). Englische Überschriften optional unter System › Webseite.
- App auf Englisch: Einstellungen › Sprache (Wie das Handy, Deutsch, English). Datumsformate passen sich an. Meldungen, die der Server schickt (Push, ntfy, Hinweise), sind vorerst noch deutsch.

## 0.9.1
- Die Adresse des Servers (z. B. `/mom/`) zeigt Besuchern jetzt die Webseite, ebenso `/impressum` und `/datenschutz`. Erst „Anmelden“ führt in den Server. Wer angemeldet ist, sieht dort wie bisher seine Übersicht.
- Die Webseite ist zusätzlich immer unter `/web/` erreichbar.

## 0.9.0
- Öffentliche Webseite als eigenes Paket (`momwatch-website.zip`): Startseite mit App-Download, Funktionen, „In drei Schritten startklar“, Fragen, Datenschutz und Impressum.
- Weiche 1.5.0 mit Bereichen: Server und Webseite in einer Weiche, getrennt hochladbar, je mit eigenem T/Q/Prod, eigenen Domains und eigener SSO-Kopplung. Umschalter oben in /control.
- Texte der Webseite (Überschrift, Kontakt, Impressum, Datenschutz-Zusatz) unter System › Webseite, im Web und in der App.

## 0.8.0
- Neues Icon „Standort mit Herz“: App-Symbol (auch als adaptives und einfarbiges Android-Icon), Benachrichtigungs-Symbol, Favicon.
- App neu gestaltet: Reiter unten (Übersicht, Netzwerke, Statistik, Einstellungen), Farben wie im Web, hell und dunkel, runde Symbole, größere Flächen.
- Web: Farbverlauf der Marke auf Hauptknöpfen, ruhigere Karten, feinere Symbole.

## 0.7.0
- Statistik in Web und App: Meldungen, Zeit unterwegs, pünktlich zurück, Zeit bis „Gesehen“, Alarme, Verlängerungen, je Person, Aktivität, Woche und Wochentag; filterbar nach Zeitraum und Netzwerk. Für Verwalter zusätzlich Zustellung (Push/ntfy) und Geräte.
- Bewegung nach festen Regeln: einheitliche Kurven und Zeiten, Knöpfe geben beim Drücken nach, Aufklappen wächst, Countdown rollt nur die Ziffer, die sich ändert; „Bewegung reduzieren“ wird beachtet.

## 0.6.0
- Push ohne GitHub-Variablen: Der Server holt mit dem hinterlegten Firebase-Schlüssel die App-Werte aus dem Firebase-Projekt (legt die Android-App dort bei Bedarf an) und gibt sie der App. Kein neuer App-Build nötig.
- App: Bereich „System“ für Verwalter mit allem aus dem Web (Status, Firebase-Schlüssel, google-services.json, Timer, ntfy-Prüfung, Protokoll).
- App: eigenes Profil (Name, Telefonnummer), Test-Meldung und Probealarm über den Server.

## 0.5.1
- App: animierter Fortschrittsbalken für das Zeitfenster wie im Web (eigene Meldung, Meldungen der anderen, Mamas Ansicht), orange in den letzten 15 Minuten, rot bei Alarm.
- Web: „Sonst ist niemand unterwegs“, wenn nur du unterwegs bist.

## 0.5.0
- Netzwerke direkt in der App: anlegen, Personen per Link einladen (Teilen), Moderatoren ernennen, Mama/Oma mit Code dazunehmen, Einladung annehmen.
- Einheitliche Versionsnummer für Server und App (Dateinamen, App, Webseite).

## 0.4.1
- Update aus der App: Die App erkennt eine neuere Version am eigenen Server und installiert sie.

## 0.4.0
- Jede Person kann „unterwegs“ melden: Tour-Link, Zeitfenster, Netzwerke.
- Erinnerung 15 Minuten vor Ende, verlängern oder abbrechen mit Grund.
- Ein „Gesehen“ reicht; 5 Minuten Countdown bis zum Alarm.
- Netzwerke mit Gründer, Moderatoren und Einladungs-Links.

## 0.3.0
- Neue Web-Oberfläche mit geführter Einrichtung.
- Server hinter der Weiche (T/Q/Prod).
