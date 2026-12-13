<?php
use MomWatch\View as V;
use MomWatch\Logic as L;
$tz = new DateTimeZone('Europe/Vienna');
$fmt = static fn(int $t) => (new DateTimeImmutable('@' . $t))->setTimezone($tz)->format('Y-m-d\TH:i');
$round = (int) (ceil(time() / 900) * 900);
?>
<h1>Ich bin unterwegs</h1>
<p class="lead">Dein Netzwerk bekommt eine Meldung und bestätigt. 15 Minuten vor Ende erinnern wir dich.</p>
<?php if ($error): ?><div class="toast" style="background:var(--warn-soft);color:var(--warn)"><?= V::icon('alert') ?><span>Bitte eine Rückkehrzeit nach dem Start wählen.</span></div><?php endif; ?>

<?= V::form('/unterwegs', $me, ' data-e2e-trip') ?><input type="hidden" name="secret" value="">
<section class="card">
  <h2>Was?</h2>
  <div class="acts">
    <?php $i = 0; foreach (L::ACTIVITIES as $key => [$lab, $emo]): ?>
      <label class="pick"><input type="radio" name="activity" value="<?= V::e($key) ?>"<?= $i++ === 0 ? ' checked' : '' ?>><span><b><?= $emo ?></b><?= V::e($lab) ?></span></label>
    <?php endforeach; ?>
    <?php foreach ($mine ?? [] as $a): ?>
      <label class="pick"><input type="radio" name="activity" value="eigen:<?= V::e($a['label']) ?>"><span><b><?= V::e($a['emoji']) ?></b><?= V::e($a['label']) ?></span></label>
    <?php endforeach; ?>
    <label class="pick"><input type="radio" name="activity" value="eigen" onchange="document.getElementById('own').hidden=false"><span><b>＋</b>Eigenes …</span></label>
  </div>
  <div id="own" hidden>
    <label>Was machst du? <span class="hint">z. B. Ruhe, Auszeit, Schlafen – wird für nächstes Mal gemerkt</span><input name="activity_label" maxlength="40" placeholder="z. B. Auszeit"></label>
    <div class="acts" role="radiogroup" aria-label="Symbol">
      <?php foreach (['😌', '🧘', '😴', '🏠', '🎣', '🏥', '🎉', '🎭', '🎶', '🃏', '🧶', '⛺', '📍'] as $k => $e): ?>
        <label class="pick"><input type="radio" name="activity_emoji" value="<?= $e ?>"<?= $k === 0 ? ' checked' : '' ?>><span><b><?= $e ?></b></span></label>
      <?php endforeach; ?>
    </div>
  </div>
  <script>document.querySelectorAll('[name=activity]').forEach(function(r){r.addEventListener('change',function(){document.getElementById('own').hidden=r.value!=='eigen'||!r.checked})})</script>
  <label>Titel <span class="hint">optional, z. B. „Hochschwab über die Häuselalm“</span><input name="title" maxlength="80"></label>
  <label>Link zur Tour <span class="hint">optional, z. B. Komoot, Outdooractive, Google Maps · 🔒 nur dein Netzwerk kann ihn lesen</span><input name="link" type="url" inputmode="url" placeholder="https://…" maxlength="500"></label>
</section>

<section class="card">
  <h2>Wann?</h2>
  <div class="btn-row" role="radiogroup">
    <label class="pick"><input type="radio" name="when" value="now" checked onchange="document.getElementById('later').hidden=true"><span>Jetzt los</span></label>
    <label class="pick"><input type="radio" name="when" value="later" onchange="document.getElementById('later').hidden=false"><span>Später</span></label>
  </div>
  <label id="later" hidden>Start <input type="datetime-local" name="starts_at" value="<?= $fmt($round + 3600) ?>"></label>
  <label>Zurück spätestens <input type="datetime-local" name="until" id="until" value="<?= $fmt($round + 2 * 3600) ?>" required></label>
  <div class="btn-row three" style="margin-top:8px">
    <?php foreach ([1 => '1 Std', 3 => '3 Std', 6 => '6 Std'] as $h => $lab): ?>
      <button type="button" class="btn quiet sm" onclick="mwDur(<?= $h * 60 ?>)">+<?= $lab ?></button>
    <?php endforeach; ?>
  </div>
  <label>Oder Dauer selbst einstellen <span class="hint">Stunden:Minuten, z. B. 0:45 oder 4:30</span>
    <input type="time" id="dur" step="300" onchange="var v=this.value.split(':');if(v.length===2)mwDur(+v[0]*60+ +v[1])"></label>
  <script>function mwDur(m){if(!m)return;var s=document.querySelector('[name=when]:checked').value==='later'?new Date(document.querySelector('[name=starts_at]').value):new Date();s.setMinutes(s.getMinutes()+m);var p=function(n){return String(n).padStart(2,'0')};document.getElementById('until').value=s.getFullYear()+'-'+p(s.getMonth()+1)+'-'+p(s.getDate())+'T'+p(s.getHours())+':'+p(s.getMinutes())}</script>
</section>

<section class="card">
  <h2>Wer soll es wissen?</h2>
  <div class="stack nets" style="grid-template-columns:1fr">
    <?php foreach ($networks as $n): ?>
      <label class="pick"><input type="checkbox" name="networks[]" value="<?= V::e($n['id']) ?>" checked><span><?= V::icon('users', 18) ?> <?= V::e($n['name']) ?> <small class="muted" style="font-weight:500">· <?= $k = (int) $n['size'] - 1 ?> <?= $k === 1 ? 'Person' : 'Personen' ?></small></span></label>
    <?php endforeach; ?>
  </div>
  <label>Notiz <span class="hint">optional – Route, Begleitung, Auto-Kennzeichen …</span><textarea name="note" rows="2" maxlength="300" style="font:inherit"></textarea></label>
</section>

<button class="btn xl block"><?= V::icon('send', 22) ?> Melden</button>
</form>
