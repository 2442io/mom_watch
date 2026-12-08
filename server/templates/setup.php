<?php use MomWatch\View as V; ?>
<?php if ($done): ?>
  <section class="card calm" style="margin-top:24px">
    <h2>Eingerichtet</h2>
    <?php if ($done['written']): ?>
      <p>Die Konfiguration ist gespeichert und die Tabellen sind angelegt.</p>
      <p><b>Nächster Schritt:</b> Startseite öffnen und „Mit SSO verbinden“ klicken. Wer sich als Erstes anmeldet, wird Verwalter.</p>
      <div class="form-actions"><a class="btn block" href="<?= V::e($vals['APP_URL']) ?>/">Weiter zur Anmeldung</a></div>
    <?php else: ?>
      <p>Die Tabellen sind angelegt, aber die Datei <code><?= V::e($envFile) ?></code> konnte nicht geschrieben werden
        (z. B. hinter der Weiche). Bitte diesen Inhalt dort speichern und die Seite neu laden:</p>
      <textarea class="code" rows="18" readonly><?= V::e($done['env']) ?></textarea>
    <?php endif; ?>
  </section>
<?php else: ?>
  <h1>Mom Watch einrichten</h1>
  <p class="lead">Einmalig: Datenbank eintragen, fertig. Schlüssel und Tabellen erledigt der Assistent.</p>
  <section class="card tight">
    <ul class="list">
      <?php foreach ($checks as [$label, $ok, $hint]): ?>
        <li><span class="dot <?= $ok ? 'ok' : 'bad' ?>"></span><div class="grow"><div class="t"><?= V::e($label) ?></div><?php if (!$ok): ?><div class="s"><?= V::e($hint) ?></div><?php endif; ?></div></li>
      <?php endforeach; ?>
    </ul>
  </section>

  <?php if ($errors): ?>
    <section class="card alarm"><?php foreach ($errors as $e): ?><p><?= V::e($e) ?></p><?php endforeach; ?></section>
  <?php endif; ?>

  <form method="post" class="card">
    <h2>Adresse</h2>
    <label>Adresse dieser App <input name="<?= V::e(\MomWatch\Setup::field('APP_URL')) ?>" value="<?= V::e($vals['APP_URL']) ?>" required></label>

    <h2 style="margin-top:24px">Datenbank</h2>
    <p class="muted small">MySQL beim Hoster. Die des SSO geht auch – alle Tabellen beginnen mit dem Präfix.</p>
    <label>Server <input name="<?= V::e(\MomWatch\Setup::field('DB_HOST')) ?>" value="<?= V::e($vals['DB_HOST']) ?>" required></label>
    <label>Port <input name="<?= V::e(\MomWatch\Setup::field('DB_PORT')) ?>" value="<?= V::e($vals['DB_PORT']) ?>"></label>
    <label>Datenbank-Name <input name="<?= V::e(\MomWatch\Setup::field('DB_NAME')) ?>" value="<?= V::e($vals['DB_NAME']) ?>" required></label>
    <label>Benutzer <input name="<?= V::e(\MomWatch\Setup::field('DB_USER')) ?>" value="<?= V::e($vals['DB_USER']) ?>" required autocomplete="off"></label>
    <label>Passwort <input name="<?= V::e(\MomWatch\Setup::field('DB_PASS')) ?>" type="password" value="<?= V::e($vals['DB_PASS']) ?>" autocomplete="new-password"></label>
    <label>Tabellen-Präfix <input name="<?= V::e(\MomWatch\Setup::field('DB_PREFIX')) ?>" value="<?= V::e($vals['DB_PREFIX']) ?>"></label>

    <h2 style="margin-top:24px">Anmeldung und Meldungen</h2>
    <label>SSO-Adresse <input name="<?= V::e(\MomWatch\Setup::field('SSO_URL')) ?>" value="<?= V::e($vals['SSO_URL']) ?>"></label>
    <label>ntfy-Server (für iPhones) <input name="<?= V::e(\MomWatch\Setup::field('NTFY_SERVER')) ?>" value="<?= V::e($vals['NTFY_SERVER']) ?>"></label>

    <div class="form-actions"><button class="btn xl block">Prüfen und einrichten</button></div>
  </form>
<?php endif; ?>
