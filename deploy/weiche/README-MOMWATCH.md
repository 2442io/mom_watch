# Mom Watch hinter der Weiche (Weiche 1.4.2)

```
momwatch/                  ← Webspace-Pfad von mom.2442.io zeigt HIERHER
├─ index.php  cron.php  .htaccess  .user.ini
├─ weiche/                 Versionsverwaltung (/control) – bei Weiche-Updates ersetzen
├─ data/                   app.php (Mom-Watch-Profil), channels.json, Verlauf – nie ersetzen
├─ env/prod.env            Konfiguration (schreibt der Einrichtungs-Assistent)
├─ shared/<kanal>/storage  Firebase-Schlüssel, Logs je Kanal
├─ shared/<kanal>/sso      SSO-Kopplung je Kanal
└─ versions/vNN/           reiner Code (momwatch-vNN.zip über /control hochladen)
```

Schritt-für-Schritt-Anleitung: README.md im Repository, Abschnitt „Server mit Weiche“.
