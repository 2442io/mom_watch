<?php
use MomWatch\View as V;
use MomWatch\Daily;
$open = $mine['open'] ?? null;
$last = $mine['last'] ?? null;
$names = ['ok' => 'Gut', 'problem' => 'Problem', 'alarm' => 'Alarm', 'missed' => 'nicht gemeldet', 'open' => 'offen'];
$icon = ['ok' => '🟢', 'problem' => '🟡', 'alarm' => '🔴', 'missed' => '⚪', 'open' => '⏳', 'later' => '◦'];
$others = array_values(array_filter($board, static fn($p) => !$p['me']));
?>
<h1>Täglicher Check-in</h1>
<p class="lead"><?= $open ? 'Wie geht es dir? Tippe auf deine Farbe.' : 'Du kannst dich jederzeit melden – Grün, Gelb oder Rot.' ?></p>

<section class="card <?= $open ? 'warn' : '' ?>">
  <?php if ($open): ?>
    <p class="eyebrow">Fällig seit <?= V::time($open['due_at']) ?></p>
  <?php elseif (!empty($mine['next'])): ?>
    <p class="muted small">Nächster Check-in: <?= V::e(V::day((int) $mine['next'])) ?> <?= V::time($mine['next']) ?><?= $last ? ' · zuletzt ' . $icon[$last['status']] . ' ' . V::time($last['answered_at'] ?? $last['due_at']) : '' ?></p>
  <?php endif; ?>
  <div class="daily-codes">
    <?= V::form('/taeglich', $me) ?><input type="hidden" name="do" value="answer"><input type="hidden" name="code" value="ok">
      <button class="btn xl block" style="background:#12A06E;color:#fff">🟢 Gut – alles ok</button></form>
    <details class="daily-problem">
      <summary class="btn xl block" style="background:#E0A800;color:#3B2A00">🟡 Problem</summary>
      <?= V::form('/taeglich', $me) ?><input type="hidden" name="do" value="answer"><input type="hidden" name="code" value="problem">
        <p><strong>Was ist los?</strong> <span class="muted small">Freiwillig.</span></p>
        <div class="chips">
          <?php foreach (Daily::PROBLEMS as $pr): ?><label class="chip"><input type="checkbox" name="chips[]" value="<?= V::e($pr) ?>"> <?= V::e($pr) ?></label><?php endforeach; ?>
        </div>
        <input name="note" maxlength="150" placeholder="Eigene Nachricht …" style="margin-top:10px">
        <button class="btn block" style="margin-top:10px;background:#E0A800;color:#3B2A00">Problem melden</button>
      </form>
    </details>
    <?= V::form('/taeglich', $me, ' onsubmit="return confirm(\'Wirklich ALARM an dein ganzes Netzwerk schicken?\')"') ?><input type="hidden" name="do" value="answer"><input type="hidden" name="code" value="alarm">
      <button class="btn xl block danger">🔴 Alarm – ich brauche Hilfe</button></form>
  </div>
</section>

<?php if ($others): ?>
  <h3>Dein Netzwerk heute</h3>
  <?php foreach ($others as $p): $l = $p['latest']; $needs = $l && !$l['handled_by'] && ($l['status'] === 'problem' || ($l['status'] === 'open' && $l['missed'])); ?>
    <section class="card <?= $l && $l['status'] === 'alarm' ? 'alarm' : ($needs ? 'warn' : '') ?>">
      <div class="hero">
        <div class="badge-ic" style="font-size:24px"><?= $icon[$l['status'] ?? 'later'] ?? '◦' ?></div>
        <div class="grow">
          <h2 style="margin:0"><?= V::e($p['name']) ?><?= $l ? ': ' . V::e($names[$l['status']] ?? $l['status']) : '' ?></h2>
          <p class="muted small">
            <?php if ($l): ?><?= $l['status'] === 'open' ? 'fällig ' . V::time($l['due_at']) : V::time($l['answered_at']) ?><?= $l['note'] ? ' · „' . V::e($l['note']) . '“' : '' ?><?= $l['handled_by'] ? ' · ' . V::e($l['handled_by']) . ' kümmert sich' : '' ?>
            <?php else: ?>heute noch kein Check-in<?php endif; ?>
            <?= $p['paused'] ? ' · pausiert' : ($p['next'] ? ' · nächster ' . V::time($p['next']) : '') ?>
          </p>
          <p style="margin:6px 0 0;letter-spacing:4px"><?php foreach ($p['week'] as $d): ?><span title="<?= V::e($d['day']) ?>"><?= $d['codes'] ? implode('', array_map(static fn($c) => $icon[$c] ?? '◦', $d['codes'])) : '◦' ?></span> <?php endforeach; ?></p>
        </div>
      </div>
      <?php if ($needs || ($l && $l['status'] === 'alarm' && !$l['handled_by'])): ?>
        <div class="btn-row">
          <?php if ($p['phone'] !== ''): ?><a class="btn block" href="<?= V::e(V::tel($p['phone'])) ?>">📞 Anrufen</a><?php endif; ?>
          <?= V::form('/taeglich', $me) ?><input type="hidden" name="do" value="care"><input type="hidden" name="slot" value="<?= V::e($l['id']) ?>"><button class="btn quiet block">Ich kümmere mich</button></form>
        </div>
      <?php endif; ?>
    </section>
  <?php endforeach; ?>
<?php endif; ?>
<p class="muted small">Zeiten und Netzwerke stellst du in der App ein: Netzwerke › Täglicher Check-in.</p>
