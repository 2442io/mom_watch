<?php
use MomWatch\View as V;
use MomWatch\Help;
?>
<h1>Hilfe</h1>
<p class="lead" data-faq-hide>Häufige Fragen. Tipp oben ein Stichwort ein, die Suche verzeiht Tippfehler.</p>
<div class="faq-search" id="faq-search" role="search" hidden>
  <?= V::icon('search', 24) ?>
  <input type="search" placeholder="Hilfe durchsuchen, z. B. „lautlos“" aria-label="Hilfe durchsuchen" autocomplete="off" enterkeyhint="search">
  <button type="button" class="faq-clear" aria-label="Suche löschen" hidden>✕</button>
</div>
<div id="faq-results" class="faq-results" aria-live="polite" hidden></div>
<section class="card tight" id="faq-list">
  <?php foreach (Help::FAQ as [$q, $a]): ?>
    <details class="faq"><summary><?= V::e($q) ?></summary><p class="muted"><?= V::e($a) ?></p></details>
  <?php endforeach; ?>
</section>
<script type="application/json" id="faq-synonyms"><?= json_encode(Help::synonyms(), JSON_UNESCAPED_UNICODE | JSON_HEX_TAG) ?></script>
<script src="<?= V::url('/assets/faq-search.js') ?>?v=<?= V::e(MW_VERSION . MW_RELEASE) ?>" defer></script>
<details class="card faq-ask" id="faq-ask" open>
  <summary>Nichts gefunden? Frage an die Verwalter senden</summary>
  <?= V::form('/hilfe', $me) ?>
    <textarea name="question" rows="3" maxlength="2000" required placeholder="Deine Frage …" style="width:100%"></textarea>
    <p class="muted small">Sie geht an die Verwalter deines Mom-Watch-Servers. Die Antwort kommt als Meldung und steht dann hier.</p>
    <button class="btn block" style="margin-top:10px">Frage senden</button>
  </form>
</details>
<?php if ($mine): ?>
  <div data-faq-hide>
  <h3>Deine Fragen</h3>
  <?php foreach ($mine as $h): ?>
    <section class="card">
      <p><span class="chip" style="float:right;<?= $h['answer'] !== null ? 'color:var(--brand)' : 'color:var(--warn)' ?>"><?= $h['answer'] !== null ? '✓ erledigt' : 'offen' ?></span><strong><?= V::e($h['question']) ?></strong></p>
      <p class="muted small"><?= $h['answer'] !== null ? V::e($h['answer']) . ($h['by'] ? ' – ' . V::e($h['by']) : '') : 'Noch keine Antwort.' ?></p>
    </section>
  <?php endforeach; ?>
  </div>
<?php endif; ?>
