<?php use MomWatch\View as V; ?>
<section class="card">
  <h1><?= V::e($title) ?></h1>
  <?php if (!empty($text)): ?><p><?= V::e($text) ?></p><?php endif; ?>
  <?php if (!empty($link)): ?><p><a class="btn" href="<?= V::e($link) ?>">Zur App</a></p><?php endif; ?>
</section>
