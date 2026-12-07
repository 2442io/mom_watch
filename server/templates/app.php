<?php use MomWatch\View as V; ?>
<section class="card">
  <h1>Mom Watch</h1>
  <p>Familien-Check-in: Mama meldet, wohin sie geht und wie lange. Kommt keine Rückmeldung, bekommen die Kinder einen Alarm mit Standort.</p>
  <?php if ($apk): ?>
    <p><a class="btn big" href="<?= V::url('/mom-watch.apk') ?>">Android-App herunterladen</a></p>
    <p class="meta">Nach dem Installieren den Kopplungscode aus den Einstellungen eingeben.</p>
  <?php endif; ?>
  <p><a class="btn" href="<?= V::url('/') ?>">Anmelden (Kinder)</a></p>
</section>
