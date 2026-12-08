<?php use MomWatch\View as V; ?>
<p><a href="<?= V::url('/nachrichten') ?>">← Chat</a></p>
<h1><?= V::e($chat['name']) ?></h1>
<?php if ($chat['kind'] === 'n'): ?><p class="muted small">Alle im Netzwerk lesen mit.</p><?php endif; ?>
<section style="display:flex;flex-direction:column;gap:8px;margin:12px 0">
<?php $day = ''; foreach ($messages as $g): $d = date('d.m.Y', $g['at']); if ($d !== $day): $day = $d; ?>
  <p class="muted small" style="text-align:center;margin:8px 0 0"><?= V::e($d) ?></p>
<?php endif; ?>
  <div style="max-width:82%;align-self:<?= $g['mine'] ? 'flex-end' : 'flex-start' ?>;background:<?= $g['mine'] ? 'var(--brand)' : 'var(--surface)' ?>;color:<?= $g['mine'] ? '#fff' : 'inherit' ?>;border:1px solid var(--line);border-radius:16px;padding:8px 12px">
    <?php if (!$g['mine'] && $chat['kind'] === 'n'): ?><b class="small" style="display:block"><?= V::e($g['from']) ?></b><?php endif; ?>
    <span style="white-space:pre-wrap;overflow-wrap:anywhere"><?= V::e($g['text']) ?></span>
    <small style="display:block;opacity:.7;text-align:right"><?= date('H:i', $g['at']) ?></small>
  </div>
<?php endforeach; ?>
<?php if (!$messages): ?><p class="muted">Noch keine Nachrichten. Schreib die erste.</p><?php endif; ?>
</section>
<?= V::form('/nachrichten/' . $chat['key'], $me, ' id="ende" style="display:flex;gap:8px;align-items:flex-end"') ?>
  <textarea name="text" rows="2" maxlength="2000" required placeholder="Nachricht" style="flex:1"></textarea>
  <button class="btn">Senden</button>
</form>
<script>
// Neue Nachrichten: alle 15 s neu laden, aber nur, solange nichts getippt ist
setInterval(function(){var t=document.querySelector('#ende textarea');if(t&&t.value===''&&document.activeElement!==t)location.reload();},15000);
window.scrollTo(0,document.body.scrollHeight);
</script>
