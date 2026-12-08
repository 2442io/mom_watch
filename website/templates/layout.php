<?php use MomWatchWeb\Site as V;
$desc = V::t('Mom Watch: kurz Bescheid sagen, wenn du unterwegs bist. Meldest du dich nicht zurück, bekommt deine Familie einen Alarm. Kostenlos, eigener Server.');
?>
<!doctype html>
<html lang="<?= V::lang() ?>">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#f6f4ef" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#141513" media="(prefers-color-scheme: dark)">
<title><?= V::e($title) ?></title>
<meta name="description" content="<?= V::e($desc) ?>">
<meta property="og:title" content="Mom Watch">
<meta property="og:description" content="<?= V::e($desc) ?>">
<meta property="og:image" content="<?= V::asset('/icon-512.png') ?>">
<link rel="icon" href="<?= V::asset('/icon.svg') ?>" type="image/svg+xml">
<link rel="apple-touch-icon" href="<?= V::asset('/icon-192.png') ?>">
<link rel="stylesheet" href="<?= V::asset('/site.css') ?>?v=<?= V::e(MWW_VERSION . MWW_RELEASE) ?>">
<script src="<?= V::asset('/site.js') ?>?v=<?= V::e(MWW_VERSION . MWW_RELEASE) ?>" defer></script>
</head>
<body>
<header class="nav">
  <div class="wrap nav-in">
    <a class="brand" href="<?= V::home() ?>"><img src="<?= V::asset('/icon.svg') ?>" alt="" width="32" height="32"><span>Mom Watch</span></a>
    <nav class="links" aria-label="<?= V::e(V::t('Seite')) ?>">
      <a href="<?= V::home('#funktionen') ?>"><?= V::e(V::t('Funktionen')) ?></a>
      <a href="<?= V::home('#app') ?>"><?= V::e(V::t('App')) ?></a>
      <a href="<?= V::home('#so-gehts') ?>"><?= V::e(V::t('So geht\'s')) ?></a>
      <a href="<?= V::home('#fragen') ?>"><?= V::e(V::t('Fragen')) ?></a>
    </nav>
    <a class="btn sm" href="<?= V::e($d['backend'] . '/anmelden') ?>"><?= V::e(V::t('Anmelden')) ?></a>
  </div>
</header>
<?= $content ?>
<footer class="foot">
  <div class="wrap foot-in">
    <p><strong>Mom Watch</strong> · <?= V::e(V::t('Check-in für Familie und Freunde')) ?> · Made in Austria</p>
    <nav aria-label="<?= V::e(V::t('Rechtliches')) ?>">
      <?php if ($s['impressum'] !== ''): ?><a href="<?= V::url('/impressum') ?>"><?= V::e(V::t('Impressum')) ?></a><?php endif; ?>
      <a href="<?= V::url('/datenschutz') ?>"><?= V::e(V::t('Datenschutz')) ?></a>
      <a href="<?= V::e($d['backend'] . '/anmelden') ?>"><?= V::e(V::t('Mein Konto')) ?></a>
      <span class="langs" aria-label="<?= V::e(V::t('Sprache')) ?>"><?php foreach (['de' => 'Deutsch', 'en' => 'English'] as $code => $name): ?><a href="?lang=<?= $code ?>"<?= V::lang() === $code ? ' aria-current="true"' : '' ?> hreflang="<?= $code ?>" lang="<?= $code ?>"><?= $name ?></a><?php endforeach; ?></span>
      <span class="ver" title="<?= V::e(V::t('Webseite')) ?><?= $d['server'] ? ' · Server ' . V::e($d['server']['release'] . ' (' . $d['server']['version'] . ')') : '' ?>"><?= V::e(MWW_RELEASE) ?> (<?= V::e(MWW_VERSION) ?>)</span>
    </nav>
  </div>
</footer>
</body>
</html>
