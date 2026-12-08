<?php use MomWatchWeb\Site as V;
$checks = ['Kostenlos, ohne Abo', 'Daten auf eigenem Server', 'Android-App, iPhone über ntfy'];
$kpis = [
    ['15 Min', 'Erinnerung vor deinem Ende'],
    ['5 Min', 'Countdown bis zum Alarm'],
    ['1 Tipp', '„Gesehen“ und alle wissen Bescheid'],
    ['0 €', 'keine Kosten, keine Werbung'],
];
$faq = [
    ['Was kostet Mom Watch?', 'Nichts. Die App läuft auf dem eigenen Server deiner Familie. Es gibt kein Abo, keine Werbung und keine Käufe in der App.'],
    ['Wo liegen meine Daten?', 'Auf dem Server des Betreibers dieser Seite, nicht bei einem großen Anbieter. Gespeichert wird nur, was für die Sicherheit nötig ist: wer wann wohin unterwegs ist und wer eine Meldung gesehen hat.'],
    ['Funktioniert das auch am iPhone?', 'Ja. iPhones bekommen Erinnerungen und Alarme über die kostenlose App ntfy. Die eigentliche Mom-Watch-App gibt es derzeit für Android.'],
    ['Braucht Mama ein Konto?', 'Nein. Du fügst sie im Netzwerk hinzu und tippst den sechsstelligen Code in ihr Handy. Sie sieht dann nur zwei große Knöpfe: „Ich gehe weg“ und „Bin zurück“.'],
    ['Was passiert, wenn ich kein Netz habe?', 'Dann meldest du dich zurück, sobald du wieder Empfang hast. Reicht die Zeit nicht, verlängerst du kurz vorher. Der Alarm kommt erst nach dem Countdown, wenn wirklich keine Rückmeldung da ist.'],
    ['Sieht mein Netzwerk, wo ich gerade bin?', 'Nein. Mom Watch verfolgt dich nicht. Dein Netzwerk sieht nur, was du selbst angibst, zum Beispiel einen Link zur Wandertour.'],
    ['Kann ich in mehreren Netzwerken sein?', 'Ja, zum Beispiel Familie, Freunde und die Wandergruppe. Bei jeder Meldung wählst du, wer Bescheid bekommt.'],
];
?>
<main>
<section class="hero">
  <div class="wrap hero-in">
    <div class="hero-copy">
      <p class="badge"><?= V::icon('heart', 16) ?> <?= V::e($s['badge']) ?></p>
      <h1><?= V::e($s['title1']) ?><br><span class="grad-text"><?= V::e($s['title2']) ?></span></h1>
      <p class="lead"><?= V::e($s['lead']) ?></p>
      <div class="cta">
        <?php if ($d['apk']): ?><a class="btn lg" href="<?= V::e($d['apk']['url']) ?>"><?= V::icon('download', 20) ?> App für Android laden</a><?php endif; ?>
        <a class="btn lg <?= $d['apk'] ? 'ghost' : '' ?>" href="<?= V::e($d['backend'] . '/anmelden') ?>">Anmelden</a>
      </div>
      <?php if ($d['apk']): ?><p class="apk-note">Android-App <?= V::e($d['apk']['release']) ?><?= !empty($d['apk']['size']) ? ' · ' . round($d['apk']['size'] / 1048576) . ' MB' : '' ?></p><?php endif; ?>
      <ul class="checks">
        <?php foreach ($checks as $c): ?><li><?= V::icon('check', 16) ?> <?= V::e($c) ?></li><?php endforeach; ?>
      </ul>
    </div>
    <div class="hero-art" aria-hidden="true">
      <div class="phone">
        <div class="screen">
          <div class="p-top"><img src="<?= V::url('/assets/icon.svg') ?>" alt="" width="22" height="22"><b>Hallo Anna</b></div>
          <div class="p-card mine">
            <div class="p-row"><span class="p-ic"><?= V::icon('map', 18) ?></span><div><b>Wandern · Schneeberg</b><small>bis 17:30 zurück</small></div></div>
            <div class="p-bar"><i></i></div>
            <div class="p-row between"><small>noch <b class="js-left">2:14</b> h</small><small>Familie, Freunde</small></div>
            <span class="p-btn">Bin zurück</span>
          </div>
          <div class="p-card">
            <div class="p-row"><span class="av">M</span><div><b>Mama · Einkaufen</b><small>zurück bis 11:30</small></div><span class="ok"><?= V::icon('check-circle', 18) ?></span></div>
          </div>
          <div class="p-card warn">
            <div class="p-row"><span class="av">P</span><div><b>Paul · Radtour</b><small>Alarm in <span class="js-cd">4:59</span></small></div></div>
            <span class="p-btn quiet">Gesehen</span>
          </div>
          <div class="p-tabs"><i class="on"></i><i></i><i></i><i></i></div>
        </div>
      </div>
    </div>
  </div>
