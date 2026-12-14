<?php use MomWatchWeb\Site as V; ?>
<main class="wrap doc">
  <h1><?= V::e(V::t('Datenschutz')) ?></h1>
  <p><?= V::e(V::t('Mom Watch speichert nur, was für die Sicherheit unterwegs nötig ist. Die Daten liegen auf dem eigenen Server des Betreibers dieser Seite und werden nicht verkauft, nicht für Werbung genutzt und nicht ausgewertet, außer für die Statistik, die nur die Mitglieder deiner Netzwerke sehen.')) ?></p>
  <h2><?= V::e(V::t('Was gespeichert wird')) ?></h2>
  <ul>
    <li><?= V::e(V::t('Dein Name und, wenn du sie einträgst, deine Telefonnummer, damit dich dein Netzwerk im Notfall anrufen kann.')) ?></li>
    <li><?= V::e(V::t('Deine Meldungen: Aktivität, Titel, Link (zum Beispiel eine Wandertour), Zeitfenster, Notiz, Verlängerungen und Gründe.')) ?></li>
    <li><?= V::e(V::t('Wer eine Meldung gesehen oder sich um einen Alarm gekümmert hat.')) ?></li>
    <li><?= V::e(V::t('Gekoppelte Handys: ein zufälliges Geräte-Kennzeichen und, für Android, das Push-Kennzeichen von Firebase.')) ?></li>
  </ul>
  <h2><?= V::e(V::t('Anmeldung')) ?></h2>
  <p><?= V::e(V::t('Die Anmeldung läuft über ein eigenes Single-Sign-on. Dafür wird ein Anmelde-Cookie gesetzt. Es gibt keine Werbe- oder Analyse-Cookies und kein Tracking.')) ?></p>
  <h2><?= V::e(V::t('Benachrichtigungen')) ?></h2>
  <p><?= V::e(V::t('Android-Handys bekommen Meldungen über Firebase Cloud Messaging von Google. iPhones bekommen sie über die App ntfy. Beide Dienste sehen dabei den Text der Meldung, zum Beispiel „Anna ist überfällig“. Die Web-App (z. B. am iPhone vom Home-Bildschirm) bekommt Meldungen über den Push-Dienst des Browsers (Apple, Google oder Mozilla). Diese Meldungen sind für das einzelne Gerät verschlüsselt, der Push-Dienst sieht den Text nicht.')) ?></p>
  <h2><?= V::e(V::t('Löschen')) ?></h2>
  <p><?= V::e(V::t('Wenn du ein Netzwerk verlässt oder entfernt wirst, sehen die anderen deine neuen Meldungen nicht mehr. Für eine vollständige Löschung deiner Daten wende dich an den Betreiber')) ?><?php if ($s['contact'] !== ''): ?>: <a href="mailto:<?= V::e($s['contact']) ?>"><?= V::e($s['contact']) ?></a><?php endif; ?>.</p>
  <?php $extra = V::lang() === 'en' && trim($s['privacy_en']) !== '' ? $s['privacy_en'] : $s['privacy']; if ($extra !== ''): ?><h2><?= V::e(V::t('Weitere Angaben')) ?></h2><?= V::paras($extra) ?><?php endif; ?>
  <p><a href="<?= V::home() ?>"><?= V::e(V::t('Zur Startseite')) ?></a></p>
</main>
