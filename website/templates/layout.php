<?php use MomWatchWeb\Site as V;
$desc = 'Mom Watch: kurz Bescheid sagen, wenn du unterwegs bist. Meldest du dich nicht zurück, bekommt deine Familie einen Alarm. Kostenlos, eigener Server.';
?>
<!doctype html>
<html lang="de">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#f6f4ef" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#141513" media="(prefers-color-scheme: dark)">
<title><?= V::e($title) ?></title>
<meta name="description" content="<?= V::e($desc) ?>">
<meta property="og:title" content="Mom Watch">
<meta property="og:description" content="<?= V::e($desc) ?>">
<meta property="og:image" content="<?= V::url('/assets/icon-512.png') ?>">
<link rel="icon" href="<?= V::url('/assets/icon.svg') ?>" type="image/svg+xml">
<link rel="apple-touch-icon" href="<?= V::url('/assets/icon-192.png') ?>">
<link rel="stylesheet" href="<?= V::url('/assets/site.css') ?>?v=<?= V::e(MWW_VERSION . MWW_RELEASE) ?>">
<script src="<?= V::url('/assets/site.js') ?>?v=<?= V::e(MWW_VERSION . MWW_RELEASE) ?>" defer></script>
</head>
<body>
<header class="nav">
  <div class="wrap nav-in">
    <a class="brand" href="<?= V::url('/') ?>"><img src="<?= V::url('/assets/icon.svg') ?>" alt="" width="32" height="32"><span>Mom Watch</span></a>
    <nav class="links" aria-label="Seite">
      <a href="<?= V::url('/') ?>#funktionen">Funktionen</a>
      <a href="<?= V::url('/') ?>#so-gehts">So geht's</a>
      <a href="<?= V::url('/') ?>#fragen">Fragen</a>
    </nav>
    <a class="btn sm" href="<?= V::e($d['backend'] . '/anmelden') ?>">Anmelden</a>
  </div>
</header>
<?= $content ?>
<footer class="foot">
  <div class="wrap foot-in">
    <p><strong>Mom Watch</strong> · Check-in für Familie und Freunde · Made in Austria</p>
    <nav aria-label="Rechtliches">
      <?php if ($s['impressum'] !== ''): ?><a href="<?= V::url('/impressum') ?>">Impressum</a><?php endif; ?>
      <a href="<?= V::url('/datenschutz') ?>">Datenschutz</a>
      <a href="<?= V::e($d['backend'] . '/anmelden') ?>">Mein Konto</a>
      <span class="ver" title="Webseite<?= $d['server'] ? ' · Server ' . V::e($d['server']['release'] . ' (' . $d['server']['version'] . ')') : '' ?>"><?= V::e(MWW_RELEASE) ?> (<?= V::e(MWW_VERSION) ?>)</span>
    </nav>
  </div>
</footer>
</body>
</html>