</section>

<section class="wrap kpis" aria-label="Auf einen Blick">
  <?php foreach ($kpis as $i => [$n, $t]): ?>
    <div class="kpi<?= $i === 0 ? ' big' : '' ?>"><b><?= V::e($n) ?></b><span><?= V::e($t) ?></span></div>
  <?php endforeach; ?>
</section>

<section class="wrap feature" id="funktionen">
  <div class="f-copy">
    <p class="eyebrow">Unterwegs melden</p>
    <h2>Zwei Tipps, und alle wissen, wo du bist.</h2>
    <ul class="bul">
      <li>Aktivität wählen: Wandern, Rad, Laufen, Einkaufen, Reise und mehr.</li>
      <li>Zeitfenster festlegen, jetzt oder später, mit +1, +3 oder +6 Stunden.</li>
      <li>Link zur Tour dazu, zum Beispiel von Komoot oder Bergfex.</li>
      <li>Wählen, welches Netzwerk Bescheid bekommt.</li>
    </ul>
  </div>
  <div class="f-art" aria-hidden="true">
    <div class="mock">
      <p class="m-label">Was hast du vor?</p>
      <div class="chips"><span class="on"><?= V::icon('map', 16) ?> Wandern</span><span><?= V::icon('run', 16) ?> Laufen</span><span>Rad</span><span>Einkaufen</span></div>
      <p class="m-label">Zurück bis</p>
      <div class="chips"><span>+1 h</span><span class="on">+3 h</span><span>+6 h</span></div>
      <p class="m-label">Wer bekommt Bescheid?</p>
      <div class="m-check on"><?= V::icon('check', 14) ?> Familie <small>4 Personen</small></div>
      <div class="m-check"><i></i> Wandergruppe <small>7 Personen</small></div>
    </div>
  </div>
</section>

<section class="wrap feature flip">
  <div class="f-copy">
    <p class="eyebrow">Erinnerung und Alarm</p>
    <h2>Erst eine leise Erinnerung, dann ein lauter Alarm.</h2>
    <ul class="bul">
      <li>15 Minuten vor deinem Ende fragt dich die App: zurück, verlängern oder abbrechen.</li>
      <li>Verlängern geht mit einem kurzen Grund, damit sich niemand Sorgen macht.</li>
      <li>Kommt nichts, läuft für dein Netzwerk ein Countdown von 5 Minuten.</li>
      <li>Danach Alarm an alle, mit deinem Link und den Notrufnummern 144, 133 und 112.</li>
    </ul>
  </div>
  <div class="f-art" aria-hidden="true">
    <div class="mock alarm">
      <p class="m-head"><?= V::icon('alert', 20) ?> Paul ist überfällig</p>
      <p class="m-big">Alarm in <span class="js-cd">4:59</span></p>
      <p class="m-sub">Radtour · Wienerwald · sollte um 16:00 zurück sein</p>
      <div class="m-btns"><span>Ich kümmere mich</span><span class="quiet">Anrufen</span></div>
    </div>
  </div>
</section>

