<?php use MomWatch\View as V; ?>
<section class="card calm" style="margin-top:24px">
  <div class="hero">
    <div class="badge-ic"><?= V::icon('users', 28) ?></div>
    <div>
      <p class="eyebrow">Einladung<?= $i['by_name'] ? ' von ' . V::e($i['by_name']) : '' ?></p>
      <h2>„<?= V::e($i['network_name']) ?>“ beitreten?</h2>
    </div>
  </div>
  <p>Du siehst dann, wenn jemand aus diesem Netzwerk unterwegs ist, und bekommst einen Alarm, wenn sich jemand nicht rechtzeitig zurückmeldet. Umgekehrt kannst du selbst „unterwegs“ melden.</p>
  <?= V::form('/einladung/' . $token, $me) ?>
    <button class="btn xl block"><?= V::icon('check', 22) ?> Beitreten</button>
  </form>
  <p class="muted small">Angemeldet als <?= V::e($me['name']) ?>. Austreten geht jederzeit. Mit der Android-App kannst du auch dort beitreten: die Einladung steht nach der Anmeldung auf der Übersicht.</p>
</section>
