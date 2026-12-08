<?php use MomWatch\View as V; ?>
<h1>Chat</h1>
<p class="muted small">Schreib deinem ganzen Netzwerk oder einer einzelnen Person.</p>
<section class="card" style="padding:0">
<?php foreach ($chats as $c): ?>
  <a href="<?= V::url('/nachrichten/' . $c['key']) ?>" style="display:flex;gap:12px;align-items:center;padding:14px 16px;border-bottom:1px solid var(--line);color:inherit;text-decoration:none">
    <span class="badge-ic" style="width:40px;height:40px;flex:none"><?= V::icon($c['kind'] === 'n' ? 'users' : 'message', 20) ?></span>
    <span style="flex:1;min-width:0">
      <b><?= V::e($c['name']) ?></b>
      <span class="muted small" style="display:block;white-space:nowrap;overflow:hidden;text-overflow:ellipsis"><?= $c['last'] === null ? ($c['kind'] === 'n' ? 'Nachricht an alle im Netzwerk' : 'Noch keine Nachrichten') : V::e(($c['last_from'] === '' ? 'Du: ' : $c['last_from'] . ': ') . $c['last']) ?></span>
    </span>
    <?php if ($c['unread']): ?><span class="tag" style="background:var(--brand);color:#fff;border-radius:999px;padding:2px 9px;font-weight:700"><?= (int) $c['unread'] ?></span><?php endif; ?>
  </a>
<?php endforeach; ?>
<?php if (!$chats): ?><p class="muted" style="padding:16px;margin:0">Sobald du in einem Netzwerk bist, kannst du hier schreiben.</p><?php endif; ?>
</section>
