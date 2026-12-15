<?php use MomWatch\View as V;
$tabs = [];
if (!empty($me) && ($me['role'] ?? '') === 'kind') {
    $tabs = [['home', '/', 'Übersicht', 'home'], ['daily', '/taeglich', 'Check-in', 'check-circle'], ['chat', '/nachrichten', 'Chat', 'message'], ['nets', '/netzwerke', 'Netzwerke', 'users'], ['phone', '/handy', 'Handy', 'bell']];
    if (\MomWatch\Members::isAdmin($me)) $tabs[] = ['system', '/system', 'System', 'sliders'];
}
$tab ??= '';
?>
<!doctype html>
<html lang="de">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#f6f4ef" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#141513" media="(prefers-color-scheme: dark)">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-title" content="Mom Watch">
<?php if (!empty($refresh)): ?><meta http-equiv="refresh" content="<?= (int) $refresh ?>"><?php endif; ?>
<title><?= V::e($title === 'Mom Watch' ? 'Mom Watch' : $title . ' · Mom Watch') ?></title>
<link rel="manifest" href="<?= V::url('/manifest.webmanifest') ?>">
<link rel="icon" href="<?= V::url('/assets/icon.svg') ?>" type="image/svg+xml">
<link rel="apple-touch-icon" href="<?= V::url('/assets/icon-192.png') ?>">
<link rel="stylesheet" href="<?= V::url('/assets/app.css') ?>?v=<?= V::e(MW_VERSION . MW_RELEASE) ?>">
<?php if (!empty($me['id']) && ($me['role'] ?? '') === 'kind'): ?>
<meta name="mw-e2e" content="<?= V::e(json_encode(['base' => \MomWatch\Config::appUrl(), 'csrf' => \MomWatch\Auth::csrf($me), 'me' => $me['id']])) ?>">
<script src="<?= V::url('/assets/e2e.js') ?>?v=<?= V::e(MW_VERSION . MW_RELEASE) ?>" defer></script>
<?php $pushKey = null; try { $pushKey = \MomWatch\WebPush::publicKey(); } catch (\Throwable) {} ?>
<?php if ($pushKey): ?>
<meta name="mw-push" content="<?= V::e(json_encode(['base' => \MomWatch\Config::appUrl(), 'csrf' => \MomWatch\Auth::csrf($me), 'key' => $pushKey, 'has' => \MomWatch\WebPush::has($me['id'])])) ?>">
<script src="<?= V::url('/assets/pwa.js') ?>?v=<?= V::e(MW_VERSION . MW_RELEASE) ?>" defer></script>
<?php endif; ?>
<?php endif; ?>
</head>
<body class="<?= $tabs ? 'has-tabs' : '' ?><?= !empty($simple) ? 'simple' : '' ?>">
<header class="top">
  <a class="brand" href="<?= V::url(!empty($simple) ? '/einfach' : '/') ?>"><img src="<?= V::url('/assets/icon.svg') ?>" alt="" width="28" height="28"><span>Mom Watch</span></a>
  <?php if ($tabs): ?><a class="help-link" href="<?= V::url('/hilfe') ?>" title="Hilfe" aria-label="Hilfe"><?= V::icon('help', 22) ?></a><?php endif; ?>
  <?php if (!empty($me['name']) && $tabs): ?><a class="me" href="<?= V::url('/handy') ?>" title="<?= V::e($me['name']) ?>"><?= V::initial($me['name']) ?></a><?php endif; ?>
</header>
<main>
  <?php if (!empty($ok)): ?><div class="toast" role="status"><?= V::icon('check-circle') ?><span><?= V::e($ok) ?></span></div><?php endif; ?>
  <?= $content ?>
  <?php if (empty($simple)): ?><p class="muted small" style="text-align:center;margin:28px 0 8px;opacity:.7"><a href="<?= V::url('/start') ?>">Webseite</a> · <a href="<?= V::url('/statistik') ?>">Statistik</a> · <a href="<?= V::url('/hilfe') ?>">Hilfe</a><?php $don = \MomWatch\Site::donate(); if ($don): ?> · <a href="<?= V::e($don['url']) ?>" target="_blank" rel="noopener" title="<?= V::e($don['text']) ?>">☕ Unterstützen</a><?php endif; ?> · Mom Watch <?= V::e(MW_RELEASE) ?> · <?= V::e(MW_VERSION) ?></p><?php endif; ?>
</main>
<script>
// Teilen-Knopf: Teilen-Menü des Handys (WhatsApp, Signal, SMS …), sonst WhatsApp-Link. Entschlüsselten Tour-Link anhängen.
document.addEventListener('click',function(ev){var a=ev.target.closest&&ev.target.closest('a[data-share]');if(!a)return;var t=a.getAttribute('data-share'),card=a.closest('.card'),l=card&&card.querySelector('a[data-tour]');if(l&&t.indexOf(l.href)<0)t+='\nTour: '+l.href;if(navigator.share){ev.preventDefault();navigator.share({text:t}).catch(function(){});}else{a.href='https://wa.me/?text='+encodeURIComponent(t);}});
</script>
<?php if ($tabs): ?>
<script>
// Countdown bis zum Alarm (data-countdown = Unix-Zeit)
(function tick(){document.querySelectorAll('[data-countdown]').forEach(function(el){var s=Math.max(0,+el.dataset.countdown-Math.floor(Date.now()/1000));var t=s>0?Math.floor(s/60)+':'+String(s%60).padStart(2,'0'):'jetzt';if(el.dataset.t===t)return;var old=el.dataset.t||'';el.dataset.t=t;el.setAttribute('aria-label',t);if(t==='jetzt'||old.length!==t.length){el.textContent=t;return;}var c=el.querySelector('.cd');if(!c){c=document.createElement('span');c.className='cd';c.setAttribute('aria-hidden','true');el.textContent='';el.appendChild(c);}c.textContent='';for(var i=0;i<t.length;i++){var d=document.createElement('span');d.textContent=t[i];if(old[i]!==t[i]&&old!=='')d.className='roll';c.appendChild(d);}});setTimeout(tick,1000);})();
</script>
<nav class="tabs" aria-label="Bereiche">
  <?php foreach ($tabs as [$key, $href, $label, $icon]): ?>
    <a href="<?= V::url($href) ?>"<?= $tab === $key ? ' aria-current="page"' : '' ?>><?= V::icon($icon, 22) ?><span><?= V::e($label) ?></span></a>
  <?php endforeach; ?>
</nav>
<?php endif; ?>
</body>
</html>
