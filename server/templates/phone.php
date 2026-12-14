<?php
use MomWatch\View as V;
use MomWatch\Config;
use MomWatch\App;
$topic = $me['ntfy_topic'];
$server = Config::ntfyServer();
$custom = (string) parse_url($server, PHP_URL_HOST) !== 'ntfy.sh';
$hasApp = (bool) array_filter($devices, static fn($d) => !empty($d['fcm_token']));
$hasWeb = !empty($webpush);
$ready = $hasApp || $hasWeb || $notifyOk;
$iphone = (bool) preg_match('/iPhone|iPad|iPod/', (string) ($_SERVER['HTTP_USER_AGENT'] ?? ''));
$android = $hasApp || $devices || (!$notifyOk && !$hasWeb && !$iphone);
?>
<h1>Mein Handy</h1>
<p class="lead">Damit dich ein Alarm sicher erreicht – laut, auch nachts und bei „Nicht stören“.</p>

<?php if ($testSent): ?>
  <section class="card warn" id="test">
    <h2><?= $_GET['test'] === 'alarm' ? 'Probealarm verschickt' : 'Test-Meldung verschickt' ?></h2>
    <p>Ist sie auf deinem Handy angekommen?</p>
    <div class="btn-row">
      <?= V::form('/handy', $me) ?><input type="hidden" name="do" value="notify_ok"><button class="btn block"><?= V::icon('check') ?> Ja, angekommen</button></form>
      <a class="btn outline" href="#hilfe">Nein</a>
    </div>
  </section>
<?php endif; ?>

<section class="card <?= $ready ? 'calm' : '' ?>">
  <div class="hero">
    <div class="badge-ic"><?= V::icon($ready ? 'check-circle' : 'bell', 28) ?></div>
    <div>
      <h2><?= $ready ? 'Du bekommst die Alarme' : 'Noch nicht eingerichtet' ?></h2>
      <p class="muted small"><?= $hasApp ? 'Über die Mom-Watch-App' : ($hasWeb ? 'Über die Web-App' . ($notifyOk ? ' (und ntfy)' : '') : ($notifyOk ? 'Über die App ntfy' : 'Wähle unten dein Handy, dauert 2 Minuten.')) ?></p>
    </div>
  </div>
  <?php if ($ready): ?>
    <div class="btn-row">
      <?= V::form('/handy', $me) ?><input type="hidden" name="do" value="test"><button class="btn quiet block"><?= V::icon('send', 18) ?> Test</button></form>
      <?= V::form('/handy', $me) ?><input type="hidden" name="do" value="test_alarm"><button class="btn quiet block"><?= V::icon('bell', 18) ?> Probealarm</button></form>
    </div>
  <?php endif; ?>
</section>

<section class="card pwa-card" id="webapp" data-pwa hidden>
  <div class="hero">
    <div class="badge-ic"><?= V::icon('smartphone', 28) ?></div>
    <div>
      <h2 data-when="install">Erst auf den Home-Bildschirm</h2>
      <h2 data-when="off">Mitteilungen auf diesem Gerät</h2>
      <h2 data-when="on">Push auf diesem Gerät ist an</h2>
      <h2 data-when="denied">Mitteilungen sind blockiert</h2>
      <h2 data-when="unsupported">Dieser Browser kann keinen Push</h2>
      <p class="muted small" data-when="install">Am iPhone kommen Meldungen nur in der installierten Web-App an: Teilen <?= V::icon('ios-share', 14) ?> › „Zum Home-Bildschirm“, dann Mom Watch von dort öffnen.</p>
      <p class="muted small" data-when="off">Ein Tipp, dann fragt das Handy einmal nach Erlaubnis.</p>
      <p class="muted small" data-when="on">Meldungen, Erinnerungen und Alarme kommen hier an, auch wenn Mom Watch zu ist.</p>
      <p class="muted small" data-when="denied">iPhone: Einstellungen › Mitteilungen › Mom Watch › „Mitteilungen erlauben“. Chrome/Edge: auf das Symbol links neben der Adresse tippen › Benachrichtigungen › Zulassen. Dann hier neu laden.</p>
      <p class="muted small" data-when="unsupported">Am iPhone ab iOS 16.4 in Safari, sonst Chrome, Edge oder Firefox verwenden.</p>
    </div>
  </div>
  <div class="btn-row" data-when="off" style="grid-template-columns:1fr"><button class="btn block" type="button" data-pwa-do="on"><?= V::icon('bell', 18) ?> Mitteilungen einschalten</button></div>
  <div class="btn-row" data-when="on">
    <button class="btn quiet block" type="button" data-pwa-do="test"><?= V::icon('send', 18) ?> Test</button>
    <button class="btn quiet block" type="button" data-pwa-do="off">Ausschalten</button>
  </div>
  <div class="btn-row" data-pwa-install hidden style="grid-template-columns:1fr"><button class="btn quiet block" type="button"><?= V::icon('download', 18) ?> Als App installieren</button></div>
  <p class="small pwa-msg" data-pwa-msg hidden></p>
