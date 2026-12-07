<?php use MomWatch\View as V; ?>
<!doctype html>
<html lang="de">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#2e7d32">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-title" content="Mom Watch">
<?php if (!empty($refresh)): ?><meta http-equiv="refresh" content="<?= (int) $refresh ?>"><?php endif; ?>
<title><?= V::e($title) ?></title>
<link rel="manifest" href="<?= V::url('/manifest.webmanifest') ?>">
<link rel="icon" href="<?= V::url('/assets/icon.svg') ?>" type="image/svg+xml">
<link rel="apple-touch-icon" href="<?= V::url('/assets/icon-192.png') ?>">
<link rel="stylesheet" href="<?= V::url('/assets/app.css') ?>?v=<?= MW_RELEASE ?>">
</head>
<body>
<header class="top">
  <a class="brand" href="<?= V::url('/') ?>">👵 Mom Watch</a>
  <?php if (!empty($me) && ($me['role'] ?? '') === 'kind'): ?>
    <a class="gear" href="<?= V::url('/settings') ?>" aria-label="Einstellungen">⚙️</a>
  <?php endif; ?>
</header>
<main><?= $content ?></main>
<footer>Mom Watch <?= MW_RELEASE ?></footer>
</body>
</html>
