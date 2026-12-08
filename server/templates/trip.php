<?php use MomWatch\View as V; use MomWatch\Logic as L;
$labels = ['start' => 'gemeldet', 'extend' => 'verlängert', 'finish' => 'zurück', 'cancel' => 'abgebrochen']; ?>
<p style="margin:8px 4px"><a href="<?= V::url('/') ?>" class="small">‹ Übersicht</a></p>
<?php $detail = true; require __DIR__ . '/_trip.php'; ?>
<?php if ($c['status'] === 'done'): ?>
  <section class="card calm"><p style="margin:0"><b><?= ($c['end_kind'] ?? '') === 'cancel' ? 'Abgebrochen' : 'Zurück' ?></b> um <?= V::time((int) $c['ended_at']) ?><?= !empty($c['end_reason']) ? ' – ' . V::e($c['end_reason']) : '' ?><?= !empty($c['closed_by']) ? ' · beendet von ' . V::e($c['closed_by']) : '' ?></p></section>
<?php endif; ?>
<?php if ($c['events'] || $c['acks']): ?>
  <h3>Verlauf</h3>
  <section class="card">
    <ul class="timeline-events">
      <?php
      $rows = [];
      foreach ($c['events'] as $e) $rows[] = [(int) $e['at'], ($e['name'] ?? $c['traveler_name']) . ' hat ' . ($labels[$e['type']] ?? $e['type'])
          . ($e['type'] === 'extend' ? ' (+' . (int) $e['minutes'] . ' Min.)' : ''), $e['reason']];
      foreach ($c['acks'] as $ack) $rows[] = [(int) $ack['at'], $ack['name'] . ' hat gesehen', null];
      usort($rows, static fn($a, $b) => $a[0] <=> $b[0]);
      foreach ($rows as [$at, $txt, $why]): ?>
        <li><span class="when"><?= V::time($at) ?></span><span><?= V::e($txt) ?><?php if ($why): ?><br><span class="muted">„<?= V::e($why) ?>“</span><?php endif; ?></span></li>
      <?php endforeach; ?>
    </ul>
  </section>
<?php endif; ?>
