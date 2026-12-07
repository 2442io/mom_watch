<?php
use MomWatch\View as V;
use MomWatch\Config;
$topic = $me['ntfy_topic'];
$server = Config::ntfyServer();
$host = (string) parse_url($server, PHP_URL_HOST);
?>
<?php if ($ok): ?><p class="flash"><?= V::e($ok) ?></p><?php endif; ?>

<?php if (!empty($setupStatus) && in_array(false, array_column($setupStatus, 1), true)): ?>
  <section class="card">
    <h2>Einrichtung</h2>
    <ul class="history">
      <?php foreach ($setupStatus as [$label, $ok, $hint]): ?>
        <li><span><?= $ok ? '✅' : '⬜️' ?> <?= V::e($label) ?><?php if (!$ok && $hint !== ''): ?><small><?= V::e($hint) ?></small><?php endif; ?></span></li>
      <?php endforeach; ?>
    </ul>
  </section>
<?php endif; ?>

<?php if ($pairCode): ?>
  <section class="card warn">
    <h2><?= $pairSelf ? 'Kopplungs-Code für dein Android-Handy' : 'Kopplungs-Code für Mamas Handy' ?></h2>
    <p class="code"><?= V::e($pairCode) ?></p>
    <p>In der Mom-Watch-App eingeben. Gültig 30 Minuten, nur einmal.<br>
      Server-Adresse in der App: <b><?= V::e(Config::appUrl()) ?></b></p>
  </section>
<?php endif; ?>

<section class="card">
  <h2>📱 Android: Mom-Watch-App</h2>
  <p>Mit der App kommen Alarme laut und als Vollbild, auch bei „Nicht stören“.</p>
  <ol>
    <li><a href="<?= V::url('/mom-watch.apk') ?>">App herunterladen</a> und installieren.</li>
    <li>App öffnen, „Ich passe auf“ wählen und den Code eingeben:</li>
  </ol>
  <?= V::form('/settings', $me) ?><input type="hidden" name="do" value="pair_me"><button class="btn">Kopplungs-Code für mein Handy</button></form>
</section>

<section class="card">
  <h2>🍏 iPhone: Meldungen über ntfy</h2>
  <ol>
    <li>App <b>ntfy</b> installieren:
      <a href="https://play.google.com/store/apps/details?id=io.heckel.ntfy" target="_blank" rel="noopener">Android</a> ·
      <a href="https://apps.apple.com/app/ntfy/id1625396347" target="_blank" rel="noopener">iPhone</a></li>
    <li>In ntfy auf <b>+</b> tippen und dieses Thema abonnieren<?= $host !== 'ntfy.sh' ? ' (Server: ' . V::e($server) . ')' : '' ?>:
      <p class="code small" id="topic"><?= V::e($topic) ?></p>
      <button class="btn ghost" type="button" onclick="navigator.clipboard.writeText('<?= V::e($topic) ?>').then(()=>this.textContent='✓ kopiert')">Thema kopieren</button>
    </li>
    <li><b>Android:</b> in den ntfy-Einstellungen das dauerhafte Klingeln bei höchster Priorität („insistent“) einschalten und ntfy bei „Nicht stören“ als Ausnahme erlauben.<br>
      <b>iPhone:</b> Einstellungen › Mitteilungen › ntfy › „Zeitkritische Mitteilungen“ erlauben.</li>
  </ol>
  <div class="actions">
    <?= V::form('/settings', $me) ?><input type="hidden" name="do" value="test"><button class="btn">Test-Meldung</button></form>
    <?= V::form('/settings', $me) ?><input type="hidden" name="do" value="test_alarm"><button class="btn red">Test-Alarm</button></form>
  </div>
  <p class="meta">Das Thema ist wie ein Passwort: nicht weitergeben.</p>
  <?= V::form('/settings', $me, ' onsubmit="return confirm(\'Neues Thema erstellen? Das alte funktioniert dann nicht mehr.\')"') ?>
    <input type="hidden" name="do" value="topic"><button class="link">Neues Thema erstellen</button></form>
</section>

<section class="card">
  <h2>Mein Profil</h2>
  <?= V::form('/settings', $me) ?>
    <input type="hidden" name="do" value="profile">
    <label>Name <input name="name" value="<?= V::e($me['name']) ?>"></label>
    <label>Telefonnummer (für Mamas Notruf-Kacheln) <input name="phone" type="tel" value="<?= V::e($me['phone']) ?>" placeholder="+43 664 …"></label>
    <button class="btn">Speichern</button>
  </form>
  <p><a href="<?= V::e(Config::get('SSO_URL') !== '' ? rtrim(Config::get('SSO_URL'), '/') . '/account' : '#') ?>">SSO-Konto</a></p>
</section>