</section>

<section class="card" id="code">
  <input class="seg-radio" type="radio" name="os" id="os-android"<?= $android ? ' checked' : '' ?>>
  <input class="seg-radio" type="radio" name="os" id="os-ios"<?= $android ? '' : ' checked' ?>>
  <div class="seg" role="tablist">
    <label for="os-android"><?= V::icon('android', 18) ?> Android</label>
    <label for="os-ios"><?= V::icon('apple', 18) ?> iPhone</label>
  </div>

  <div class="pane android">
    <ol class="howto">
      <li><b>Mom-Watch-App installieren</b>
        <p class="muted small">Beim ersten Mal fragt Android, ob Apps aus dem Browser erlaubt sind – einmal zulassen.</p>
        <?php if (App::apkFile() !== null): ?><a class="btn quiet sm" href="<?= V::url('/mom-watch.apk') ?>"><?= V::icon('download', 18) ?> App herunterladen</a><?php endif; ?>
      </li>
      <li><b>App öffnen und „Anmelden oder registrieren“ tippen</b>
        <p class="muted small">Die App verbindet sich nach der Anmeldung von selbst. Einen Code brauchst du nur, wenn das nicht klappt:</p>
        <?php if ($pairCode): ?>
          <div class="code" aria-label="Kopplungs-Code"><?php foreach (str_split($pairCode) as $d): ?><span><?= V::e($d) ?></span><?php endforeach; ?></div>
          <p style="text-align:center;margin:0 0 8px"><button class="btn quiet sm" type="button" onclick="navigator.clipboard.writeText('<?= V::e($pairCode) ?>').then(()=>{this.lastChild.textContent=' Kopiert'}).catch(()=>{})"><?= V::icon('copy', 18) ?><span> Code kopieren</span></button></p>
          <p class="muted small">Gültig 30 Minuten. Server-Adresse in der App: <b><?= V::e(Config::appUrl()) ?></b></p>
        <?php else: ?>
          <?= V::form('/handy', $me) ?><input type="hidden" name="do" value="pair_me"><button class="btn quiet sm">Code anzeigen</button></form>
        <?php endif; ?>
      </li>
      <li><b>Probealarm schicken</b>
        <?= V::form('/handy', $me) ?><input type="hidden" name="do" value="test_alarm"><button class="btn quiet sm"><?= V::icon('bell', 18) ?> Probealarm</button></form>
      </li>
    </ol>
  </div>

  <div class="pane ios">
    <p class="small" style="margin-top:0"><span class="tag ok">Neu</span> <b>Mom Watch als Web-App</b> – mit Push, Einchecken, Unterwegs melden, Chat und Karte. Kein App Store nötig.</p>
    <ol class="howto">
      <li><b>Diese Seite in Safari öffnen</b>
        <p class="muted small">Adresse: <b><?= V::e(Config::appUrl()) ?></b></p></li>
      <li><b>Teilen <span class="ios-share" aria-hidden="true"><?= V::icon('ios-share', 16) ?></span> › „Zum Home-Bildschirm“ › „Hinzufügen“</b>
        <p class="muted small">Ab iOS 16.4. Falls „Als Web-App öffnen“ angezeigt wird: eingeschaltet lassen.</p></li>
      <li><b>Mom Watch vom Home-Bildschirm öffnen und anmelden</b>
        <p class="muted small">Die Web-App hat eine eigene Anmeldung, einmal reicht.</p></li>
      <li><b>„Mitteilungen einschalten“ tippen</b>
        <p class="muted small">Der Knopf erscheint hier oben, sobald Mom Watch als Web-App läuft. Danach kommt eine Test-Meldung.</p></li>
    </ol>
    <details class="more">
      <summary>Zusätzlich: ntfy für laute Alarme</summary>
      <p class="muted small">Web-Apps dürfen am iPhone nicht durch „Nicht stören“ und Fokus durchklingeln. ntfy kann das mit „Zeitkritischen Mitteilungen“. Wer beides hat, bekommt Alarme über beide Wege, normale Meldungen nur über die Web-App.</p>
      <ol class="howto">
        <li><b>Die kostenlose App „ntfy“ installieren</b>
          <p><a class="btn quiet sm" href="https://apps.apple.com/app/ntfy/id1625396347" target="_blank" rel="noopener"><?= V::icon('download', 18) ?> App Store</a></p></li>
        <li><b>In ntfy auf „+“ tippen und dieses Thema abonnieren</b>
          <?php if ($custom): ?><p class="muted small">„Anderen Server verwenden“ einschalten: <b><?= V::e($server) ?></b></p><?php endif; ?>
          <div class="copy">
            <p class="mono" id="topic"><?= V::e($topic) ?></p>
            <button class="btn quiet sm" type="button" onclick="navigator.clipboard.writeText(document.getElementById('topic').textContent).then(()=>{this.lastChild.textContent=' Kopiert'})"><?= V::icon('copy', 18) ?><span> Kopieren</span></button>
          </div>
          <p class="muted small">Wie ein Passwort: nicht weitergeben.</p></li>
        <li><b>Laute Alarme erlauben</b>
          <p class="muted small">Einstellungen › Mitteilungen › ntfy › „Zeitkritische Mitteilungen“ einschalten.</p></li>
        <li><b>Test schicken</b>
          <?= V::form('/handy', $me) ?><input type="hidden" name="do" value="test"><button class="btn quiet sm"><?= V::icon('send', 18) ?> Test-Meldung</button></form></li>
      </ol>
    </details>
  </div>

  <details class="more" id="hilfe">
    <summary>Es kommt nichts an?</summary>
    <ul class="small muted">
      <li>Mom-Watch-App: Benachrichtigungen und „Alarme &amp; Erinnerungen“ für die App erlauben, Akku-Optimierung für Mom Watch ausschalten.</li>
      <li>ntfy auf Android: in den ntfy-Einstellungen „Dauerhaft klingeln“ bei höchster Priorität einschalten und ntfy bei „Nicht stören“ erlauben.</li>
      <li>iPhone mit Web-App: Mom Watch muss vom Home-Bildschirm geöffnet sein, nicht in Safari. Einstellungen › Mitteilungen › Mom Watch erlauben.</li>
      <li>iPhone mit ntfy: prüfen, ob das Thema genau stimmt (Kopieren-Knopf benutzen).</li>
    </ul>
  </details>
