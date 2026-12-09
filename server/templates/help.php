<?php
use MomWatch\View as V;
use MomWatch\Help;
?>
<h1>Hilfe</h1>
<p class="lead">Häufige Fragen. Fehlt etwas? Frag unten direkt die Verwalter.</p>
<section class="card tight">
  <?php foreach (Help::FAQ as [$q, $a]): ?>
    <details class="faq"><summary><?= V::e($q) ?></summary><p class="muted"><?= V::e($a) ?></p></details>
  <?php endforeach; ?>
</section>
<h3>Frage stellen</h3>
<section class="card">
  <?= V::form('/hilfe', $me) ?>
    <textarea name="question" rows="3" maxlength="2000" required placeholder="Deine Frage …" style="width:100%"></textarea>
    <button class="btn block" style="margin-top:10px">Frage senden</button>
  </form>
</section>
<?php if ($mine): ?>
  <h3>Deine Fragen</h3>
  <?php foreach ($mine as $h): ?>
    <section class="card">
      <p><span class="chip" style="float:right;<?= $h['answer'] !== null ? 'color:var(--brand)' : 'color:var(--warn)' ?>"><?= $h['answer'] !== null ? '✓ erledigt' : 'offen' ?></span><strong><?= V::e($h['question']) ?></strong></p>
      <p class="muted small"><?= $h['answer'] !== null ? V::e($h['answer']) . ($h['by'] ? ' – ' . V::e($h['by']) : '') : 'Noch keine Antwort.' ?></p>
    </section>
  <?php endforeach; ?>
<?php endif; ?>
