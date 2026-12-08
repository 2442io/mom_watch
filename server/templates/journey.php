<?php use MomWatch\View as V; $pct = (int) round($journey['done'] * 100 / max(1, $journey['total'])); ?>
<h1>Einrichtung</h1>
<p class="lead"><?= $journey['next'] ? 'Ein paar Minuten, einmalig. Danach läuft alles von selbst.' : 'Alles erledigt. Mom Watch passt jetzt mit auf.' ?></p>
<section class="card">
  <div class="progress"><div class="bar"><i style="width:<?= $pct ?>%"></i></div><b><?= $journey['done'] ?>/<?= $journey['total'] ?></b></div>
  <ol class="steps">
    <?php $i = 0; foreach ($journey['steps'] as $s): $i++; $cur = $journey['next'] && $journey['next']['key'] === $s['key']; ?>
      <li class="<?= $s['done'] ? 'done' : ($cur ? 'current' : '') ?>">
        <span class="num"><?= $s['done'] ? V::icon('check', 16) : $i ?></span>
        <div class="grow">
          <div class="t"><?= V::e($s['title']) ?></div>
          <p class="s"><?= V::e($s['text']) ?></p>
          <a class="btn <?= $cur ? '' : 'quiet' ?> sm" href="<?= V::url($s['href']) ?>"><?= V::e($s['cta']) ?> <?= V::icon('chevron', 16) ?></a>
        </div>
      </li>
    <?php endforeach; ?>
  </ol>
</section>
<?php if (!$journey['next']): ?>
  <section class="card calm"><div class="hero"><div class="badge-ic"><?= V::icon('shield', 28) ?></div><div><h2>Bereit</h2>
    <p class="muted small">Wenn jemand aus deinen Netzwerken unterwegs ist, bekommst du eine Meldung. Meldet sich jemand nicht rechtzeitig zurück, gibt es einen Alarm mit Standort.</p></div></div></section>
<?php endif; ?>
<p class="muted small" style="margin:16px 4px">So funktioniert es: Wer losgeht, meldet „unterwegs“ – mit Link zur Tour und Rückkehrzeit. Einer aus dem Netzwerk tippt „Gesehen“, die anderen erfahren es. 15 Minuten vor Ende kommt eine Erinnerung zum Verlängern oder Beenden. Ist die Zeit um und niemand meldet sich innerhalb von 5 Minuten, bekommen alle einen Alarm mit Standort und Countdown.</p>
