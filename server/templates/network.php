<?php
use MomWatch\View as V;
use MomWatch\Config;
$roles = ['founder' => 'Gründer', 'moderator' => 'Moderator', 'member' => 'Mitglied'];
$isFounder = $myRole === 'founder';
$to = '/netzwerke/' . $n['id'];
$hidden = static fn(string $do, string $id = '') => '<input type="hidden" name="do" value="' . V::e($do) . '">' . ($id !== '' ? '<input type="hidden" name="id" value="' . V::e($id) . '">' : '');
?>
<p style="margin:8px 4px"><a href="<?= V::url('/netzwerke') ?>" class="small">‹ Netzwerke</a></p>
<h1><?= V::e($n['name']) ?></h1>
<p class="lead"><?= count($members) ?> <?= count($members) === 1 ? 'Person' : 'Personen' ?> · du bist <?= V::e($roles[$myRole] ?? $myRole) ?></p>

<?php if ($pairCode && $pairFor): ?>
  <section class="card warn" id="code">
    <p class="eyebrow">Für <?= V::e($pairFor['name']) ?>s Handy</p>
    <h2>Kopplungs-Code</h2>
    <div class="code" aria-label="Kopplungs-Code"><?php foreach (str_split($pairCode) as $d): ?><span><?= V::e($d) ?></span><?php endforeach; ?></div>
    <p style="text-align:center;margin:0 0 8px"><button class="btn quiet sm" type="button" onclick="navigator.clipboard.writeText('<?= V::e($pairCode) ?>').then(()=>{this.lastChild.textContent=' Kopiert'}).catch(()=>{})"><?= V::icon('copy', 18) ?><span> Code kopieren</span></button></p>
    <ol class="howto">
      <li>Auf <?= V::e($pairFor['name']) ?>s Handy <b><?= V::e(preg_replace('#^https?://#', '', Config::appUrl())) ?>/app</b> öffnen und die App installieren.</li>
      <li>App öffnen, den Code eingeben, „Koppeln“ tippen.</li>
      <li>Fragen nach Benachrichtigungen, Standort und Alarmen mit „Erlauben“ beantworten.</li>
    </ol>
    <p class="muted small" style="margin-bottom:10px"><b>Ohne App</b> (Tablet, Computer, iPhone): im Browser <b><?= V::e(preg_replace('#^https?://#', '', Config::appUrl())) ?>/einfach</b> öffnen und denselben Code eingeben. Dann gibt es dort die große, einfache Ansicht.</p>
    <p class="muted small">Gültig 30 Minuten und nur einmal. Server-Adresse in der App: <?= V::e(Config::appUrl()) ?></p>
  </section>
<?php endif; ?>

<?php if ($inviteLink): ?>
  <section class="card calm" id="einladen">
    <p class="eyebrow">Einladungs-Link · 7 Tage gültig</p>
    <div class="copy">
      <p class="mono" id="invite"><?= V::e($inviteLink) ?></p>
      <button class="btn sm" type="button" onclick="const u=document.getElementById('invite').textContent;(navigator.share?navigator.share({title:'Mom Watch',text:'Komm in unser Netzwerk „<?= V::e(addslashes($n['name'])) ?>“ – dann siehst du, wenn jemand unterwegs ist:',url:u}):navigator.clipboard.writeText(u)).then(()=>{this.lastChild.textContent=' Erledigt'}).catch(()=>{})"><?= V::icon('share', 18) ?><span> Teilen</span></button>
    </div>
    <p class="muted small">Per WhatsApp, SMS oder Mail schicken. Wer ihn öffnet, meldet sich mit dem SSO an (ein Konto wird bei Bedarf angelegt) und ist dabei.</p>
  </section>
<?php endif; ?>

