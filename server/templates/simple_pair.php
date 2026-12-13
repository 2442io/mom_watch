<?php use MomWatch\View as V; ?>
<section class="sx-hero">
  <p class="sx-kicker">Pensionistenmodus</p>
  <h1>Mom Watch – ganz einfach</h1>
  <p class="sx-lead">Große Knöpfe, ohne App. Einmal den Code eingeben, dann merkt sich dieser Browser alles.</p>
</section>
<section class="card sx-card">
  <h2 class="sx-h">Code eingeben</h2>
  <p class="muted">Den Code bekommst du von deiner Familie. Er hat sechs Zeichen.</p>
  <?php if (!empty($error)): ?><p class="sx-error" role="alert"><?= V::icon('alert', 22) ?> <?= V::e($error) ?></p><?php endif; ?>
  <form method="post" action="<?= V::url('/einfach/koppeln') ?>">
    <label class="sr-only" for="sx-code">Code</label>
    <input class="sx-code" id="sx-code" name="code" value="<?= V::e($code ?? '') ?>" inputmode="text" autocomplete="one-time-code" autocapitalize="characters" spellcheck="false" maxlength="12" placeholder="ABC234" required autofocus>
    <button class="btn sx-big block">Verbinden</button>
  </form>
</section>
<section class="sx-howto">
  <h3>So bekommst du einen Code</h3>
  <ol class="muted">
    <li>Jemand aus deiner Familie öffnet Mom Watch, Bereich <b>Netzwerke</b>.</li>
    <li>Bei deinem Namen auf <b>„Code fürs Handy“</b> tippen.</li>
    <li>Den Code hier eingeben. Er gilt 30 Minuten.</li>
  </ol>
  <p class="muted small">Du hast selbst ein Konto? <a href="<?= V::url('/einfach/konto') ?>">Mit Konto anmelden</a> und die große Ansicht nutzen.</p>
</section>
