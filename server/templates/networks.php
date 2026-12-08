<?php use MomWatch\View as V;
$roles = ['founder' => 'Gründer', 'moderator' => 'Moderator', 'member' => 'Mitglied']; ?>
<h1>Netzwerke</h1>
<p class="lead">Wer deine Unterwegs-Meldungen bekommt. Du kannst in mehreren Netzwerken sein, z. B. Familie und Wanderfreunde.</p>
<?php if ($networks): ?>
<section class="card tight">
  <ul class="list">
    <?php foreach ($networks as $n): ?>
      <li><a class="row" href="<?= V::url('/netzwerke/' . $n['id']) ?>">
        <span class="avatar"><?= V::icon('users', 20) ?></span>
        <div class="grow"><div class="t"><?= V::e($n['name']) ?></div>
          <div class="s"><?= (int) $n['size'] ?> <?= (int) $n['size'] === 1 ? 'Person' : 'Personen' ?> · du bist <?= V::e($roles[$n['role']] ?? $n['role']) ?></div></div>
        <span class="chev"><?= V::icon('chevron') ?></span>
      </a></li>
    <?php endforeach; ?>
  </ul>
</section>
<?php else: ?>
  <section class="card calm"><p style="margin:0">Du bist noch in keinem Netzwerk. Leg eins an oder lass dir einen Einladungs-Link schicken.</p></section>
<?php endif; ?>
<h3>Neues Netzwerk</h3>
<section class="card">
  <?= V::form('/netzwerke', $me) ?>
    <input type="hidden" name="do" value="create">
    <label>Name <span class="hint">z. B. „Wanderfreunde“, „WG“, „Laufgruppe“</span><input name="name" required maxlength="80"></label>
    <div class="form-actions"><button class="btn block"><?= V::icon('plus', 18) ?> Anlegen</button></div>
  </form>
  <p class="muted small">Du bist dann Gründer: Du lädst ein und kannst andere zu Moderatoren machen.</p>
</section>
