<?php use MomWatch\View as V; use MomWatch\Logic; use MomWatch\Simple; use MomWatch\Daily;
$h = (int) (new \DateTimeImmutable('now', new \DateTimeZone('Europe/Vienna')))->format('G');
$hello = $h < 11 ? 'Guten Morgen' : ($h < 18 ? 'Guten Tag' : 'Guten Abend');
$first = explode(' ', trim((string) $who['name']))[0] ?: (string) $who['name'];
$form = static fn(string $do, string $extra = '') => '<form method="post" action="' . V::url('/einfach/tun') . '"' . $extra . '><input type="hidden" name="csrf" value="' . V::e($csrf) . '"><input type="hidden" name="do" value="' . V::e($do) . '">';
$back = '<a class="sx-back" href="' . V::url('/einfach') . '">' . V::icon('chevron', 22) . '<span>Zurück</span></a>';
?>
<?php if ($step === 'weg'): ?>
  <?= $back ?>
  <h1 class="sx-title">Wohin gehst du?</h1>
  <div class="sx-acts">
    <?php foreach (Simple::ACTIVITIES as $k): $a = Logic::activity($k); ?>
      <a class="sx-act" href="<?= V::url('/einfach?s=dauer&a=' . $k) ?>"><span class="sx-emoji" aria-hidden="true"><?= $a['emoji'] ?></span><span><?= V::e($a['label']) ?></span></a>
    <?php endforeach; ?>
  </div>

<?php elseif ($step === 'dauer'): $a = Logic::activity($act); ?>
  <a class="sx-back" href="<?= V::url('/einfach?s=weg') ?>"><?= V::icon('chevron', 22) ?><span>Zurück</span></a>
  <h1 class="sx-title"><span aria-hidden="true"><?= $a['emoji'] ?></span> <?= V::e($a['label']) ?></h1>
  <p class="sx-lead">Wie lange bist du ungefähr weg?</p>
  <div class="sx-stack">
    <?php foreach (Simple::DURATIONS as $min => $label): ?>
      <?= $form('weg') ?><input type="hidden" name="activity" value="<?= V::e($act) ?>"><input type="hidden" name="minutes" value="<?= (int) $min ?>">
        <button class="btn sx-big block"><?= V::e($label) ?> <span class="sx-sub">bis <?= V::time(time() + $min * 60) ?></span></button></form>
    <?php endforeach; ?>
  </div>

<?php elseif ($step === 'gelb'): ?>
  <?= $back ?>
  <h1 class="sx-title">Was ist los?</h1>
  <p class="sx-lead">Deine Familie bekommt Bescheid und meldet sich.</p>
  <div class="sx-stack">
    <?php foreach (Daily::PROBLEMS as $p): ?>
      <?= $form('gelb') ?><input type="hidden" name="note" value="<?= V::e($p) ?>"><button class="btn sx-big sx-yellow block"><?= V::e($p) ?></button></form>
    <?php endforeach; ?>
    <?= $form('gelb') ?><button class="btn quiet sx-big block">Ohne Grund melden</button></form>
  </div>

<?php elseif ($step === 'sos'): ?>
  <?= $back ?>
  <section class="card alarm sx-card sx-center">
    <div class="sx-sos-ic" aria-hidden="true"><?= V::icon('alert', 44) ?></div>
    <h1 class="sx-title">Notruf senden?</h1>
    <p>Alle in deiner Familie werden sofort laut alarmiert.</p>
    <?= $form('sos') ?><button class="btn sx-big sx-red block">Ja, Notruf senden</button></form>
    <a class="btn quiet sx-big block" href="<?= V::url('/einfach') ?>">Nein, doch nicht</a>
  </section>
  <p class="muted sx-center">Bei Lebensgefahr: Rettung <a href="tel:144"><b>144</b></a> · Notruf <a href="tel:112"><b>112</b></a></p>

