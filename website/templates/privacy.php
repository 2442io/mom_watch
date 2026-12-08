<?php use MomWatchWeb\Site as V; ?>
<main class="wrap doc">
  <h1>Datenschutz</h1>
  <p>Mom Watch speichert nur, was für die Sicherheit unterwegs nötig ist. Die Daten liegen auf dem eigenen Server des Betreibers dieser Seite und werden nicht verkauft, nicht für Werbung genutzt und nicht ausgewertet, außer für die Statistik, die nur die Mitglieder deiner Netzwerke sehen.</p>
  <h2>Was gespeichert wird</h2>
  <ul>
    <li>Dein Name und, wenn du sie einträgst, deine Telefonnummer, damit dich dein Netzwerk im Notfall anrufen kann.</li>
    <li>Deine Meldungen: Aktivität, Titel, Link (zum Beispiel eine Wandertour), Zeitfenster, Notiz, Verlängerungen und Gründe.</li>
    <li>Wer eine Meldung gesehen oder sich um einen Alarm gekümmert hat.</li>
    <li>Gekoppelte Handys: ein zufälliges Geräte-Kennzeichen und, für Android, das Push-Kennzeichen von Firebase.</li>
  </ul>
  <h2>Anmeldung</h2>
  <p>Die Anmeldung läuft über ein eigenes Single-Sign-on. Dafür wird ein Anmelde-Cookie gesetzt. Es gibt keine Werbe- oder Analyse-Cookies und kein Tracking.</p>
  <h2>Benachrichtigungen</h2>
  <p>Android-Handys bekommen Meldungen über Firebase Cloud Messaging von Google. iPhones bekommen sie über die App ntfy. Beide Dienste sehen dabei den Text der Meldung, zum Beispiel „Anna ist überfällig“.</p>
  <h2>Löschen</h2>
  <p>Wenn du ein Netzwerk verlässt oder entfernt wirst, sehen die anderen deine neuen Meldungen nicht mehr. Für eine vollständige Löschung deiner Daten wende dich an den Betreiber<?php if ($s['contact'] !== ''): ?>: <a href="mailto:<?= V::e($s['contact']) ?>"><?= V::e($s['contact']) ?></a><?php endif; ?>.</p>
  <?php if ($s['privacy'] !== ''): ?><h2>Weitere Angaben</h2><?= V::paras($s['privacy']) ?><?php endif; ?>
  <p><a href="<?= V::url('/') ?>">Zur Startseite</a></p>
</main>
