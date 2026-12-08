<?php use MomWatch\View as V; ?>
<section class="card" style="margin-top:24px">
  <div class="hero"><div class="badge-ic"><img src="<?= V::url('/assets/icon.svg') ?>" alt="" width="40" height="40"></div>
    <div><h2>Mom Watch</h2><p class="muted small">Familien-Check-in mit Alarm</p></div></div>
  <p>Mama tippt vor dem Weggehen, wohin und wie lange. Kommt keine Rückmeldung, bekommen die Kinder einen Alarm mit Standort.</p>
  <div class="stack">
    <?php if ($apk): ?><a class="btn xl block" href="<?= V::url('/mom-watch.apk') ?>"><?= V::icon('download', 22) ?> Android-App laden</a><p class="muted small" style="text-align:center">Version <?= V::e(MW_RELEASE) ?> · <?= V::e(MW_VERSION) ?></p><?php endif; ?>
    <a class="btn quiet block" href="<?= V::url('/') ?>">Anmelden</a>
  </div>
  <?php if ($apk): ?><p class="muted small">Nach dem Installieren den 6-stelligen Code eingeben, den dir die Familie zeigt.</p><?php endif; ?>
</section>
