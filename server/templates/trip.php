<?php use MomWatch\View as V; use MomWatch\Logic as L;
$labels = ['start' => 'gemeldet', 'extend' => 'verlängert', 'finish' => 'zurück', 'cancel' => 'abgebrochen']; ?>
<p style="margin:8px 4px"><a href="<?= V::url('/') ?>" class="small">‹ Übersicht</a></p>
<?php $detail = true; require __DIR__ . '/_trip.php'; ?>
<?php $open = in_array($c['status'], L::OPEN, true);
if (\MomWatch\Checkins::hasTrack($c) || ($open && (int) ($c['loc_every'] ?? 0) >= 0)): $v = V::e(MW_VERSION . MW_RELEASE); ?>
  <h3 id="karte">Karte</h3>
  <section class="card map-card">
    <div id="karte-map" class="mw-map" data-id="<?= V::e($c['id']) ?>" data-route="<?= V::url('/m/' . $c['id'] . '/route') ?>"
      data-name="<?= V::e($c['traveler_name']) ?>" data-alarm="<?= in_array($c['status'], L::ALARM, true) ? '1' : '0' ?>" data-open="<?= $open ? '1' : '0' ?>"
      data-file="<?= V::e(date('Y-m-d', (int) $c['started_at']) . ' ' . $c['traveler_name'] . ' ' . L::label($c)) ?>" role="img" aria-label="Karte mit Weg und letztem Standort"></div>
    <p class="muted small" id="karte-info" style="margin:10px 2px 0">Karte wird geladen …</p>
    <div class="btn-row" style="margin-top:10px">
      <button type="button" class="btn quiet" id="karte-fit"><?= V::icon('map', 18) ?> Ganze Route</button>
      <?php if ($open): ?><button type="button" class="btn quiet" id="karte-follow" aria-pressed="false"><?= V::icon('follow', 18) ?> <?= V::e($c['traveler_name']) ?> folgen</button><?php endif; ?>
      <button type="button" class="btn quiet" id="karte-me" aria-pressed="false"><?= V::icon('locate', 18) ?> Mein Standort</button>
      <?php if ($open): ?><a class="btn quiet" id="karte-nav" href="#" target="_blank" rel="noopener" hidden><?= V::icon('run', 18) ?> Hinfahren</a><?php endif; ?>
    </div>
    <div class="btn-row" style="margin-top:8px" id="karte-export" hidden>
      <a class="btn quiet" id="karte-gmaps" href="#" target="_blank" rel="noopener"><?= V::icon('route', 18) ?> Weg in Google Maps</a>
      <button type="button" class="btn quiet" id="karte-gpx"><?= V::icon('download', 18) ?> GPX-Datei</button>
    </div>
    <p class="muted small" style="margin:8px 2px 0"><?= $open ? 'Nur während der Tour geteilt.' : 'Weg dieser Tour, zum Nachgehen oder für Google Maps, Komoot, OsmAnd (GPX).' ?> Die Route wird <?= \MomWatch\Checkins::TRACK_KEEP_DAYS ?> Tage nach dem Ende gelöscht.</p>
  </section>
  <link rel="stylesheet" href="<?= V::url('/assets/leaflet/leaflet.css') ?>?v=<?= $v ?>">
  <script src="<?= V::url('/assets/leaflet/leaflet.js') ?>?v=<?= $v ?>" defer></script>
  <script src="<?= V::url('/assets/track.js') ?>?v=<?= $v ?>" defer></script>
<?php endif; ?>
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
