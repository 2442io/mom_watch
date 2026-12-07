<?php use MomWatch\View as V; use MomWatch\Logic as L; $a = L::activity($c['activity']); ?>
<section class="card">
  <h1><?= V::e($a['emoji'] . ' ' . $c['traveler_name'] . ': ' . $a['label']) ?></h1>
  <form method="post" action="<?= V::url('/a/' . $token) ?>">
    <button class="btn big <?= $label === 'Ich kümmere mich' ? 'red' : '' ?>"><?= V::e($label) ?></button>
  </form>
</section>