<?php if ($me['is_admin']): ?>
<section class="card">
  <h2>Familie verwalten</h2>
  <table class="members">
    <?php foreach ($members as $m): ?>
      <tr>
        <td><?= $m['role'] === 'mama' ? '👵' : '🧑' ?> <b><?= V::e($m['name']) ?></b><?= $m['is_admin'] ? ' <small>(Verwalter)</small>' : '' ?><br>
          <small><?= V::e($m['phone'] ?: 'keine Nummer') ?><?= $m['last_seen_at'] ? ' · zuletzt ' . V::day((int) $m['last_seen_at']) : '' ?></small></td>
        <td class="right">
          <details><summary>⋯</summary>
            <?= V::form('/settings', $me) ?><input type="hidden" name="do" value="edit"><input type="hidden" name="id" value="<?= V::e($m['id']) ?>">
              <input name="name" value="<?= V::e($m['name']) ?>"><input name="phone" type="tel" value="<?= V::e($m['phone']) ?>" placeholder="Telefon">
              <button class="btn small">Speichern</button></form>
            <?php if ($m['role'] === 'mama'): ?>
              <?= V::form('/settings', $me) ?><input type="hidden" name="do" value="pair"><input type="hidden" name="id" value="<?= V::e($m['id']) ?>"><button class="btn small">Neuer Kopplungs-Code</button></form>
            <?php elseif ($m['id'] !== $me['id']): ?>
              <?= V::form('/settings', $me) ?><input type="hidden" name="do" value="admin"><input type="hidden" name="id" value="<?= V::e($m['id']) ?>"><button class="btn small ghost"><?= $m['is_admin'] ? 'Verwalter entfernen' : 'Zum Verwalter machen' ?></button></form>
            <?php endif; ?>
            <?php if ($m['id'] !== $me['id']): ?>
              <?= V::form('/settings', $me, ' onsubmit="return confirm(\'Wirklich entfernen?\')"') ?><input type="hidden" name="do" value="delete"><input type="hidden" name="id" value="<?= V::e($m['id']) ?>"><button class="btn small red">Entfernen</button></form>
            <?php endif; ?>
          </details>
        </td>
      </tr>
    <?php endforeach; ?>
  </table>
  <p class="meta">Kinder erscheinen hier automatisch nach ihrer ersten Anmeldung. Wer sich anmelden darf, stellst du im SSO ein (Zugang „nur eingeladen“).</p>

  <h3>Mama hinzufügen</h3>
  <?= V::form('/settings', $me) ?>
    <input type="hidden" name="do" value="add_mama">
    <label>Name <input name="name" value="Mama" required></label>
    <label>Telefonnummer <input name="phone" type="tel" placeholder="+43 …"></label>
    <button class="btn">Anlegen und Kopplungs-Code zeigen</button>
  </form>

  <?php if ($devices): ?>
    <h3>Gekoppelte Handys</h3>
    <ul class="history">
      <?php foreach ($devices as $d): ?>
        <li><span><?= V::e($d['name'] . ' – ' . $d['label']) ?><small>zuletzt <?= $d['last_seen_at'] ? V::day((int) $d['last_seen_at']) : '–' ?></small></span>
          <?= V::form('/settings', $me, ' onsubmit="return confirm(\'Gerät entkoppeln?\')"') ?><input type="hidden" name="do" value="unpair"><input type="hidden" name="id" value="<?= V::e($d['id']) ?>"><button class="btn small ghost">Entkoppeln</button></form></li>
      <?php endforeach; ?>
    </ul>
  <?php endif; ?>

  <h3>Push an die Android-App (Firebase)</h3>
  <?php if ($fcm): ?>
    <p>✅ Aktiv (Projekt <b><?= V::e($fcm) ?></b>).</p>
  <?php else: ?>
    <p class="meta">Noch nicht eingerichtet: Bis dahin bekommen alle ihre Meldungen über ntfy.</p>
  <?php endif; ?>
  <details><summary style="font-size:16px">Dienstkonto-Schlüssel <?= $fcm ? 'ersetzen' : 'hochladen' ?></summary>
    <?= V::form('/settings', $me) ?>
      <input type="hidden" name="do" value="fcm">
      <label>Inhalt der JSON-Datei (Firebase › Projekteinstellungen › Dienstkonten › Neuen privaten Schlüssel generieren)
        <textarea name="json" rows="5" style="width:100%;font:13px monospace" required></textarea></label>
      <button class="btn small">Speichern</button>
    </form>
  </details>

  <h3>Technik</h3>
  <p><a class="btn ghost small" href="<?= V::url('/settings?probe=1') ?>">Verbindung zu ntfy prüfen</a>
    <?php if ($outbound): ?><b><?= $outbound['ok'] ? '✅ ok' : '❌ ' . V::e($outbound['detail']) ?></b><?php endif; ?></p>
  <?php if (Config::get('CRON_KEY') !== ''): ?>
    <p class="meta">Minuten-Timer für cron-job.org:<br><code><?= V::e(Config::appUrl() . '/cron?key=' . Config::get('CRON_KEY')) ?></code></p>
  <?php endif; ?>
  <?php if ($log): ?>
    <details><summary>Letzte Meldungen</summary>
      <ul class="history">
        <?php foreach ($log as $l): ?><li><span><?= $l['ok'] ? '✅' : '❌' ?> <?= V::e($l['type'] . ' → ' . ($l['name'] ?? '?')) ?><small><?= V::day((int) $l['at']) ?> · <?= V::e($l['detail']) ?></small></span></li><?php endforeach; ?>
      </ul>
    </details>
  <?php endif; ?>
</section>
<?php endif; ?>
