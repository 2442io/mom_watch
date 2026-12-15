<?php
use MomWatch\View as V;
use MomWatch\Config;
$missing = count(array_filter($status, static fn($s) => !$s[1]));
?>
<h1>System</h1>
<p class="lead"><?= $missing ? $missing . ' Punkt' . ($missing > 1 ? 'e' : '') . ' offen. Der Rest läuft.' : 'Alles läuft.' ?></p>

<section class="card tight">
  <ul class="list">
    <?php foreach ($status as [$label, $ok, $hint]): ?>
      <li><span class="dot <?= $ok ? 'ok' : 'bad' ?>"></span><div class="grow"><div class="t"><?= V::e($label) ?></div><div class="s"><?= V::e($hint) ?></div></div></li>
    <?php endforeach; ?>
  </ul>
</section>

<h3>Verwalter</h3>
<section class="card tight">
  <p class="small muted" style="margin:14px 20px 4px">Nur Verwalter sehen „System“ (im Web und in der App). Alle anderen sehen den Bereich nicht und der Server lässt sie auch nicht hinein.</p>
  <?php $nAdmins = count(array_filter($admins, static fn($a) => $a['admin'])); ?>
  <ul class="list">
    <?php foreach ($admins as $a): ?>
      <li>
        <span class="dot <?= $a['admin'] ? 'ok' : '' ?>"></span>
        <div class="grow"><div class="t"><?= V::e($a['name']) ?><?= $a['id'] === $me['id'] ? ' <span class="tag">du</span>' : '' ?><?= $a['admin'] ? ' <span class="tag ok">Verwalter</span>' : '' ?></div>
          <div class="s"><?= V::e($a['email'] !== '' ? $a['email'] : 'ohne E-Mail') ?><?= $a['sso'] ? ' · Rolle „admin“ im SSO' : '' ?></div></div>
        <?php if (!$a['admin']): ?>
          <?= V::form('/system', $me) ?><input type="hidden" name="do" value="admin_on"><input type="hidden" name="id" value="<?= V::e($a['id']) ?>"><button class="btn quiet sm">Zum Verwalter machen</button></form>
        <?php elseif (!$a['sso'] && $nAdmins > 1): ?>
          <?= V::form('/system', $me) ?><input type="hidden" name="do" value="admin_off"><input type="hidden" name="id" value="<?= V::e($a['id']) ?>"><button class="btn quiet sm">Rechte entziehen</button></form>
        <?php endif; ?>
      </li>
    <?php endforeach; ?>
  </ul>
</section>

<h3>Push an die Android-App</h3>
<section class="card">
  <?php if ($fcm): ?>
    <p style="margin-top:0"><span class="tag ok">aktiv</span> Firebase-Projekt <b><?= V::e($fcm) ?></b></p>
  <?php else: ?>
    <p style="margin-top:0">Firebase liefert die Alarme an die Android-Apps (kostenlos). Bis der Schlüssel da ist, kommt alles über ntfy.</p>
    <ol class="howto small">
      <li>console.firebase.google.com › Projekt › Zahnrad › Projekteinstellungen › <b>Dienstkonten</b></li>
      <li>„Neuen privaten Schlüssel generieren“ – eine JSON-Datei wird geladen.</li>
      <li>Datei mit einem Texteditor öffnen, alles kopieren und unten einfügen.</li>
    </ol>
  <?php endif; ?>
  <details class="more"<?= $fcm ? '' : ' open' ?>>
    <summary><?= $fcm ? 'Schlüssel ersetzen' : 'Schlüssel einfügen' ?></summary>
    <?= V::form('/system', $me) ?>
      <input type="hidden" name="do" value="fcm">
      <label>Inhalt der JSON-Datei <span class="hint">Bleibt nur auf deinem Server. Nirgends sonst einfügen.</span>
        <textarea class="code" name="json" rows="5" required placeholder='{"type": "service_account", …}'></textarea></label>
      <div class="form-actions"><button class="btn sm">Speichern</button></div>
    </form>
  </details>
</section>

<h3>Firebase-Werte für die App</h3>
<section class="card">
  <?php $cc = \MomWatch\Fcm::clientConfig(); ?>
  <?php if ($cc): ?>
    <p style="margin-top:0"><span class="tag ok">bereit</span> App <span class="mono" style="display:inline"><?= V::e($cc['appId']) ?></span></p>
    <p class="muted small">Die App holt sich diese Werte vom Server. Ein neuer App-Build ist dafür nicht nötig.</p>
  <?php else: ?>
    <p style="margin-top:0">Mit dem Schlüssel oben holt der Server die Werte selbst. Klappt das nicht, lade in der Firebase-Konsole unter Projekteinstellungen › Deine Apps › Android die <b>google-services.json</b> und füge sie hier ein.</p>
    <?php if (\MomWatch\Kv::get('fcm_client_error')): ?><p class="small" style="color:var(--warn)"><?= V::e(\MomWatch\Kv::get('fcm_client_error')) ?></p><?php endif; ?>
    <?php if ($fcm): ?><?= V::form('/system', $me) ?><input type="hidden" name="do" value="fcm_discover"><button class="btn quiet sm">Noch einmal automatisch holen</button></form><?php endif; ?>
  <?php endif; ?>
  <details class="more">
    <summary>google-services.json einfügen</summary>
    <?= V::form('/system', $me) ?>
      <input type="hidden" name="do" value="fcm_client">
      <label>Inhalt der Datei <span class="hint">Enthält keine Geheimnisse.</span><textarea class="code" name="json" rows="5" required></textarea></label>
      <div class="form-actions"><button class="btn sm">Speichern</button></div>
    </form>
  </details>
