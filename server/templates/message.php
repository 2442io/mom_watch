<?php use MomWatch\View as V; ?>
<section class="card" style="margin-top:24px">
  <h2><?= V::e($title) ?></h2>
  <?php if (!empty($text)): ?><p class="muted"><?= V::e($text) ?></p><?php endif; ?>
  <?php if (!empty($link)): ?><div class="form-actions"><a class="btn block" href="<?= V::e($link) ?>">Zur Übersicht</a></div><?php endif; ?>
</section>
