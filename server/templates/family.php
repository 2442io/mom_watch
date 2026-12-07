<?php
use MomWatch\View as V;
use MomWatch\Config;
$hasMama = (bool) array_filter($members, static fn($m) => $m['role'] === 'mama');
$link = Config::appUrl() . '/';
?>
<h1>Familie</h1>
<p class="lead">Wer Meldungen bekommt und wer auf Mamas Notruf-Kacheln steht.</p>

<?php if ($pairCode && $pairFor): ?>
  <section class="card warn" id="code">
    <p class="eyebrow">Für <?= V::e($pairFor['name']) ?>s Handy</p>
    <h2>Kopplungs-Code</h2>
    <div class="code" aria-label="Kopplungs-Code"><?php foreach (str_split($pairCode) as $d): ?><span><?= V::e($d) ?></span><?php endforeach; ?></div>
    <ol class="howto">
      <li>Auf <?= V::e($pairFor['name']) ?>s Handy <b><?= V::e(preg_replace('#^https?://#', '', Config::appUrl())) ?>/app</b> öffnen und die App installieren.</li>
      <li>App öffnen, den Code eingeben, „Koppeln“ tippen.</li>
      <li>Fragen nach Benachrichtigungen, Standort und Alarmen mit „Erlauben“ beantworten.</li>
    </ol>
    <p class="muted small">Gültig 30 Minuten und nur einmal. Server-Adresse in der App: <?= V::e(Config::appUrl()) ?></p>
  </section>
<?php endif; ?>

<section class="card tight">
  <ul class="list">
    <?php foreach ($members as $m):
      $push = (bool) array_filter($m['devices'], static fn($d) => !empty($d['fcm_token']));
      $isMe = $m['id'] === $me['id']; ?>
      <li <?= $m['role'] === 'mama' ? 'id="mama"' : '' ?>>
        <details class="member">
          <summary>
            <span class="avatar <?= $m['role'] === 'mama' ? 'mama' : '' ?>"><?= V::initial($m['name']) ?></span>
            <span class="grow">
              <span class="t"><?= V::e($m['name']) ?><?= $isMe ? ' <span class="tag">du</span>' : '' ?><?= $m['is_admin'] ? ' <span class="tag">Verwaltung</span>' : '' ?></span><br>
              <span class="s">
                <?php if ($m['role'] === 'mama'): ?>
                  <?= $m['devices'] ? 'Handy verbunden · aktiv ' . V::e(V::ago((int) ($m['last_seen_at'] ?? 0))) : '<b style="color:var(--warn)">Handy noch nicht verbunden</b>' ?>
                <?php else: ?>
                  <?= $push ? 'Mom-Watch-App' : ($m['devices'] ? 'App ohne Push' : 'ntfy') ?><?= $m['phone'] ? ' · ' . V::e($m['phone']) : ' · <span style="color:var(--warn)">keine Nummer</span>' ?>
                <?php endif; ?>
              </span>
            </span>
            <span class="chev"><?= V::icon('chevron') ?></span>
          </summary>
          <div class="member-body">
            <?php if ($me['is_admin'] || $isMe): ?>
              <?= V::form($isMe ? '/handy' : '/familie', $me) ?>
                <input type="hidden" name="do" value="<?= $isMe ? 'profile' : 'edit' ?>"><input type="hidden" name="id" value="<?= V::e($m['id']) ?>">
                <label>Name <input name="name" value="<?= V::e($m['name']) ?>"></label>
                <label>Telefonnummer <input name="phone" type="tel" value="<?= V::e($m['phone']) ?>" placeholder="+43 …"></label>
                <div class="form-actions"><button class="btn sm">Speichern</button></div>
              </form>
            <?php elseif ($m['phone']): ?>
              <p><a class="btn quiet sm" href="<?= V::e(V::tel($m['phone'])) ?>"><?= V::icon('phone', 18) ?> Anrufen</a></p>
            <?php endif; ?>
            <?php if ($me['is_admin']): ?>
              <div class="stack" style="grid-template-columns:1fr 1fr">
                <?php if ($m['role'] === 'mama'): ?>
                  <?= V::form('/familie', $me) ?><input type="hidden" name="do" value="pair"><input type="hidden" name="id" value="<?= V::e($m['id']) ?>"><button class="btn quiet sm block"><?= $m['devices'] ? 'Weiteres Handy' : 'Code fürs Handy' ?></button></form>
                <?php elseif (!$isMe): ?>
                  <?= V::form('/familie', $me) ?><input type="hidden" name="do" value="admin"><input type="hidden" name="id" value="<?= V::e($m['id']) ?>"><button class="btn quiet sm block"><?= $m['is_admin'] ? 'Verwaltung entziehen' : 'Zur Verwaltung' ?></button></form>
                <?php endif; ?>
                <?php if (!$isMe): ?>
                  <?= V::form('/familie', $me, ' onsubmit="return confirm(\'' . V::e($m['name']) . ' wirklich entfernen?\')"') ?><input type="hidden" name="do" value="delete"><input type="hidden" name="id" value="<?= V::e($m['id']) ?>"><button class="btn quiet sm block" style="color:var(--danger)">Entfernen</button></form>
                <?php endif; ?>
              </div>
              <?php foreach ($m['devices'] as $d): ?>
                <div class="note"><?= V::icon('smartphone', 18) ?><span class="grow"><?= V::e($d['label'] ?: 'Handy') ?> · aktiv <?= V::e(V::ago((int) $d['last_seen_at'])) ?></span>
                  <?= V::form('/familie', $me, ' onsubmit="return confirm(\'Handy entkoppeln?\')"') ?><input type="hidden" name="do" value="unpair"><input type="hidden" name="id" value="<?= V::e($d['id']) ?>"><button class="linkbtn">entkoppeln</button></form></div>
              <?php endforeach; ?>
            <?php endif; ?>
          </div>
        </details>
      </li>
    <?php endforeach; ?>
  </ul>
