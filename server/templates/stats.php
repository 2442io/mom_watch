<?php
use MomWatch\View as V;
use MomWatch\Stats;
$t = $s['totals'];
$q = static fn(array $over) => V::url('/statistik?' . http_build_query(array_merge(['tage' => $s['days'], 'netz' => $s['network'] ?? ''], $over)));
$fmt = static fn($n) => $n === null ? '–' : ($n > 0 && $n < 0.1 ? '< 0,1' : str_replace('.', ',', (string) $n));
$maxW = max(1, ...array_column($s['weeks'], 'trips'));
$maxD = max(1, ...array_column($s['weekdays'], 1));
$maxP = max(1, ...array_column($s['people'] ?: [['trips' => 1]], 'trips'));
$maxA = max(1, ...array_column($s['activities'] ?: [['trips' => 1]], 'trips'));
?>
<h1>Statistik <a class="h-link" href="<?= V::url('/schritte') ?>">👣 Schritte</a></h1>
<p class="lead"><?= V::e($s['period']) ?><?= $s['network'] ? ' · ' . V::e(current(array_filter($s['networks'], fn($n) => $n['id'] === $s['network']))['name'] ?? '') : ' · alle deine Netzwerke' ?></p>

<div class="filters" role="group" aria-label="Zeitraum und Netzwerk">
  <?php foreach (Stats::PERIODS as $d => $lab): ?>
    <a class="chip<?= $d === $s['days'] ? ' on' : '' ?>" href="<?= $q(['tage' => $d]) ?>"><?= V::e($lab) ?></a>
  <?php endforeach; ?>
</div>
<div class="filters" role="group" aria-label="Netzwerk">
  <?php if (count($s['networks']) > 1): ?>
    <a class="chip<?= !$s['network'] ? ' on' : '' ?>" href="<?= $q(['netz' => '']) ?>">Alle</a>
    <?php foreach ($s['networks'] as $n): ?>
      <a class="chip<?= $s['network'] === $n['id'] ? ' on' : '' ?>" href="<?= $q(['netz' => $n['id']]) ?>"><?= V::e($n['name']) ?></a>
    <?php endforeach; ?>
  <?php endif; ?>
</div>

<?php if (!$t['trips']): ?>
  <section class="card calm"><p style="margin:0">In diesem Zeitraum gab es noch keine Unterwegs-Meldungen. Sobald jemand unterwegs war, siehst du hier, wie oft, wie lange und wie pünktlich.</p></section>
<?php else: ?>

<section class="kpis">
  <div class="kpi big"><span class="k-label">Unterwegs-Meldungen</span><span class="k-value"><?= $t['trips'] ?></span><span class="k-sub"><?= $fmt($t['hours']) ?> Std. unterwegs</span></div>
  <div class="kpi"><span class="k-label">Pünktlich zurück</span><span class="k-value"><?= $t['on_time_pct'] === null ? '–' : $t['on_time_pct'] . ' %' ?></span>
    <?php if ($t['on_time_pct'] !== null): ?><span class="meter" role="img" aria-label="<?= $t['on_time_pct'] ?> Prozent pünktlich"><i style="width:<?= $t['on_time_pct'] ?>%"></i></span><?php endif; ?></div>
  <div class="kpi"><span class="k-label">Ø bis „Gesehen“</span><span class="k-value"><?= $t['ack_minutes'] === null ? '–' : $fmt($t['ack_minutes']) . '<small> Min.</small>' ?></span><span class="k-sub"><?= $t['unacked'] ? $t['unacked'] . '× nicht gesehen' : 'immer gesehen' ?></span></div>
  <div class="kpi"><span class="k-label">Alarme</span><span class="k-value"><?= $t['alarms'] + $t['sos'] ?></span><span class="k-sub"><?= $t['sos'] ?>× Notruf · <?= $t['cancelled'] ?>× abgebrochen</span></div>
  <div class="kpi"><span class="k-label">Verlängert</span><span class="k-value"><?= $t['extended'] ?></span><span class="k-sub"><?= $t['extensions'] ?> Verlängerung<?= $t['extensions'] === 1 ? '' : 'en' ?> insgesamt</span></div>
</section>

<h3>Meldungen pro Woche</h3>
<section class="card">
  <div class="cols" style="--n:<?= count($s['weeks']) ?>">
    <?php foreach ($s['weeks'] as $i => $w): $h = (int) round($w['trips'] * 100 / $maxW); ?>
      <div class="col" tabindex="0" aria-label="<?= V::e($w['label'] . ': ' . $w['trips'] . ' Meldungen, ' . $w['alarms'] . ' Alarme') ?>">
        <span class="tip"><?= V::e($w['label']) ?> · <?= $w['trips'] ?> Meldung<?= $w['trips'] === 1 ? '' : 'en' ?><?= $w['alarms'] ? ' · ' . $w['alarms'] . ' Alarm' : '' ?></span>
        <span class="v"><?= $w['trips'] === $maxW && $w['trips'] > 0 ? $w['trips'] : '' ?></span>
        <i style="height:<?= max($w['trips'] ? 3 : 0, $h) ?>%"></i>
        <span class="x"><?= V::e(substr($w['label'], 3)) ?></span>
      </div>
    <?php endforeach; ?>
  </div>
