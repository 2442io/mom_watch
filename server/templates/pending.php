<?php use MomWatch\View as V; ?>
<h1>Hallo <?= V::e(explode(' ', trim($me['name']))[0]) ?></h1>
<p>Du bist eingeladen. Sobald du beitrittst, siehst du, wenn jemand aus dem Netzwerk unterwegs ist.</p>
<?php require __DIR__ . '/_invites.php'; ?>