</section>

<h3>App-Updates von GitHub</h3>
<section class="card">
  <?php $gh = \MomWatch\AppRelease::info(); $ai = \MomWatch\App::apkInfo(); ?>
  <?php if ($gh['token']): ?>
    <p style="margin-top:0"><span class="tag ok">aktiv</span> Der Server holt neue App-Versionen jede Stunde selbst von GitHub (<span class="mono" style="display:inline"><?= V::e($gh['repo']) ?></span>). Du lädst nur noch bei Server-Änderungen etwas hoch.</p>
  <?php else: ?>
    <p style="margin-top:0">Noch kein GitHub-Token. Bis dahin bietet der Server nur die App aus dem Server-Paket an.</p>
  <?php endif; ?>
  <p class="small">Angeboten: <?= $ai ? V::e($ai['release'] . ' (v' . $ai['build'] . ')') : 'noch keine App' ?></p>
  <?php if ($gh['status']): ?><p class="small" style="color:var(<?= $gh['ok'] ? '--ok' : '--warn' ?>)"><?= V::e($gh['status']) ?><?= $gh['checked'] ? ' · ' . date('d.m. H:i', $gh['checked']) : '' ?></p><?php endif; ?>
  <?php if ($gh['token']): ?><?= V::form('/system', $me) ?><input type="hidden" name="do" value="app_check"><button class="btn quiet sm">Jetzt prüfen</button></form><?php endif; ?>
  <details class="more"<?= $gh['token'] ? '' : ' open' ?>>
    <summary><?= $gh['token'] ? 'Token ersetzen' : 'Token einfügen' ?></summary>
    <ol class="small">
      <li>github.com › Settings › Developer settings › Fine-grained tokens › „Generate new token“.</li>
      <li>Repository access: nur <b><?= V::e($gh['repo']) ?></b>. Permissions › Contents: <b>Read-only</b>.</li>
      <li>Token kopieren und hier einfügen.</li>
    </ol>
    <?= V::form('/system', $me) ?>
      <input type="hidden" name="do" value="github">
      <label>GitHub-Token <span class="hint">Bleibt nur auf deinem Server. Leer speichern entfernt ihn.</span>
        <input name="token" autocomplete="off" placeholder="github_pat_…"></label>
      <div class="form-actions"><button class="btn sm">Speichern</button></div>
    </form>
  </details>
</section>

<h3>Webseite</h3>
<section class="card">
  <p style="margin-top:0">Die öffentliche Webseite ist ein eigenes Paket in der Weiche (Bereich „Webseite“, mit eigenem T/Q/Prod). Ihre Texte, das Impressum und den App-Download holt sie sich von hier.</p>
  <?php if ($site['impressum'] === ''): ?><p class="small" style="color:var(--warn)">Impressum fehlt. Für eine öffentliche Webseite ist es in Österreich meist Pflicht (Name und Ort genügen bei privaten Seiten).</p><?php endif; ?>
  <details class="more">
    <summary>Texte bearbeiten</summary>
    <?= V::form('/system', $me) ?>
      <input type="hidden" name="do" value="site">
      <?php foreach (\MomWatch\Site::FIELDS as $k => [$label, $type]): ?>
        <label><?= V::e($label) ?>
          <?php if ($type === 'text'): ?><textarea name="<?= $k ?>" rows="<?= $k === 'lead' ? 3 : 5 ?>" style="font:inherit"><?= V::e($site[$k]) ?></textarea>
          <?php else: ?><input name="<?= $k ?>" value="<?= V::e($site[$k]) ?>"<?= $k === 'contact' ? ' type="email"' : '' ?>><?php endif; ?>
        </label>
      <?php endforeach; ?>
      <div class="form-actions"><button class="btn sm">Speichern</button></div>
    </form>
  </details>
</section>

<h3>Timer</h3>
<section class="card">
  <p style="margin-top:0">Cronjob beim Hoster (alle 5 Minuten):</p>
  <p class="mono"><?= V::e(defined('MW_CRON_CLI') ? (string) MW_CRON_CLI : 'php ' . MW_ROOT . '/cron.php') ?></p>
  <?php if (Config::get('CRON_KEY') !== ''): ?>
    <p>Optional genauer – cron-job.org jede Minute auf:</p>
    <p class="mono"><?= V::e(Config::appUrl() . '/cron/' . Config::get('CRON_KEY')) ?></p>
  <?php endif; ?>
</section>

<h3>Verbindung und Protokoll</h3>
<section class="card">
  <p style="margin-top:0"><a class="btn quiet sm" href="<?= V::url('/system?probe=1') ?>">Verbindung zu ntfy prüfen</a>
    <?php if ($outbound): ?><span class="tag <?= $outbound['ok'] ? 'ok' : 'bad' ?>"><?= $outbound['ok'] ? 'ok' : V::e($outbound['detail']) ?></span><?php endif; ?></p>
  <?php if ($log): ?>
    <details class="more">
      <summary>Letzte Meldungen (<?= count($log) ?>)</summary>
      <ul class="list small">
        <?php foreach ($log as $l): ?>
          <li style="padding:10px 0"><span class="dot <?= $l['ok'] ? 'ok' : 'bad' ?>"></span><div class="grow"><div class="t"><?= V::e($l['type'] . ' → ' . ($l['name'] ?? '?')) ?></div><div class="s"><?= V::e(V::day((int) $l['at']) . ' · ' . $l['detail']) ?></div></div></li>
        <?php endforeach; ?>
      </ul>
    </details>
  <?php else: ?>
    <p class="muted small">Noch keine Meldungen verschickt.</p>
  <?php endif; ?>
</section>
