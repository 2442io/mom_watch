<?php
use MomWatch\View as V;
use MomWatch\Logic as L;
$now = time();
$first = explode(' ', trim($me['name']))[0];
?>
<?php $anyAlarm = (bool) array_filter($open, static fn($c) => in_array($c['status'], ['sos', 'escalated'], true)); ?>
<h1><?= $anyAlarm ? 'Alarm' : ($open ? 'Unterwegs' : 'Hallo ' . V::e($first)) ?></h1>

<?php foreach ($open as $c):
  $a = L::activity($c['activity']);
  $who = $c['traveler_name'];
  $left = intdiv((int) $c['deadline'] - $now, 60);
  $total = max(1, (int) $c['deadline'] - (int) $c['started_at']);
  $pct = min(100, max(3, (int) round(($now - (int) $c['started_at']) * 100 / $total)));
  $iAcked = in_array($me['id'], array_column($c['acks'], 'member_id'), true);
  $isAlarm = in_array($c['status'], L::ALARM, true);
  $map = L::mapsUrl($c);
  $cls = match ($c['status']) { 'sos', 'escalated' => 'alarm', 'due' => 'warn', default => '' };
  [$eyebrow, $headline] = match ($c['status']) {
      'sos' => ['Notruf', $who . ' braucht Hilfe'],
      'escalated' => ['Alarm', 'Keine Rückmeldung von ' . $who],
      'due' => ['Zeit abgelaufen', 'Wecker läuft bei ' . $who],
      default => [$a['label'], $who . ' ist unterwegs'],
  };
?>
  <section class="card <?= $cls ?>">
    <div class="hero">
      <div class="badge-ic"><?= $isAlarm && $c['status'] !== 'due' ? V::icon('alert', 28) : $a['emoji'] ?></div>
      <div>
        <p class="eyebrow"><?= V::e($eyebrow) ?></p>
        <h2><?= V::e($headline) ?></h2>
      </div>
    </div>

    <?php if ($c['status'] === 'sos'): ?>
      <p><b><?= V::e($c['sos_reason'] ?: 'Notruf ausgelöst') ?></b> · um <?= V::time((int) $c['sos_at']) ?> · <?= V::e($a['label']) ?></p>
    <?php elseif ($c['status'] === 'escalated'): ?>
      <p>Sollte um <b><?= V::time((int) $c['deadline']) ?></b> zurück sein (<?= V::e($a['label']) ?>) und hat sich nicht gemeldet.</p>
    <?php elseif ($c['status'] === 'due'): ?>
      <p>Sollte um <?= V::time((int) $c['deadline']) ?> zurück sein. Reagiert sie in 5 Minuten nicht, bekommt ihr alle einen Alarm.</p>
    <?php else: ?>
      <div class="bar" role="progressbar" aria-valuenow="<?= $pct ?>" aria-valuemin="0" aria-valuemax="100"><i style="width:<?= $pct ?>%"></i></div>
      <p class="muted small">Los um <?= V::time((int) $c['started_at']) ?> · zurück bis <b><?= V::time((int) $c['deadline']) ?></b><?= $left >= 0 ? " · noch $left Min." : '' ?><?= (int) $c['extensions'] > 0 ? ' · ' . (int) $c['extensions'] . '× verlängert' : '' ?></p>
    <?php endif; ?>

    <?php if ($c['handled_by_name']): ?>
      <p class="chip" style="margin-top:12px"><?= V::icon('run', 16) ?> <?= V::e($c['handled_by_name']) ?> kümmert sich</p>
    <?php endif; ?>

    <div class="stack">
      <?php if ($isAlarm && !$c['handled_by']): ?>
        <?= V::form('/c/' . $c['id'] . '/care', $me) ?><button class="btn danger xl block"><?= V::icon('run', 22) ?> Ich kümmere mich</button></form>
      <?php elseif (!$iAcked): ?>
        <?= V::form('/c/' . $c['id'] . '/ack', $me) ?><button class="btn xl block"><?= V::icon('check', 22) ?> Gesehen</button></form>
      <?php endif; ?>
      <div class="btn-row">
        <?php if ($c['traveler_phone']): ?><a class="btn <?= $isAlarm ? 'outline' : 'quiet' ?>" href="<?= V::e(V::tel($c['traveler_phone'])) ?>"><?= V::icon('phone') ?> Anrufen</a><?php endif; ?>
        <?php if ($map): ?><a class="btn <?= $isAlarm ? 'outline' : 'quiet' ?>" href="<?= V::e($map) ?>" target="_blank" rel="noopener" title="Standort von <?= V::time((int) $c['loc_at']) ?>"><?= V::icon('map') ?> Standort <small style="font-weight:500;opacity:.75"><?= V::time((int) $c['loc_at']) ?></small></a><?php endif; ?>
      </div>
      <?php if ($isAlarm && $c['status'] !== 'due'): ?>
        <div class="btn-row three">
          <a class="sos-call" href="tel:144">144 Rettung</a>
          <a class="sos-call" href="tel:133">133 Polizei</a>
          <a class="sos-call" href="tel:112">112</a>
        </div>
      <?php endif; ?>
    </div>

    <div class="chips">
      <?php foreach ($c['acks'] as $ack): ?><span class="chip"><?= V::icon('check', 14) ?> <?= V::e($ack['name']) ?></span><?php endforeach; ?>
    </div>

    <?php if ($isAlarm): ?>
      <?= V::form('/c/' . $c['id'] . '/close', $me, ' onsubmit="return confirm(\'Geht es ' . V::e($who) . ' gut? Dann wird der Alarm für alle beendet.\')"') ?>
        <p style="margin-top:14px"><button class="linkbtn" style="color:inherit">Alles in Ordnung – Alarm beenden</button></p></form>
    <?php endif; ?>
  </section>
<?php endforeach; ?>

<?php if (!$open): ?>
  <section class="card calm">
    <div class="hero">
      <div class="badge-ic"><?= V::icon('home', 28) ?></div>
      <div>
        <h2>Gerade ist niemand unterwegs</h2>
        <p class="muted small"><?= $recent ? 'Zuletzt: ' . V::e(L::activity($recent[0]['activity'])['label']) . ', zurück ' . V::e(V::ago((int) ($recent[0]['ended_at'] ?: $recent[0]['started_at']))) : 'Sobald Mama losgeht, siehst du es hier und bekommst eine Meldung.' ?></p>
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
  <h3>Verlauf</h3>
  <section class="card tight">
    <ul class="list timeline">
      <?php foreach ($recent as $c): $a = L::activity($c['activity']); ?>
        <li>
          <span class="avatar emoji"><?= $a['emoji'] ?></span>
          <div class="grow">
            <div class="t"><?= V::e($c['traveler_name'] . ' · ' . $a['label']) ?></div>
            <div class="s"><?= V::time((int) $c['started_at']) ?><?= $c['ended_at'] ? '–' . V::time((int) $c['ended_at']) : '' ?>
              <?php if ($c['sos_at']): ?> · <span class="flag">Notruf</span><?php elseif ($c['escalated_at']): ?> · <span class="flag">Alarm</span><?php endif; ?></div>
          </div>
          <span class="when"><?= V::e(substr(V::day((int) $c['started_at']), 0, -6)) ?></span>
        </li>
      <?php endforeach; ?>
    </ul>
  </section>
<?php endif; ?>