<section class="card tight">
  <ul class="list">
    <?php foreach ($members as $m):
      $push = (bool) array_filter($m['devices'], static fn($d) => !empty($d['fcm_token']));
      $isMe = $m['id'] === $me['id'];
      $mama = $m['role'] === 'mama';
      $mayRemove = !$isMe && $m['net_role'] !== 'founder' && ($isFounder || ($canManage && $m['net_role'] === 'member')); ?>
      <li>
        <details class="member">
          <summary>
            <span class="avatar <?= $mama ? 'mama' : '' ?>"><?= V::initial($m['name']) ?></span>
            <span class="grow">
              <span class="t"><?= V::e($m['name']) ?><?= $isMe ? ' <span class="tag">du</span>' : '' ?><?= $m['net_role'] !== 'member' ? ' <span class="tag">' . V::e($roles[$m['net_role']]) . '</span>' : '' ?></span><br>
              <span class="s">
                <?php if ($mama): ?>
                  <?= $m['devices'] ? 'Fokus Mode · aktiv ' . V::e(V::ago((int) max(array_column($m['devices'], 'last_seen_at') ?: [0]))) : '<b style="color:var(--warn)">Handy noch nicht verbunden</b>' ?>
                <?php else: ?>
                  <?= $push ? 'Mom-Watch-App' : (!empty($m['webpush']) ? 'Web-App' : ($m['devices'] ? 'App ohne Push' : 'ntfy')) ?><?= $m['phone'] ? ' · ' . V::e($m['phone']) : '' ?>
                <?php endif; ?>
              </span>
            </span>
            <span class="chev"><?= V::icon('chevron') ?></span>
          </summary>
          <div class="member-body">
            <?php if ($m['phone'] && !$isMe): ?>
              <p><a class="btn quiet sm" href="<?= V::e(V::tel($m['phone'])) ?>"><?= V::icon('phone', 18) ?> Anrufen</a></p>
            <?php endif; ?>
            <?php if ($isMe): ?>
              <p><a class="btn quiet sm" href="<?= V::url('/handy') ?>">Mein Handy & Nummer <?= V::icon('chevron', 16) ?></a></p>
            <?php endif; ?>
            <?php if ($mama && $canManage): ?>
              <?= V::form($to, $me) ?><?= $hidden('edit', $m['id']) ?>
                <label>Name <input name="name" value="<?= V::e($m['name']) ?>"></label>
                <label>Telefonnummer <input name="phone" type="tel" value="<?= V::e($m['phone']) ?>" placeholder="+43 …"></label>
                <div class="form-actions"><button class="btn sm">Speichern</button></div>
              </form>
            <?php endif; ?>
            <div class="stack" style="grid-template-columns:1fr 1fr">
              <?php if ($mama && $canManage): ?>
                <?= V::form($to, $me) ?><?= $hidden('pair', $m['id']) ?><button class="btn quiet sm block"><?= $m['devices'] ? 'Weiteres Handy' : 'Code fürs Handy' ?></button></form>
              <?php elseif ($isFounder && !$isMe && !$mama): ?>
                <?= V::form($to, $me) ?><?= $hidden('role', $m['id']) ?><input type="hidden" name="role" value="<?= $m['net_role'] === 'moderator' ? 'member' : 'moderator' ?>"><button class="btn quiet sm block"><?= $m['net_role'] === 'moderator' ? 'Moderator entziehen' : 'Zum Moderator' ?></button></form>
              <?php endif; ?>
              <?php if ($mayRemove): ?>
                <?= V::form($to, $me, ' onsubmit="return confirm(\'' . V::e(addslashes($m['name'])) . ' aus dem Netzwerk entfernen?\')"') ?><?= $hidden('remove', $m['id']) ?><button class="btn quiet sm block" style="color:var(--danger)">Entfernen</button></form>
              <?php endif; ?>
            </div>
            <?php if ($mama && $canManage) foreach ($m['devices'] as $d): ?>
              <div class="note"><?= V::icon('smartphone', 18) ?><span class="grow"><?= V::e($d['label'] ?: 'Handy') ?> · aktiv <?= V::e(V::ago((int) $d['last_seen_at'])) ?></span>
                <?= V::form($to, $me, ' onsubmit="return confirm(\'Handy entkoppeln?\')"') ?><?= $hidden('unpair', $d['id']) ?><button class="linkbtn">entkoppeln</button></form></div>
            <?php endforeach; ?>
          </div>
        </details>
      </li>
    <?php endforeach; ?>
  </ul>
