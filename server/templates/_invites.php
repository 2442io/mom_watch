<?php
// Persönliche Einladungen (per E-Mail oder gemerkter Link): annehmen oder ablehnen
use MomWatch\View as V;
foreach ($pending as $p): ?>
<section class="card calm">
  <div class="hero">
    <div class="badge-ic"><?= V::icon('users', 28) ?></div>
    <div>
      <p class="eyebrow">Einladung<?= $p['by_name'] ? ' von ' . V::e($p['by_name']) : '' ?></p>
      <h2>„<?= V::e($p['network_name']) ?>“ beitreten?</h2>
    </div>
  </div>
  <div class="row" style="display:flex;gap:8px;flex-wrap:wrap">
    <?= V::form('/einladungen/' . $p['id'] . '/annehmen', $me, ' style="flex:1"') ?><button class="btn block"><?= V::icon('check', 18) ?> Beitreten</button></form>
    <?= V::form('/einladungen/' . $p['id'] . '/ablehnen', $me) ?><button class="btn quiet">Ablehnen</button></form>
  </div>
</section>
<?php endforeach; ?>
