<?php
// Kurzfassung des täglichen Check-ins für die Übersicht (Web)
use MomWatch\View as V;
$dOpen = $dailyMine['open'] ?? null;
$dOthers = array_values(array_filter($daily ?? [], static fn($p) => !$p['me']));
$dIcon = ['ok' => '🟢', 'problem' => '🟡', 'alarm' => '🔴', 'missed' => '⚪', 'open' => '⏳', 'later' => '·'];
?>
<?php if ($dOpen): ?>
  <a class="btn xl block" href="<?= V::url('/taeglich') ?>" style="margin:12px 0">🟢🟡🔴 Täglicher Check-in: jetzt melden</a>
<?php endif; ?>
<?php if ($dOthers): ?>
  <h3>Täglicher Check-in</h3>
  <section class="card tight">
    <ul class="list">
      <?php foreach ($dOthers as $p): $l = $p['latest']; ?>
        <li><a class="row" href="<?= V::url('/taeglich') ?>">
          <span class="avatar"><?= V::e(mb_substr($p['name'], 0, 1)) ?></span>
          <div class="grow">
            <div class="t"><?= V::e($p['name']) ?></div>
            <div class="s"><?php if ($l): ?><?= $l['status'] === 'open' ? 'fällig ' . V::time($l['due_at']) . ($l['missed'] ? ' · noch nicht gemeldet' : '') : V::time($l['answered_at']) ?><?= $l['note'] ? ' · „' . V::e($l['note']) . '“' : '' ?><?= $l['handled_by'] ? ' · ' . V::e($l['handled_by']) . ' kümmert sich' : '' ?><?php else: ?>heute noch nichts<?= $p['next'] ? ' · nächster ' . V::time($p['next']) : '' ?><?php endif; ?></div>
          </div>
          <span style="font-size:22px"><?= $dIcon[$l['status'] ?? 'later'] ?? '·' ?></span>
        </a></li>
      <?php endforeach; ?>
    </ul>
  </section>
<?php endif; ?>