</section>

<?php if ($canManage): ?>
  <?php if (!$inviteLink): ?>
    <h3 id="einladen">Jemanden einladen</h3>
    <section class="card">
      <p style="margin-top:0">Du bekommst einen Link zum Teilen. Er gilt 7 Tage und für beliebig viele Personen.</p>
      <?= V::form($to, $me) ?><?= $hidden('invite') ?><button class="btn block"><?= V::icon('link', 18) ?> Einladungs-Link erstellen</button></form>
      <?= V::form($to, $me) ?><?= $hidden('invite_email') ?>
        <label class="muted small" style="display:block;margin-top:14px">Oder per E-Mail-Adresse: Die Einladung erscheint direkt in der App, sobald sich die Person mit dieser Adresse anmeldet (auch nach der Registrierung).
          <input type="email" name="email" required autocomplete="off" placeholder="name@beispiel.at" style="margin-top:6px"></label>
        <button class="btn quiet block" style="margin-top:8px"><?= V::icon('mail', 18) ?> Per E-Mail einladen</button>
      </form>
      <?php if ($invites): ?>
        <?= V::form($to, $me) ?><?= $hidden('revoke') ?><p class="muted small"><?= $invites ?> offene<?= $invites === 1 ? 'r' : '' ?> Link<?= $invites === 1 ? '' : 's' ?> · <button class="linkbtn">alle ungültig machen</button></p></form>
      <?php endif; ?>
    </section>
  <?php endif; ?>

  <h3 id="mama-neu">Jemanden ohne eigenes Konto dazunehmen</h3>
  <section class="card">
    <p class="muted small" style="margin-top:0">Für Mama, Oma, Opa …: Sie bekommen die einfache App mit großen Knöpfen und koppeln ihr Handy mit einem Code.</p>
    <?= V::form($to, $me) ?><?= $hidden('add_mama') ?>
      <label>Name <span class="hint">So steht es in den Meldungen: „Mama ist einkaufen“.</span><input name="name" value="Mama" required></label>
      <label>Telefonnummer <span class="hint">Für den „Anrufen“-Knopf im Alarm.</span><input name="phone" type="tel" placeholder="+43 …"></label>
      <div class="form-actions"><button class="btn quiet block">Anlegen und Code zeigen</button></div>
    </form>
  </section>
<?php endif; ?>

<?php if ($isFounder): ?>
  <details class="more">
    <summary>Netzwerk umbenennen oder löschen</summary>
    <?= V::form($to, $me) ?><?= $hidden('rename') ?>
      <label>Name <input name="name" value="<?= V::e($n['name']) ?>" maxlength="80"></label>
      <div class="form-actions"><button class="btn sm">Speichern</button></div>
    </form>
    <?= V::form($to, $me, ' onsubmit="return confirm(\'Netzwerk „' . V::e(addslashes($n['name'])) . '“ für alle löschen?\')"') ?><?= $hidden('delete') ?>
      <button class="btn quiet sm" style="color:var(--danger)">Netzwerk löschen</button>
    </form>
  </details>
<?php else: ?>
  <?= V::form($to, $me, ' onsubmit="return confirm(\'Netzwerk verlassen?\')"') ?><?= $hidden('leave') ?>
    <p style="text-align:center"><button class="linkbtn" style="color:var(--danger)">Netzwerk verlassen</button></p>
  </form>
<?php endif; ?>
