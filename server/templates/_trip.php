<?php
/** Karte einer Unterwegs-Meldung. Erwartet $c, $me, optional $detail (Detailseite). */
use MomWatch\View as V;
use MomWatch\Logic as L;
$detail ??= false;
$now = time();
$a = L::actOf($c);
$label = L::label($c);
$own = $c['member_id'] === $me['id'];
$ctl = \MomWatch\Checkins::canControl($c, $me); // eigene Tour oder mit dabei
$who = $own ? 'Du' : $c['traveler_name'];
if (!empty($c['companions'])) $who .= ' + ' . implode(', ', array_map(static fn($x) => $x['id'] === $me['id'] ? 'du' : $x['name'], $c['companions']));
$planned = (int) $c['started_at'] > $now;
$left = intdiv((int) $c['deadline'] - $now, 60);
$total = max(1, (int) $c['deadline'] - (int) $c['started_at']);
$pct = $planned ? 0 : min(100, max(3, (int) round(($now - (int) $c['started_at']) * 100 / $total)));
$acked = (bool) $c['acks'];
$iAcked = in_array($me['id'], array_column($c['acks'], 'member_id'), true);
$isAlarm = in_array($c['status'], L::ALARM, true);
$map = L::mapsUrl($c);
$escAt = (int) $c['deadline'] + L::ESCALATE_AFTER_MIN * 60;
$cls = match ($c['status']) { 'sos', 'escalated' => 'alarm', 'due' => 'warn', default => '' };
[$eyebrow, $headline] = match ($c['status']) {
    'sos' => ['Notruf', $own ? 'Notruf ist ausgelöst' : $who . ' braucht Hilfe'],
    'escalated' => ['Alarm', $own ? 'Dein Netzwerk ist alarmiert' : 'Keine Rückmeldung von ' . $who],
    'due' => ['Zeit abgelaufen', $own ? (L::roundTrip($c) ? 'Bist du zurück?' : 'Bist du angekommen?') : $who . ' – Zeit ist um'],
    default => [$label, $planned ? ($own ? 'Geplant' : $who . ' plant') : ($own && empty($c['companions']) ? 'Du bist unterwegs' : $who . (empty($c['companions']) ? ' ist' : ' sind') . ' unterwegs')],
};
$cardUrl = '/m/' . $c['id'];
// Teilen-Knopf: WhatsApp-Link ohne JavaScript, mit JavaScript das Teilen-Menü des Handys (Signal, SMS …)
$share = '<a class="btn ' . ($isAlarm ? 'outline' : 'quiet') . '" href="https://wa.me/?text=' . rawurlencode(L::shareText($c, $me['id'])) . '" target="_blank" rel="noopener" data-share="' . V::e(L::shareText($c, $me['id'])) . '">' . V::icon('share') . ' Teilen</a>';
?>
<section class="card <?= $cls ?>">
  <a class="hero" href="<?= V::url($cardUrl) ?>" style="color:inherit;text-decoration:none">
    <div class="badge-ic"><?= $isAlarm && $c['status'] !== 'due' ? V::icon('alert', 28) : $a['emoji'] ?></div>
    <div class="grow">
      <p class="eyebrow"><?= V::e($eyebrow) ?></p>
      <h2><?= V::e($headline) ?></h2>
    </div>
  </a>

  <?php if ($c['status'] === 'sos'): ?>
    <p><b><?= V::e($c['sos_reason'] ?: 'Notruf ausgelöst') ?></b> · um <?= V::time((int) $c['sos_at']) ?></p>
  <?php elseif ($c['status'] === 'escalated'): ?>
    <p><?= V::e($label) ?> · sollte um <b><?= V::time((int) $c['deadline']) ?></b> zurück sein.</p>
  <?php elseif ($c['status'] === 'due'): ?>
    <p><?= V::e($label) ?> · war bis <?= V::time((int) $c['deadline']) ?> geplant.</p>
    <p class="chip" style="margin-top:8px"><?= V::icon('clock', 16) ?> Alarm ans Netzwerk in <b data-countdown="<?= $escAt ?>"><?= max(0, intdiv($escAt - $now, 60)) ?> Min.</b></p>
  <?php else: ?>
    <div class="bar" role="progressbar" aria-valuenow="<?= $pct ?>" aria-valuemin="0" aria-valuemax="100"><i style="width:<?= $pct ?>%"></i></div>
    <p class="muted small"><?= V::e(L::window($c)) ?><?= !$planned && $left >= 0 ? " · noch $left Min." : '' ?><?= (int) $c['extensions'] > 0 ? ' · ' . (int) $c['extensions'] . '× verlängert' : '' ?></p>
  <?php endif; ?>

  <?php if (!empty($c['note']) && $detail): ?><p><?= V::e($c['note']) ?></p><?php endif; ?>
  <?php if ($c['handled_by_name']): ?><p class="chip" style="margin-top:10px"><?= V::icon('run', 16) ?> <?= V::e($c['handled_by_name']) ?> kümmert sich</p><?php endif; ?>

  <div class="stack">
    <?php if ($ctl && !$acked && $c['status'] === 'active' && !$planned): $nAt = L::nudgeAt($c, \MomWatch\Checkins::lastNudge($c['id'])); ?>
      <div class="card" style="background:var(--warn-soft, #FFF3E0);padding:12px 14px;margin:0">
        <p style="margin:0 0 8px"><b>Noch hat niemand bestätigt.</b></p>
        <?= V::form($cardUrl, $me) ?><input type="hidden" name="do" value="nudge">
          <button class="btn block" style="background:#C2410C;color:#fff"<?= $nAt > $now ? ' disabled' : '' ?>><?= V::icon('bell', 18) ?> <?= $nAt > $now ? 'Nochmal erinnern ab ' . V::time($nAt) : 'Nochmal erinnern' ?></button>
        </form>
        <p class="muted small" style="margin:6px 0 0">Alle, die noch nicht bestätigt haben, bekommen eine Meldung mit Ton.</p>
      </div>
    <?php endif; ?>
    <?php if ($ctl): ?>
      <?= V::form($cardUrl, $me) ?><input type="hidden" name="do" value="finish"><button class="btn xl block"><?= V::icon('home', 22) ?> <?= $isAlarm ? (L::roundTrip($c) ? 'Alles gut – ich bin zurück' : 'Alles gut – ich bin angekommen') : L::finishLabel($c) ?></button></form>
      <details class="more" style="margin-top:4px"<?= $c['status'] === 'due' && $detail ? ' open' : '' ?>>
        <summary>Verlängern</summary>
        <?= V::form($cardUrl, $me) ?><input type="hidden" name="do" value="extend">
          <div class="btn-row three" role="radiogroup">
            <?php foreach ([30 => '+30 Min', 60 => '+1 Std', 120 => '+2 Std'] as $min => $lab): ?>
              <label class="pick"><input type="radio" name="minutes" value="<?= $min ?>"<?= $min === 30 ? ' checked' : '' ?>><span><?= $lab ?></span></label>
            <?php endforeach; ?>
          </div>
          <label class="pick" style="margin-top:8px;display:flex;align-items:center;gap:10px"><input type="radio" name="minutes" value="until"><span>Bis Uhrzeit</span>
            <input type="time" name="until" step="300" value="<?= V::time((int) $c['deadline'] + 3600) ?>" onfocus="this.form.querySelector('input[value=until]').checked=true" style="flex:1"></label>
          <label>Grund <span class="hint">Sieht dein Netzwerk, z. B. „Hütte, Pause“.</span><input name="reason" required maxlength="200"></label>
          <div class="form-actions"><button class="btn block">Verlängern</button></div>
        </form>
      </details>
      <details class="more">
        <summary>Abbrechen</summary>
        <?= V::form($cardUrl, $me) ?><input type="hidden" name="do" value="cancel">
          <label>Grund <span class="hint">z. B. „Wetter“, „doch nicht gefahren“.</span><input name="reason" required maxlength="200"></label>
          <div class="form-actions"><button class="btn quiet block">Meldung abbrechen</button></div>
        </form>
      </details>
      <div class="btn-row"><?= $share ?></div>
    <?php else: ?>
      <?php if ($isAlarm && !$c['handled_by']): ?>
        <?= V::form('/c/' . $c['id'] . '/care', $me) ?><input type="hidden" name="back" value="<?= $detail ? 'm' : '' ?>"><button class="btn danger xl block"><?= V::icon('run', 22) ?> Ich kümmere mich</button></form>
      <?php elseif (!$iAcked && !$acked): ?>
        <?= V::form('/c/' . $c['id'] . '/ack', $me) ?><input type="hidden" name="back" value="<?= $detail ? 'm' : '' ?>"><button class="btn xl block"><?= V::icon('check', 22) ?> Gesehen</button></form>
      <?php endif; ?>
      <div class="btn-row">
        <?php if ($c['traveler_phone']): ?><a class="btn <?= $isAlarm ? 'outline' : 'quiet' ?>" href="<?= V::e(V::tel($c['traveler_phone'])) ?>"><?= V::icon('phone') ?> Anrufen</a><?php endif; ?>
        <?php if ($map): ?><a class="btn <?= $isAlarm ? 'outline' : 'quiet' ?>" href="<?= V::url($cardUrl) ?>#karte"><?= V::icon('map') ?> Karte <small style="font-weight:500;opacity:.75"><?= V::time((int) $c['loc_at']) ?></small></a><?php endif; ?>
        <?php if (!empty($c['link'])): ?><a class="btn <?= $isAlarm ? 'outline' : 'quiet' ?>" href="<?= V::e($c['link']) ?>" target="_blank" rel="noopener" data-tour><?= V::icon('link') ?> Tour</a><?php endif; ?>
        <?php if (!empty($c['secret'])): ?><span data-secret="<?= V::e($c['secret']) ?>" data-map="<?= V::url($cardUrl) ?>#karte" data-btn="btn <?= $isAlarm ? 'outline' : 'quiet' ?>" style="display:contents"></span><?php endif; ?>
        <?= $share ?>
      </div>
      <?php if ($isAlarm && $c['status'] !== 'due'): ?>
        <div class="btn-row three">
          <a class="sos-call" href="tel:144">144 Rettung</a>
          <a class="sos-call" href="tel:133">133 Polizei</a>
          <a class="sos-call" href="tel:112">112</a>
        </div>
      <?php endif; ?>
    <?php endif; ?>
  </div>

  <div class="chips">
    <?php if ($acked): ?>
      <span class="chip"><?= V::icon('check', 14) ?> <?= V::e(implode(', ', array_column($c['acks'], 'name'))) ?> <?= count($c['acks']) > 1 ? 'haben' : 'hat' ?> gesehen</span>
    <?php elseif ($c['status'] === 'active'): ?>
      <span class="chip" style="color:var(--warn)"><?= V::icon('clock', 14) ?> Noch nicht gesehen</span>
    <?php endif; ?>
    <?php if ($own && !empty($c['link'])): ?><a class="chip" href="<?= V::e($c['link']) ?>" target="_blank" rel="noopener" data-tour style="color:inherit;text-decoration:none"><?= V::icon('link', 14) ?> Tour</a><?php endif; ?>
    <?php if ($own && !empty($c['secret'])): ?><span data-secret="<?= V::e($c['secret']) ?>" data-map="<?= V::url($cardUrl) ?>#karte" data-btn="chip" style="display:contents"></span><?php endif; ?>
    <?php $le = (int) ($c['loc_every'] ?? 0); ?>
    <span class="chip"><?= V::icon('map', 14) ?> <?= $le < 0 ? 'Standort nicht geteilt' : ($le === 0 ? 'Standort live' : "Standort alle $le Min.") ?></span>
    <?php foreach ($c['networks'] as $n): ?><span class="chip"><?= V::icon('users', 14) ?> <?= V::e($n['name']) ?></span><?php endforeach; ?>
    <?php if (isset($c['battery_end'])): $used = !empty($c['battery_charged']) || !isset($c['battery_start']) ? 0 : max(0, (int) $c['battery_start'] - (int) $c['battery_end']); ?>
      <span class="chip"<?= (int) $c['battery_end'] <= 20 ? ' style="color:var(--warn)"' : '' ?>>🔋 Akku <?= (int) $c['battery_end'] ?> %<?= $used ? ' (−' . $used . ')' : '' ?></span>
    <?php endif; ?>
    <?php if (!empty($c['steps'])): ?><span class="chip">👣 <?= number_format((int) $c['steps'], 0, ',', '.') ?> Schritte</span><?php endif; ?>
  </div>

  <?php if ($isAlarm && !$own): ?>
    <?= V::form('/c/' . $c['id'] . '/close', $me, ' onsubmit="return confirm(\'Geht es ' . V::e($who) . ' gut? Dann wird der Alarm für alle beendet.\')"') ?>
      <p style="margin-top:14px"><button class="linkbtn" style="color:inherit">Alles in Ordnung – Alarm beenden</button></p></form>
  <?php endif; ?>
</section>