</section>

<?php if ($me['is_admin'] && !$hasMama): ?>
  <h3 id="mama-neu">Mama anlegen</h3>
  <section class="card">
    <p class="muted small" style="margin-top:0">Danach bekommst du einen Code für ihr Handy.</p>
    <?= V::form('/familie', $me) ?>
      <input type="hidden" name="do" value="add_mama">
      <label>Name <span class="hint">So steht es in den Meldungen: „Mama ist einkaufen“.</span><input name="name" value="Mama" required></label>
      <label>Telefonnummer <span class="hint">Für den „Anrufen“-Knopf im Alarm.</span><input name="phone" type="tel" placeholder="+43 …"></label>
      <div class="form-actions"><button class="btn block">Anlegen und Code zeigen</button></div>
    </form>
  </section>
<?php endif; ?>

<h3 id="einladen">Geschwister einladen</h3>
<section class="card">
  <p style="margin-top:0">Schick diesen Link. Wer eingeladen ist, meldet sich mit dem SSO an und richtet sein Handy selbst ein.</p>
  <div class="copy">
    <p class="mono" id="invite"><?= V::e($link) ?></p>
    <button class="btn quiet sm" type="button" onclick="const u=document.getElementById('invite').textContent;(navigator.share?navigator.share({title:'Mom Watch',text:'Hier siehst du, wenn Mama unterwegs ist, und bekommst im Notfall einen Alarm:',url:u}):navigator.clipboard.writeText(u)).then(()=>{this.lastChild.textContent=' Erledigt'}).catch(()=>{})"><?= V::icon('share', 18) ?><span> Teilen</span></button>
  </div>
  <p class="muted small">Wer sich anmelden darf, legst du im SSO fest (Zugang „nur eingeladene Personen“).</p>
</section>
