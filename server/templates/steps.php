<?php
use MomWatch\View as V;
/** @var array $s Steps::stats */
$q = static fn(array $over) => V::url('/schritte?' . http_build_query(array_merge(['zeit' => $s['period'], 'zurueck' => $s['offset'], 'netz' => $s['network'] ?? ''], $over)));
$n = static fn(int $v) => number_format($v, 0, ',', '.');
$periods = ['day' => 'Tag', 'week' => 'Woche', 'month' => 'Monat', 'year' => 'Jahr'];
$counting = array_values(array_filter($s['people'], static fn($p) => $p['counts']));
$quiet = array_values(array_filter($s['people'], static fn($p) => !$p['counts']));
$me = current(array_filter($s['people'], static fn($p) => $p['me'])) ?: null;
$mine = $me && $me['counts'];
$total = $mine ? $me['total'] : array_sum(array_column($s['people'], 'total'));
// Balken: alle zusammen
$sum = array_fill(0, count($s['buckets']), 0);
foreach ($s['people'] as $p) foreach ($p['series'] as $i => $v) $sum[$i] += $v;
$maxB = max(1, ...$sum);
$maxP = max(1, ...array_column($counting ?: [['total' => 1]], 'total'));
$today = (new DateTimeImmutable('today', new DateTimeZone('Europe/Vienna')));
$todayKey = $s['period'] === 'year' ? $today->format('Y-m') : $today->format('Y-m-d');
$mon = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];
$monLong = ['Jänner', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
$wd = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
$lab = static function (string $b) use ($s, $mon, $wd): string {
    if ($s['period'] === 'year') return $mon[(int) substr($b, 5, 2) - 1];
    $d = new DateTimeImmutable($b);
    if ($s['period'] === 'week') return $wd[(int) $d->format('N') - 1];
    $day = (int) $d->format('j');
    return $day === 1 || $day % 5 === 0 ? (string) $day : '';
};
$long = static function (string $b) use ($s, $monLong, $wd): string {
    if ($s['period'] === 'year') return $monLong[(int) substr($b, 5, 2) - 1];
    $d = new DateTimeImmutable($b);
    return $wd[(int) $d->format('N') - 1] . ' ' . $d->format('j.n.');
};
?>
<h1>Schritte <a class="h-link" href="<?= V::url('/statistik') ?>">Statistik</a></h1>
<p class="lead">Pro Person und Netzwerk. Schritte zählt die Android-App nur, solange jemand unterwegs ist (eigene Tour), am iPhone und im Browser gibt es keine.</p>

<div class="filters" role="group" aria-label="Zeitraum">
  <?php foreach ($periods as $k => $l): ?>
    <a class="chip<?= $k === $s['period'] ? ' on' : '' ?>" href="<?= $q(['zeit' => $k, 'zurueck' => 0]) ?>"><?= $l ?></a>
  <?php endforeach; ?>
  <?php if (count($s['networks']) > 1): ?>
    <span class="sep"></span>
    <a class="chip<?= !$s['network'] ? ' on' : '' ?>" href="<?= $q(['netz' => '']) ?>">Alle Netzwerke</a>
    <?php foreach ($s['networks'] as $nw): ?>
      <a class="chip<?= $s['network'] === $nw['id'] ? ' on' : '' ?>" href="<?= $q(['netz' => $nw['id']]) ?>"><?= V::e($nw['name']) ?></a>
    <?php endforeach; ?>
  <?php endif; ?>
</div>

<nav class="period-nav" aria-label="Zeitraum wechseln">
  <a href="<?= $q(['zurueck' => $s['offset'] + 1]) ?>" aria-label="Davor">‹</a>
  <b><?= V::e($s['label']) ?></b>
  <?php if ($s['offset'] > 0): ?><a href="<?= $q(['zurueck' => $s['offset'] - 1]) ?>" aria-label="Danach">›</a><?php else: ?><span class="off" aria-hidden="true">›</span><?php endif; ?>
</nav>

<section class="kpis">
  <div class="kpi big"><span class="k-label"><?= $mine ? 'Deine Schritte' : 'Schritte, alle zusammen' ?></span><span class="k-value">👣 <?= $n($total) ?></span>
    <span class="k-sub">ca. <?= number_format($total * 0.7 / 1000, 1, ',', '.') ?> km<?php if ($mine && $s['period'] !== 'day' && $me['days']): ?> · Ø <?= $n($me['avg']) ?> pro Tag<?php endif; ?><?php if ($mine && $s['period'] === 'day' && $me['avg7']): ?> · Ø der 7 Tage davor: <?= $n($me['avg7']) ?><?php endif; ?></span></div>
  <?php if ($mine && $me['best_day'] && $s['period'] !== 'day'): $bd = new DateTimeImmutable($me['best_day']); ?>
    <div class="kpi"><span class="k-label">Dein bester Tag</span><span class="k-value"><?= $n($me['best']) ?></span><span class="k-sub"><?= $wd[(int) $bd->format('N') - 1] . ' ' . $bd->format('j.n.') ?></span></div>
  <?php endif; ?>
  <?php if (count($counting) > 1): ?>
    <div class="kpi"><span class="k-label">Netzwerk zusammen</span><span class="k-value"><?= $n(array_sum(array_column($counting, 'total'))) ?></span><span class="k-sub"><?= count($counting) ?> Personen zählen</span></div>
  <?php endif; ?>
</section>

<?php if ($s['period'] !== 'day' && $counting): ?>
  <h3><?= count($counting) > 1 ? 'Alle zusammen' : 'Verlauf' ?></h3>
  <section class="card">
    <div class="cols<?= count($s['buckets']) > 14 ? ' dense' : '' ?>" style="--n:<?= count($s['buckets']) ?>">
      <?php foreach ($s['buckets'] as $i => $b): $v = $sum[$i]; ?>
        <div class="col<?= $b === $todayKey ? ' today' : '' ?>" tabindex="0" aria-label="<?= V::e($long($b) . ': ' . $n($v) . ' Schritte') ?>">
          <span class="tip"><?= V::e($long($b)) ?> · <?= $n($v) ?></span>
          <span class="v"><?= $v === $maxB && $v > 0 ? $n($v) : '' ?></span>
          <i style="height:<?= max($v ? 2 : 0, (int) round($v * 100 / $maxB)) ?>%"></i>
          <span class="x"><?= $lab($b) ?></span>
        </div>
      <?php endforeach; ?>
    </div>
  </section>
<?php endif; ?>

<h3><?= $s['period'] === 'day' ? 'Wer ist wie viel gegangen' : 'Rangliste' ?></h3>
<?php if (!$counting): ?>
  <section class="card calm"><p style="margin:0">Noch keine Schritte. Gezählt wird nur auf Touren: Sobald jemand mit der Android-App unterwegs ist, erscheint es hier.</p></section>
<?php else: ?>
  <section class="card">
    <ul class="meters">
      <?php foreach ($counting as $i => $p): ?>
        <li>
          <span class="m-name"><?= $i < 3 && $p['total'] > 0 ? ['🥇', '🥈', '🥉'][$i] . ' ' : '' ?><?= V::e($p['me'] ? 'Du' : $p['name']) ?></span>
          <span class="m-bar"><i style="width:<?= (int) round($p['total'] * 100 / $maxP) ?>%"></i></span>
          <span class="m-val"><?= $n($p['total']) ?></span>
          <span class="m-sub"><?php if ($s['period'] === 'day'): ?><?= $p['avg7'] ? 'Ø der 7 Tage davor: ' . $n($p['avg7']) : '' ?><?php elseif ($p['days']): ?>Ø <?= $n($p['avg']) ?> pro Tag · Bestwert <?= $n($p['best']) ?><?php else: ?>keine Schritte in diesem Zeitraum<?php endif; ?></span>
        </li>
      <?php endforeach; ?>
    </ul>
  </section>
<?php endif; ?>
<?php if ($quiet): ?>
  <p class="steps-note">Ohne Schritte: <?= V::e(implode(', ', array_map(static fn($p) => $p['me'] ? 'du' : $p['name'], $quiet))) ?>. Am iPhone, im Browser und ohne Freigabe „Körperliche Aktivität“ zählt Mom Watch keine Schritte.</p>
<?php endif; ?>
