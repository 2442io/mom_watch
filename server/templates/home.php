<?php
use MomWatch\View as V;
use MomWatch\Logic as L;
$refresh = 30;
$now = time();
?>
<?php if (!$open): ?>
  <section class="card ok"><p class="big">✅ Gerade ist niemand unterwegs.</p></section>
<?php endif; ?>

<?php foreach ($open as $c):
  $a = L::activity($c['activity']);
  $left = intdiv((int) $c['deadline'] - $now, 60);
  $iAcked = in_array($me['id'], array_column($c['acks'], 'member_id'), true);
  $isAlarm = in_array($c['status'], L::ALARM, true);
  $map = L::mapsUrl($c);
  [$cls, $status] = match ($c['status']) {
      'sos' => ['alarm', '🆘 HILFE: ' . ($c['sos_reason'] ?: 'Notfall')],
      'escalated' => ['alarm', '🚨 Keine Rückmeldung seit ' . V::time((int) $c['deadline']) . '!'],
      'due' => ['warn', '⏰ Zeit abgelaufen – Alarm läuft bei ' . $c['traveler_name']],
      default => ['', $left >= 0 ? 'Zurück bis ca. ' . V::time((int) $c['deadline']) . " (noch $left Min.)" : 'Zeit gerade abgelaufen'],
  };
?>
  <section class="card <?= $cls ?>">
    <h2><?= V::e($a['emoji'] . ' ' . $c['traveler_name'] . ': ' . $a['label']) ?></h2>
    <p class="status"><?= V::e($status) ?></p>
    <p class="meta">
      Los um <?= V::time((int) $c['started_at']) ?><?= (int) $c['extensions'] > 0 ? ' · ' . (int) $c['extensions'] . '× verlängert' : '' ?>
      <?php if ($c['acks']): ?><br>Gesehen: <?= V::e(implode(', ', array_column($c['acks'], 'name'))) ?><?php endif; ?>
      <?php if ($c['handled_by_name']): ?><br><b>👉 <?= V::e($c['handled_by_name']) ?> kümmert sich</b><?php endif; ?>
      <?php if ($map): ?><br>Standort von <?= V::time((int) $c['loc_at']) ?><?php endif; ?>
    </p>
    <div class="actions">
      <?php if (!$iAcked): ?><?= V::form('/c/' . $c['id'] . '/ack', $me) ?><button class="btn">👍 Gesehen</button></form><?php endif; ?>
      <?php if ($isAlarm && !$c['handled_by']): ?><?= V::form('/c/' . $c['id'] . '/care', $me) ?><button class="btn red">🏃 Ich kümmere mich</button></form><?php endif; ?>
      <?php if ($c['traveler_phone']): ?><a class="btn ghost" href="<?= V::e(V::tel($c['traveler_phone'])) ?>">📞 <?= V::e($c['traveler_name']) ?> anrufen</a><?php endif; ?>
      <?php if ($map): ?><a class="btn ghost" href="<?= V::e($map) ?>" target="_blank" rel="noopener">🗺️ Karte</a><?php endif; ?>
      <?php if ($isAlarm): ?>
        <?= V::form('/c/' . $c['id'] . '/close', $me, ' onsubmit="return confirm(\'Ist ' . V::e($c['traveler_name']) . ' wohlauf? Dann wird der Alarm beendet.\')"') ?>
        <button class="btn ghost">✔ Alles ok, beenden</button></form>
      <?php endif; ?>
    </div>
  </section>
<?php endforeach; ?>

<?php if ($recent): ?>
  <h3>Verlauf</h3>
  <ul class="history">
    <?php foreach ($recent as $c): $a = L::activity($c['activity']); ?>
      <li>
        <span class="emoji"><?= $a['emoji'] ?></span>
        <span><?= V::e($c['traveler_name'] . ': ' . $a['label']) ?>
          <small><?= V::day((int) $c['started_at']) ?><?= $c['ended_at'] ? ' – ' . V::time((int) $c['ended_at']) : '' ?><?= $c['sos_at'] ? ' · SOS' : '' ?><?= $c['escalated_at'] ? ' · Alarm' : '' ?></small>
        </span>
      </li>
    <?php endforeach; ?>
  </ul>
<?php endif; ?>