<?php else: ?>
  <h1 class="sx-hello"><?= V::e($hello) ?>, <?= V::e($first) ?>!</h1>

  <?php if ($trip): $a = Logic::actOf($trip); $st = $trip['status']; ?>
    <?php if ($st === 'sos'): ?>
      <section class="card alarm sx-card">
        <h2 class="sx-h"><?= V::icon('alert', 28) ?> Notruf ist gesendet</h2>
        <p>Deine Familie ist alarmiert.<?php if (!empty($trip['handled_by_name'])): ?> <b><?= V::e($trip['handled_by_name']) ?></b> kümmert sich.<?php endif; ?></p>
        <?= $form('zurueck') ?><button class="btn sx-big block">Alles wieder gut</button></form>
      </section>
    <?php else: $late = $st !== 'active'; ?>
      <section class="card <?= $late ? 'warn' : 'calm' ?> sx-card">
        <p class="sx-trip"><span class="sx-emoji" aria-hidden="true"><?= $a['emoji'] ?></span><span><b><?= V::e($a['label']) ?></b><br>
          <?= $late ? 'Du wolltest um ' . V::time((int) $trip['deadline']) . ' zurück sein.' : 'Zurück bis ' . V::time((int) $trip['deadline']) . ' Uhr' ?></span></p>
        <?php if (!$late && !empty($trip['acks'])): ?><p class="sx-ack"><?= V::icon('check', 20) ?> Gesehen von <?= V::e(implode(', ', array_column($trip['acks'], 'name'))) ?></p><?php endif; ?>
        <?php if ($late): ?><p class="sx-ack">Deine Familie wartet auf deine Meldung.</p><?php endif; ?>
        <?= $form('zurueck') ?><button class="btn sx-big block"><?= V::icon('home', 26) ?> <?= V::e(Logic::finishLabel($trip)) ?></button></form>
        <?= $form('laenger') ?><button class="btn quiet sx-big block"><?= V::icon('clock', 24) ?> Noch ½ Stunde länger</button></form>
        <?php $txt = Logic::shareText($trip, (string) $trip['member_id']); ?>
        <a class="btn quiet sx-big block" href="https://wa.me/?text=<?= rawurlencode($txt) ?>" target="_blank" rel="noopener" data-share="<?= V::e($txt) ?>"><?= V::icon('share', 24) ?> Teilen</a>
      </section>
    <?php endif; ?>
  <?php else: ?>
    <a class="btn sx-big sx-go block" href="<?= V::url('/einfach?s=weg') ?>"><?= V::icon('run', 28) ?> Ich gehe weg</a>
  <?php endif; ?>

  <?php if ($daily): $open = $daily['open']; $last = $daily['last']; ?>
    <section class="card sx-card<?= $open ? ' sx-ask' : '' ?>">
      <?php if ($open): ?>
        <h2 class="sx-h">Wie geht es dir?</h2>
        <p class="muted">Tägliche Meldung für <?= V::time((int) $open['due_at']) ?> Uhr</p>
      <?php else: ?>
        <h2 class="sx-h"><?= V::icon('check-circle', 26) ?> <?= $last && $last['answered_at'] ? 'Gemeldet um ' . V::time((int) $last['answered_at']) . ' Uhr' : 'Tägliche Meldung' ?></h2>
        <?php if (!empty($daily['next'])): ?><p class="muted">Nächste Meldung: <?= V::e(date('Ymd', (int) $daily['next']) === date('Ymd') ? 'heute' : V::day((int) $daily['next'])) ?><?= date('Ymd', (int) $daily['next']) === date('Ymd') ? ' um ' . V::time((int) $daily['next']) . ' Uhr' : '' ?></p><?php endif; ?>
      <?php endif; ?>
      <?php if (!$open): ?><details class="sx-again"><summary>Nochmal melden</summary><?php endif; ?>
      <div class="sx-lights<?= $open ? '' : ' small' ?>">
        <?= $form('gut') ?><button class="sx-light g"><span class="dot" aria-hidden="true"></span>Mir geht's gut</button></form>
        <a class="sx-light y" href="<?= V::url('/einfach?s=gelb') ?>"><span class="dot" aria-hidden="true"></span>Nicht so gut</a>
        <a class="sx-light r" href="<?= V::url('/einfach?s=sos') ?>"><span class="dot" aria-hidden="true"></span>Ich brauche Hilfe</a>
      </div>
      <?php if (!$open): ?></details><?php endif; ?>
    </section>
  <?php endif; ?>

  <?php if ($peers): ?>
    <h3>Anrufen</h3>
    <div class="sx-calls">
      <?php foreach (array_slice($peers, 0, 6) as $p): ?>
        <a class="sx-call" href="<?= V::e(V::tel($p['phone'])) ?>"><span class="me" aria-hidden="true"><?= V::initial($p['name']) ?></span><span><?= V::e($p['name']) ?></span><?= V::icon('phone', 24) ?></a>
      <?php endforeach; ?>
    </div>
  <?php endif; ?>

  <?php if (!$trip || $trip['status'] !== 'sos'): ?>
    <a class="btn sx-big sx-red block sx-sos" href="<?= V::url('/einfach?s=sos') ?>"><?= V::icon('alert', 28) ?> Notruf</a>
  <?php endif; ?>

  <details class="sx-more">
    <summary>Für diesen Browser</summary>
    <p class="muted small">Die Seite aktualisiert sich jede Minute von selbst. Tipp: als Lesezeichen oder auf dem Startbildschirm ablegen.</p>
    <?= $form('abmelden', ' onsubmit="return confirm(\'Diesen Browser wirklich abmelden?\')"') ?><button class="btn quiet sm">In diesem Browser abmelden</button></form>
  </details>
<?php endif; ?>