</section>

<?php if ($devices || $hasWeb): ?>
  <h3>Verbundene Geräte</h3>
  <section class="card tight">
    <ul class="list">
      <?php foreach ($webpush as $w): ?>
        <li><span class="avatar"><?= V::icon('smartphone') ?></span>
          <div class="grow"><div class="t"><?= V::e($w['label'] ?: 'Browser') ?> <span class="tag <?= (int) $w['fails'] >= 3 ? 'bad' : 'ok' ?>"><?= (int) $w['fails'] >= 3 ? 'Push gestört' : 'Web-Push' ?></span></div>
            <div class="s"><?= $w['last_ok_at'] ? 'zuletzt zugestellt ' . V::e(V::ago((int) $w['last_ok_at'])) : 'eingeschaltet ' . V::e(V::ago((int) $w['created_at'])) ?></div></div>
          <?= V::form('/handy', $me, ' onsubmit="return confirm(\'Dieses Gerät entfernen? Es bekommt dann keine Meldungen mehr.\')"') ?><input type="hidden" name="do" value="unpair_web"><input type="hidden" name="id" value="<?= V::e($w['id']) ?>"><button class="btn quiet sm">Entfernen</button></form>
        </li>
      <?php endforeach; ?>
      <?php foreach ($devices as $d): ?>
        <li><span class="avatar"><?= V::icon('smartphone') ?></span>
          <div class="grow"><div class="t"><?= V::e($d['label'] ?: 'Android-Handy') ?><?= !empty($d['fcm_token']) ? ' <span class="tag ok">Push</span>' : ' <span class="tag bad">ohne Push</span>' ?></div>
            <div class="s">zuletzt aktiv <?= V::e(V::ago((int) $d['last_seen_at'])) ?></div></div>
          <?= V::form('/handy', $me, ' onsubmit="return confirm(\'Dieses Handy entkoppeln?\')"') ?><input type="hidden" name="do" value="unpair"><input type="hidden" name="id" value="<?= V::e($d['id']) ?>"><button class="btn quiet sm">Entfernen</button></form>
        </li>
      <?php endforeach; ?>
    </ul>
  </section>
<?php endif; ?>

<h3 id="nummer">Über dich</h3>
<section class="card">
  <?= V::form('/handy', $me) ?>
    <input type="hidden" name="do" value="profile">
    <label>Name <input name="name" value="<?= V::e($me['name']) ?>" autocomplete="name"></label>
    <label>Telefonnummer <span class="hint">Erscheint auf Mamas Notruf-Kacheln – ein Tipp, und sie ruft dich an.</span>
      <input name="phone" type="tel" value="<?= V::e($me['phone']) ?>" placeholder="+43 664 …" autocomplete="tel"></label>
    <div class="form-actions"><button class="btn">Speichern</button></div>
  </form>
  <details class="more">
    <summary>Mehr</summary>
    <?= V::form('/handy', $me, ' onsubmit="return confirm(\'Neues ntfy-Thema erstellen? Das alte funktioniert dann nicht mehr.\')"') ?>
      <input type="hidden" name="do" value="topic"><p><button class="linkbtn">Neues ntfy-Thema erstellen</button></p></form>
    <?php if (Config::get('SSO_URL') !== ''): ?><p><a class="small" href="<?= V::e(rtrim(Config::get('SSO_URL'), '/') . '/account') ?>">Anmelde-Konto (SSO) verwalten</a></p><?php endif; ?>
  </details>
</section>
