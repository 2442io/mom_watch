<?php use MomWatch\View as V; use MomWatch\Logic as L; $a = L::activity($c['activity']); $care = $label === 'Ich kümmere mich'; ?>
<section class="card <?= $care ? 'alarm' : '' ?>" style="margin-top:24px">
  <div class="hero"><div class="badge-ic"><?= $a['emoji'] ?></div><div><p class="eyebrow"><?= V::e($a['label']) ?></p><h2><?= V::e($c['traveler_name']) ?></h2></div></div>
  <form method="post" action="<?= V::url('/a/' . $token) ?>" class="form-actions">
    <button class="btn xl block <?= $care ? 'danger' : '' ?>"><?= V::icon($care ? 'run' : 'check', 22) ?> <?= V::e($label) ?></button>
  </form>
</section>
