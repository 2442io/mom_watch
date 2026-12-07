<?php use MomWatch\View as V; ?>
<?php if ($done): ?>
  <section class="card ok">
    <h1>✅ Eingerichtet</h1>
    <?php if ($done['written']): ?>
      <p>Die Konfiguration ist gespeichert und die Tabellen sind angelegt.</p>
      <p><b>Nächster Schritt:</b> Startseite öffnen und „Mit SSO verbinden“ klicken. Wer sich als Erstes anmeldet, wird Verwalter.</p>
      <p><a class="btn big" href="<?= V::e($vals['APP_URL']) ?>/">Weiter zur Startseite</a></p>
    <?php else: ?>
      <p>Die Tabellen sind angelegt, aber die Datei <code><?= V::e($envFile) ?></code> konnte nicht geschrieben werden
        (z. B. hinter der Weiche). Bitte diesen Inhalt dort speichern und die Seite neu laden:</p>
      <textarea rows="18" style="width:100%;font:13px monospace" readonly><?= V::e($done['env']) ?></textarea>
    <?php endif; ?>
  </section>
<?php else: ?>
  <section class="card">
    <h1>Mom Watch einrichten</h1>
    <p>Einmalig: Adresse, Datenbank und SSO eintragen. Alles andere (Schlüssel, Tabellen) erledigt der Assistent.</p>
    <ul class="history">
      <?php foreach ($checks as [$label, $ok, $hint]): ?>
        <li><span><?= $ok ? '✅' : '⚠️' ?> <?= V::e($label) ?><?php if (!$ok): ?><small><?= V::e($hint) ?></small><?php endif; ?></span></li>
      <?php endforeach; ?>
    </ul>
  </section>

  <?php if ($errors): ?>
    <section class="card alarm"><?php foreach ($errors as $e): ?><p><?= V::e($e) ?></p><?php endforeach; ?></section>
  <?php endif; ?>

  <form method="post" class="card">
    <h2>1. Adresse</h2>
    <label>Adresse dieser App <input name="<?= V::e(\MomWatch\Setup::field('APP_URL')) ?>" value="<?= V::e($vals['APP_URL']) ?>" required></label>

    <h2>2. Datenbank (MySQL bei easyname)</h2>
    <p class="meta">Neue Datenbank oder die des SSO – alle Tabellen beginnen mit dem Präfix.</p>
    <label>Server <input name="<?= V::e(\MomWatch\Setup::field('DB_HOST')) ?>" value="<?= V::e($vals['DB_HOST']) ?>" required></label>
    <label>Port <input name="<?= V::e(\MomWatch\Setup::field('DB_PORT')) ?>" value="<?= V::e($vals['DB_PORT']) ?>"></label>
    <label>Datenbank-Name <input name="<?= V::e(\MomWatch\Setup::field('DB_NAME')) ?>" value="<?= V::e($vals['DB_NAME']) ?>" required></label>
    <label>Benutzer <input name="<?= V::e(\MomWatch\Setup::field('DB_USER')) ?>" value="<?= V::e($vals['DB_USER']) ?>" required autocomplete="off"></label>
    <label>Passwort <input name="<?= V::e(\MomWatch\Setup::field('DB_PASS')) ?>" type="password" value="<?= V::e($vals['DB_PASS']) ?>" autocomplete="new-password"></label>
    <label>Tabellen-Präfix <input name="<?= V::e(\MomWatch\Setup::field('DB_PREFIX')) ?>" value="<?= V::e($vals['DB_PREFIX']) ?>"></label>

    <h2>3. SSO und Meldungen</h2>
    <label>SSO-Adresse <input name="<?= V::e(\MomWatch\Setup::field('SSO_URL')) ?>" value="<?= V::e($vals['SSO_URL']) ?>"></label>
    <label>ntfy-Server (für iPhones) <input name="<?= V::e(\MomWatch\Setup::field('NTFY_SERVER')) ?>" value="<?= V::e($vals['NTFY_SERVER']) ?>"></label>

    <p><button class="btn big">Prüfen und einrichten</button></p>
  </form>
<?php endif; ?>
