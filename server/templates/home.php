<?php
use MomWatch\View as V;
use MomWatch\Logic as L;
$first = explode(' ', trim($me['name']))[0];
$alarm = array_values(array_filter($others, static fn($c) => in_array($c['status'], ['sos', 'escalated', 'due'], true)));
$calm = array_values(array_filter($others, static fn($c) => !in_array($c['status'], ['sos', 'escalated', 'due'], true)));
?>
<h1><?= $alarm ? 'Achtung' : 'Hallo ' . V::e($first) ?></h1>

<?php if (!empty($pending)) require __DIR__ . '/_invites.php'; ?>

<?php // iPhone: Mom Watch als Web-App mit Push (assets/pwa.js zeigt den passenden Teil oder nichts) ?>
<section class="card pwa-hint" data-pwa-hint hidden>
  <div class="hero">
    <div class="badge-ic"><?= V::icon('bell', 26) ?></div>
    <div class="grow">
      <h2 data-when="install">Mom Watch aufs iPhone holen</h2>
      <h2 data-when="off">Mitteilungen einschalten</h2>
      <h2 data-when="denied">Mitteilungen sind blockiert</h2>
      <p class="muted small" data-when="install">Teilen <?= V::icon('ios-share', 14) ?> › „Zum Home-Bildschirm“. Dann bekommst du Alarme und Nachrichten als Push.</p>
      <p class="muted small" data-when="off">Damit dich Alarme, Erinnerungen und Nachrichten erreichen, auch wenn Mom Watch zu ist.</p>
      <p class="muted small" data-when="denied">Einstellungen › Mitteilungen › Mom Watch erlauben.</p>
    </div>
  </div>
  <div class="btn-row" data-when="off" style="grid-template-columns:1fr"><button class="btn block" type="button" data-pwa-do="on"><?= V::icon('bell', 18) ?> Einschalten</button></div>
  <p data-when="install denied" style="margin:10px 0 0"><a class="btn quiet sm" href="<?= V::url('/handy#webapp') ?>">So geht's</a></p>
  <p class="small pwa-msg" data-pwa-msg hidden></p>
</section>

<?php foreach ($alarm as $c): ?><?php require __DIR__ . '/_trip.php'; ?><?php endforeach; ?>

<?php // Was als Nächstes etwas braucht, steht oben: fälliger Check-in vor der eigenen Tour, sonst die Tour zuerst
$dailyFirst = !empty($dailyMine['open']); ?>
<?php if ($dailyFirst) require __DIR__ . '/_daily.php'; ?>

<?php if ($mine): ?>
  <h3>Du</h3>
  <?php foreach ($mine as $c): ?><?php require __DIR__ . '/_trip.php'; ?><?php endforeach; ?>
<?php else: ?>
  <a class="btn xl block fab" href="<?= V::url('/unterwegs') ?>" style="margin-top:12px"><?= V::icon('plus-circle', 24) ?> Ich bin unterwegs</a>
<?php endif; ?>

<?php if (!$dailyFirst) require __DIR__ . '/_daily.php'; ?>

<?php if ($calm): ?>
  <h3>Unterwegs in deinen Netzwerken</h3>
  <?php foreach ($calm as $c): ?><?php require __DIR__ . '/_trip.php'; ?><?php endforeach; ?>
<?php elseif (!$alarm): ?>
  <section class="card calm">
    <div class="hero">
      <div class="badge-ic"><?= V::icon('home', 28) ?></div>
      <div>
        <h2><?= $mine ? 'Sonst ist niemand unterwegs' : 'Alle sind zu Hause' ?></h2>
        <p class="muted small"><?= $mine ? 'Außer dir ist niemand' : 'Niemand' ?> aus <?= V::e(implode(', ', array_column($networks, 'name')) ?: 'deinen Netzwerken') ?> gerade unterwegs.</p>
      </div>
    </div>
  </section>
<?php endif; ?>

<?php if ($journey['next']): $n = $journey['next']; ?>
  <section class="card">
    <a class="next" href="<?= V::url('/einrichtung') ?>">
      <div class="grow">
        <p class="eyebrow" style="color:var(--brand)">Einrichtung · <?= $journey['done'] ?> von <?= $journey['total'] ?></p>
        <h2 style="margin:0"><?= V::e($n['title']) ?></h2>
        <p class="muted small"><?= V::e($n['text']) ?></p>
      </div>
      <span class="chev"><?= V::icon('chevron', 22) ?></span>
    </a>
    <div class="bar"><i style="width:<?= (int) round($journey['done'] * 100 / max(1, $journey['total'])) ?>%"></i></div>
  </section>
<?php endif; ?>

<?php if ($recent): ?>
  <h3>Verlauf <a class="h-link" href="<?= V::url('/schritte') ?>">👣 Schritte</a> <a class="h-link" href="<?= V::url('/statistik') ?>">Statistik</a></h3>
  <section class="card tight">
    <ul class="list timeline">
      <?php $withTrack = \MomWatch\Checkins::withTrack(array_column(array_filter($recent, static fn($c) => (int) ($c['loc_every'] ?? 0) >= 0), 'id')); ?>
      <?php foreach ($recent as $c): $a = L::actOf($c); $hasTrack = isset($withTrack[$c['id']]); ?>
        <li><a class="row" href="<?= V::url('/m/' . $c['id']) . ($hasTrack ? '#karte' : '') ?>">
          <span class="avatar emoji"><?= $a['emoji'] ?></span>
          <div class="grow">
            <div class="t"><?= V::e(($c['member_id'] === $me['id'] ? 'Du' : $c['traveler_name']) . ' · ' . L::label($c)) ?></div>
            <div class="s"><?= V::time((int) $c['started_at']) ?><?= $c['ended_at'] ? '–' . V::time((int) $c['ended_at']) : '' ?>
              <?php if ($c['sos_at']): ?> · <span class="flag">Notruf</span><?php elseif ($c['escalated_at']): ?> · <span class="flag">Alarm</span><?php elseif (($c['end_kind'] ?? '') === 'cancel'): ?> · abgebrochen<?php endif; ?>
              <?php if (($ml = \MomWatch\Steps::tripLine($c)) !== ''): ?><br><span class="meters-line"><?= V::e($ml) ?></span><?php endif; ?></div>
          </div>
          <?php if ($hasTrack): ?><span class="chip way" title="Weg ansehen">🗺 Weg</span><?php endif; ?>
          <span class="when"><?= V::e(substr(V::day((int) $c['started_at']), 0, -6)) ?></span>
        </a></li>
      <?php endforeach; ?>
    </ul>
  </section>
<?php endif; ?>
