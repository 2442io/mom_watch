<?php use MomWatch\View as V; ?>
<p><a href="<?= V::url('/nachrichten') ?>">← Chat</a></p>
<h1><?= V::e($chat['name']) ?></h1>
<p class="muted small">🔒 Ende-zu-Ende verschlüsselt<?= $chat['kind'] === 'n' ? ' · alle im Netzwerk lesen mit' : '' ?>.</p>
<section style="display:flex;flex-direction:column;gap:8px;margin:12px 0">
<?php $day = ''; foreach ($messages as $g): $d = date('d.m.Y', $g['at']); if ($d !== $day): $day = $d; ?>
  <p class="muted small" style="text-align:center;margin:8px 0 0"><?= V::e($d) ?></p>
<?php endif; ?>
  <div id="m-<?= V::e($g['id']) ?>" style="max-width:82%;align-self:<?= $g['mine'] ? 'flex-end' : 'flex-start' ?>;background:<?= $g['mine'] ? 'var(--brand)' : 'var(--surface)' ?>;color:<?= $g['mine'] ? '#fff' : 'inherit' ?>;border:1px solid var(--line);border-radius:16px;padding:8px 12px">
    <?php if (!$g['mine'] && $chat['kind'] === 'n'): ?><b class="small" style="display:block"><?= V::e($g['from']) ?></b><?php endif; ?>
    <?php if (!empty($g['e2e'])): ?>
      <div data-e2e="<?= V::e($g['e2e']) ?>"<?= $g['file'] ? ' data-file-url="' . V::url('/nachrichten/' . $chat['key'] . '/datei/' . $g['file']['id']) . '"' : '' ?>><div class="e2e-file"></div><span class="e2e-text" style="white-space:pre-wrap;overflow-wrap:anywhere">🔒 …</span></div>
    <?php else: ?>
    <?php if ($g['file']): $furl = V::url('/nachrichten/' . $chat['key'] . '/datei/' . $g['file']['id']); ?>
      <?php if ($g['file']['image']): ?><a href="<?= $furl ?>" target="_blank" rel="noopener"><img src="<?= $furl ?>" alt="<?= V::e($g['file']['name']) ?>" loading="lazy" style="display:block;max-width:100%;max-height:320px;border-radius:10px;margin:2px 0 4px"></a>
      <?php else: ?><a href="<?= $furl ?>" style="color:inherit;font-weight:600">📎 <?= V::e($g['file']['name']) ?></a> <small style="opacity:.75"><?= V::e(number_format($g['file']['size'] / 1024 / 1024, 1, ',', '') ) ?> MB</small><?php endif; ?>
    <?php endif; ?>
    <?php if ($g['text'] !== ''): $big = preg_match('/^(?:\p{Extended_Pictographic}|\x{FE0F}|\x{200D}|\p{Emoji_Modifier}|\s){1,8}$/u', $g['text']); ?><span style="white-space:pre-wrap;overflow-wrap:anywhere<?= $big ? ';font-size:2.2em;line-height:1.2' : '' ?>"><?= V::e($g['text']) ?></span><?php endif; ?>
    <?php endif; ?>
    <small style="display:block;opacity:.7;text-align:right"><?= date('H:i', $g['at']) ?></small>
  </div>
  <?php /* Reaktionen: direkt an der Nachricht, antippen = eigene setzen/entfernen */ ?>
  <div class="reacts" style="align-self:<?= $g['mine'] ? 'flex-end' : 'flex-start' ?>">
    <?php foreach ($g['reactions'] ?? [] as $r): ?>
      <?= V::form('/nachrichten/' . $chat['key'], $me, ' class="react-f"') ?><input type="hidden" name="react" value="<?= V::e($g['id']) ?>"><input type="hidden" name="emoji" value="<?= V::e($r['emoji']) ?>">
        <button class="react<?= $r['mine'] ? ' mine' : '' ?>" title="<?= V::e(implode(', ', $r['names'])) ?>"><?= V::e($r['emoji']) ?><?= $r['count'] > 1 ? ' <small>' . (int) $r['count'] . '</small>' : '' ?></button></form>
    <?php endforeach; ?>
    <details class="react-add"><summary title="Reagieren">☺︎+</summary>
      <?= V::form('/nachrichten/' . $chat['key'], $me, ' class="react-pick"') ?><input type="hidden" name="react" value="<?= V::e($g['id']) ?>">
        <?php foreach (\MomWatch\Chat::REACTIONS as $e): ?><button name="emoji" value="<?= V::e($e) ?>"><?= $e ?></button><?php endforeach; ?></form>
    </details>
  </div>
<?php endforeach; ?>
<?php if (!$messages): ?><p class="muted">Noch keine Nachrichten. Schreib die erste.</p><?php endif; ?>
</section>
<?= V::form('/nachrichten/' . $chat['key'], $me, ' id="ende" data-e2e-chat="' . V::e($chat['key']) . '" enctype="multipart/form-data" style="display:flex;gap:8px;align-items:flex-end;flex-wrap:wrap"') ?>
  <label class="btn quiet" title="Foto oder Datei anhängen" style="margin:0;cursor:pointer">📎<input type="file" name="file" style="display:none" onchange="document.getElementById('fname').textContent=this.files[0]?this.files[0].name:''"></label>
  <textarea name="text" rows="2" maxlength="2000" placeholder="Nachricht" style="flex:1"></textarea>
  <button class="btn">Senden</button>
  <small id="fname" class="muted" style="flex-basis:100%"></small>
</form>
<script>
// Neue Nachrichten: alle 15 s neu laden, aber nur, solange nichts getippt ist
setInterval(function(){var t=document.querySelector('#ende textarea');var fi=document.querySelector('#ende input[type=file]');if(t&&t.value===''&&document.activeElement!==t&&!(fi&&fi.files.length))location.reload();},15000);
window.scrollTo(0,document.body.scrollHeight);
</script>
