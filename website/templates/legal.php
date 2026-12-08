<?php use MomWatchWeb\Site as V; ?>
<main class="wrap doc">
  <?php if (!empty($missing)): ?>
    <h1>Seite nicht gefunden</h1>
    <p>Diese Seite gibt es hier nicht.</p>
  <?php else: ?>
    <h1>Impressum</h1>
    <?php if ($body === null): ?>
      <p>Das Impressum ist noch nicht hinterlegt.</p>
    <?php else: ?>
      <?= V::paras($body) ?>
    <?php endif; ?>
  <?php endif; ?>
  <p><a href="<?= V::url('/') ?>">Zur Startseite</a></p>
</main>