<section class="wrap feature">
  <div class="f-copy">
    <p class="eyebrow">Netzwerke</p>
    <h2>Familie, Freunde, Wandergruppe. Jede Runde für sich.</h2>
    <ul class="bul">
      <li>Netzwerk gründen und per Link einladen, direkt aus der App.</li>
      <li>Gründer und Moderatoren verwalten, alle anderen sind einfach dabei.</li>
      <li>Einer tippt „Gesehen“, alle anderen wissen, dass sich jemand kümmert.</li>
      <li>Mama ohne Konto: ein Code, zwei große Knöpfe, fertig.</li>
    </ul>
  </div>
  <div class="f-art" aria-hidden="true">
    <div class="mock">
      <p class="m-label">Familie</p>
      <div class="m-person"><span class="av">C</span><b>Christoph</b><small>Gründer</small></div>
      <div class="m-person"><span class="av">M</span><b>Mama</b><small>Handy gekoppelt</small></div>
      <div class="m-person"><span class="av">A</span><b>Anna</b><small>Moderatorin</small></div>
      <div class="m-person"><span class="av">P</span><b>Paul</b><small>Mitglied</small></div>
      <div class="m-invite"><?= V::icon('share', 16) ?> Einladungs-Link teilen</div>
    </div>
  </div>
</section>

<section class="wrap feature flip">
  <div class="f-copy">
    <p class="eyebrow">Statistik</p>
    <h2>Sehen, wie oft alles gut gegangen ist.</h2>
    <ul class="bul">
      <li>Touren, Stunden unterwegs und wie oft alle pünktlich zurück waren.</li>
      <li>Wie schnell das Netzwerk auf Alarme reagiert.</li>
      <li>Nach Woche, Wochentag, Person und Aktivität.</li>
    </ul>
  </div>
  <div class="f-art" aria-hidden="true">
    <div class="mock">
      <div class="m-kpis"><div><b>42</b><small>Touren</small></div><div><b>96 %</b><small>pünktlich</small></div><div><b>3 Min</b><small>Reaktion</small></div></div>
      <div class="m-cols"><?php foreach ([40, 65, 30, 80, 55, 90, 70, 45] as $h): ?><i style="--h:<?= $h ?>%"></i><?php endforeach; ?></div>
      <p class="m-sub">Touren pro Woche</p>
    </div>
  </div>
</section>

<section class="wrap steps-sec" id="so-gehts">
  <h2 class="center">In drei Schritten startklar</h2>
  <ol class="steps3">
    <li><span class="n">1</span><b>App laden und anmelden</b><p>Android-App installieren oder im Browser anmelden. iPhone: ntfy dazu.</p></li>
    <li><span class="n">2</span><b>Netzwerk gründen</b><p>Familie oder Freunde per Link einladen, Mama mit einem Code koppeln.</p></li>
    <li><span class="n">3</span><b>Unterwegs melden</b><p>Vor dem Losgehen kurz Bescheid sagen, danach „Bin zurück“ tippen.</p></li>
  </ol>
</section>

<section class="wrap faq" id="fragen">
  <h2 class="center">Gut zu wissen</h2>
  <?php foreach ($faq as [$q, $a]): ?>
    <details><summary><?= V::e($q) ?><span class="plus" aria-hidden="true"></span></summary><div class="ans"><p><?= V::e($a) ?></p></div></details>
  <?php endforeach; ?>
</section>

<section class="wrap">
  <div class="cta-card">
    <h2>Bereit für den nächsten Ausflug?</h2>
    <p>Lade die App und sag beim nächsten Mal kurz Bescheid. Deine Familie wird es dir danken.</p>
    <div class="cta">
      <?php if ($d['apk']): ?><a class="btn lg light" href="<?= V::e($d['apk']['url']) ?>"><?= V::icon('download', 20) ?> App für Android laden</a><?php endif; ?>
      <a class="btn lg outline" href="<?= V::e($d['backend'] . '/anmelden') ?>">Anmelden</a>
    </div>
  </div>
</section>
</main>