</section>

<h3>Wer war unterwegs</h3>
<section class="card">
  <ul class="meters">
    <?php foreach ($s['people'] as $p): ?>
      <li>
        <span class="m-name"><?= V::e($p['me'] ? 'Du' : $p['name']) ?></span>
        <span class="m-bar"><i style="width:<?= (int) round($p['trips'] * 100 / $maxP) ?>%"></i></span>
        <span class="m-val"><?= $p['trips'] ?></span>
        <span class="m-sub"><?= $fmt($p['hours']) ?> Std. · <?= $p['on_time_pct'] === null ? 'noch offen' : $p['on_time_pct'] . ' % pünktlich' ?><?= $p['alarms'] ? ' · ' . $p['alarms'] . '× Alarm' : '' ?><?= $p['extensions'] ? ' · ' . $p['extensions'] . '× verlängert' : '' ?></span>
      </li>
    <?php endforeach; ?>
  </ul>
</section>

<div class="two">
  <div>
    <h3>Aktivitäten</h3>
    <section class="card">
      <ul class="meters">
        <?php foreach ($s['activities'] as $a): ?>
          <li><span class="m-name"><?= $a['emoji'] ?> <?= V::e($a['label']) ?></span><span class="m-bar"><i style="width:<?= (int) round($a['trips'] * 100 / $maxA) ?>%"></i></span><span class="m-val"><?= $a['trips'] ?></span></li>
        <?php endforeach; ?>
      </ul>
    </section>
  </div>
  <div>
    <h3>Wochentage</h3>
    <section class="card">
      <div class="cols small" style="--n:7">
        <?php foreach ($s['weekdays'] as $i => [$d, $n]): ?>
          <div class="col" tabindex="0" aria-label="<?= $d ?>: <?= $n ?>"><span class="tip"><?= $d ?> · <?= $n ?></span><span class="v"><?= $n === $maxD && $n > 0 ? $n : '' ?></span><i style="height:<?= max($n ? 3 : 0, (int) round($n * 100 / $maxD)) ?>%"></i><span class="x"><?= $d ?></span></div>
        <?php endforeach; ?>
      </div>
    </section>
  </div>
</div>

<details class="more">
  <summary>Als Tabelle</summary>
  <table class="tbl">
    <thead><tr><th>Person</th><th>Meldungen</th><th>Stunden</th><th>Pünktlich</th><th>Alarme</th></tr></thead>
    <tbody><?php foreach ($s['people'] as $p): ?><tr><td><?= V::e($p['name']) ?></td><td><?= $p['trips'] ?></td><td><?= $fmt($p['hours']) ?></td><td><?= $p['on_time_pct'] === null ? '–' : $p['on_time_pct'] . ' %' ?></td><td><?= $p['alarms'] ?></td></tr><?php endforeach; ?></tbody>
  </table>
  <table class="tbl">
    <thead><tr><th>Woche</th><th>Meldungen</th><th>Alarme</th></tr></thead>
    <tbody><?php foreach ($s['weeks'] as $w): ?><tr><td><?= V::e($w['label']) ?></td><td><?= $w['trips'] ?></td><td><?= $w['alarms'] ?></td></tr><?php endforeach; ?></tbody>
  </table>
</details>
<?php endif; ?>

<?php if (!empty($s['system'])): $y = $s['system']; ?>
  <h3>Betrieb <span class="tag">nur Verwaltung</span></h3>
  <section class="kpis">
    <div class="kpi"><span class="k-label">Benachrichtigungen</span><span class="k-value"><?= $y['sent'] ?></span><span class="k-sub"><?= $y['delivered_pct'] === null ? 'noch keine' : $y['delivered_pct'] . ' % zugestellt' ?><?= $y['failed'] ? ' · ' . $y['failed'] . ' Fehler' : '' ?></span></div>
    <div class="kpi"><span class="k-label">Zugestellt über</span><span class="k-value"><?= $y['via_push'] ?><small> Push</small></span><span class="k-sub"><?= $y['via_ntfy'] ?> über ntfy</span></div>
    <div class="kpi"><span class="k-label">Handys</span><span class="k-value"><?= $y['devices'] ?></span><span class="k-sub"><?= $y['devices_active_7d'] ?> aktiv in 7 Tagen · <?= $y['devices_push'] ?> mit Push</span></div>
    <div class="kpi"><span class="k-label">Personen</span><span class="k-value"><?= $y['members'] ?></span><span class="k-sub">in <?= $y['networks'] ?> Netzwerk<?= $y['networks'] === 1 ? '' : 'en' ?></span></div>
  </section>
<?php endif; ?>
