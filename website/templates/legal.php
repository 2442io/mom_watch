<?php use MomWatchWeb\Site as V; ?>
<main class="wrap doc">
  <?php if (!empty($missing)): ?>
    <h1><?= V::e(V::t('Seite nicht gefunden')) ?></h1>
    <p><?= V::e(V::t('Diese Seite gibt es hier nicht.')) ?></p>
  <?php else: ?>
    <h1><?= V::e(V::t('Impressum')) ?></h1>
    <?php if ($body === null): ?>
      <p><?= V::e(V::t('Das Impressum ist noch nicht hinterlegt.')) ?></p>
    <?php else: ?>
      <?= V::paras($body) ?>
    <?php endif; ?>
  <?php endif; ?>
  <p><a href="<?= V::url('/') ?>"><?= V::e(V::t('Zur Startseite')) ?></a></p>
</main>
