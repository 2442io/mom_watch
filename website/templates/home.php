<?php use MomWatchWeb\Site as V;
$checks = [V::t('Kostenlos, ohne Abo'), V::t('Daten auf eigenem Server'), V::t('Android-App, iPhone über ntfy')];
$kpis = [
    [V::t('15 Min'), V::t('Erinnerung vor deinem Ende')],
    [V::t('5 Min'), V::t('Countdown bis zum Alarm')],
    [V::t('1 Tipp'), V::t('„Gesehen“ und alle wissen Bescheid')],
    ['0 €', V::t('keine einmaligen oder laufenden Kosten')],
];
$faq = [
    [V::t('Was kostet Mom Watch?'), V::t('Nichts. Die App läuft auf dem eigenen Server deiner Familie. Es gibt kein Abo, keine Werbung und keine Käufe in der App.')],
    [V::t('Wo liegen meine Daten?'), V::t('Auf dem Server des Betreibers dieser Seite, nicht bei einem großen Anbieter. Gespeichert wird nur, was für die Sicherheit nötig ist: wer wann wohin unterwegs ist und wer eine Meldung gesehen hat.')],
    [V::t('Funktioniert das auch am iPhone?'), V::t('Ja. iPhones bekommen Erinnerungen und Alarme über die kostenlose App ntfy. Die eigentliche Mom-Watch-App gibt es derzeit für Android.')],
    [V::t('Braucht Mama ein Konto?'), V::t('Nein. Du fügst sie im Netzwerk hinzu und tippst den sechsstelligen Code in ihr Handy. Sie sieht dann nur zwei große Knöpfe: „Ich gehe weg“ und „Bin zurück“.')],
    [V::t('Was passiert, wenn ich kein Netz habe?'), V::t('Dann meldest du dich zurück, sobald du wieder Empfang hast. Reicht die Zeit nicht, verlängerst du kurz vorher. Der Alarm kommt erst nach dem Countdown, wenn wirklich keine Rückmeldung da ist.')],
    [V::t('Sieht mein Netzwerk, wo ich gerade bin?'), V::t('Nur solange du unterwegs gemeldet bist. Dann sieht dein Netzwerk deinen aktuellen Standort, Ende-zu-Ende verschlüsselt. Sobald du zurück bist, endet das. Im Alltag verfolgt dich Mom Watch nicht.')],
    [V::t('Was ist der tägliche Check-in?'), V::t('Zu festen Zeiten, zum Beispiel um 9 und 20 Uhr, schiebt man einen Regler auf Grün, Gelb oder Rot. Bleibt die Meldung aus, erfährt es das Netzwerk, und später kommt ein Alarm. Gut für alle, die allein leben.')],
    [V::t('Kann ich eigene Aktivitäten anlegen?'), V::t('Ja. Neben Wandern, Garten und Co. legst du mit „Eigenes …“ zum Beispiel „Auszeit“ oder „Schlafen“ mit eigenem Symbol an. Die App merkt sie sich.')],
    [V::t('Ist der Chat sicher?'), V::t('Ja, Ende-zu-Ende verschlüsselt: Nachrichten, Fotos, Dateien, Tour-Links und Standorte können nur die Handys und Browser im Netzwerk lesen, nicht der Server. Die Benachrichtigung am Handy zeigt keinen Inhalt.')],
    [V::t('Wie kommen neue Versionen aufs Handy?'), V::t('Die App sucht selbst nach Updates und installiert sie mit einem Tipp. Der Server holt sich neue App-Versionen automatisch.')],
    [V::t('Kann ich in mehreren Netzwerken sein?'), V::t('Ja, zum Beispiel Familie, Freunde und die Wandergruppe. Bei jeder Meldung wählst du, wer Bescheid bekommt.')],
];
?>
<main>
<section class="hero">
  <div class="wrap hero-in">
    <div class="hero-copy">
      <a class="news-pill" href="#neu"><b><?= V::e(V::t('Neu')) ?></b> <?= V::e(V::t('Karte mit Route, lauter Alarm trotz Lautlos')) ?> →</a>
      <p class="badge"><?= V::icon('heart', 16) ?> <?= V::e(V::setting($s, 'badge')) ?></p>
      <h1><?= V::e(V::setting($s, 'title1')) ?><br><span class="grad-text"><?= V::e(V::setting($s, 'title2')) ?></span></h1>
      <p class="lead"><?= V::e(V::setting($s, 'lead')) ?></p>
      <div class="cta">
        <?php if ($d['apk']): ?><a class="btn lg" href="<?= V::e($d['apk']['url']) ?>"><?= V::icon('download', 20) ?> <?= V::e(V::t('App für Android laden')) ?></a><?php endif; ?>
        <a class="btn lg <?= $d['apk'] ? 'ghost' : '' ?>" href="<?= V::e($d['backend'] . '/anmelden') ?>"><?= V::e(V::t('Anmelden')) ?></a>
      </div>
      <?php if ($d['apk']): ?><p class="apk-note"><?= V::e(V::t('Android-App')) ?> <?= V::e($d['apk']['release']) ?><?= !empty($d['apk']['size']) ? ' · ' . round($d['apk']['size'] / 1048576) . ' MB' : '' ?></p><?php endif; ?>
      <ul class="checks">
        <?php foreach ($checks as $c): ?><li><?= V::icon('check', 16) ?> <?= V::e($c) ?></li><?php endforeach; ?>
      </ul>
    </div>
    <div class="hero-art" aria-hidden="true">
      <div class="phone">
        <div class="screen">
          <div class="p-top"><img src="<?= V::asset('/icon.svg') ?>" alt="" width="22" height="22"><b><?= V::e(V::t('Hallo Anna')) ?></b></div>
          <div class="p-card mine">
            <div class="p-row"><span class="p-ic"><?= V::icon('map', 18) ?></span><div><b><?= V::e(V::t('Wandern · Schneeberg')) ?></b><small><?= V::e(V::t('bis 17:30 zurück')) ?></small></div></div>
            <div class="p-bar"><i></i></div>
            <div class="p-row between"><small><?= V::e(V::t('noch')) ?> <b class="js-left">2:14</b> <?= V::e(V::t('h')) ?></small><small><?= V::e(V::t('Familie, Freunde')) ?></small></div>
            <span class="p-btn"><?= V::e(V::t('Bin zurück')) ?></span>
          </div>
          <div class="p-card">
            <div class="p-row"><span class="av">M</span><div><b><?= V::e(V::t('Mama · Einkaufen')) ?></b><small><?= V::e(V::t('zurück bis 11:30')) ?></small></div><span class="ok"><?= V::icon('check-circle', 18) ?></span></div>
          </div>
          <div class="p-card warn">
            <div class="p-row"><span class="av">P</span><div><b><?= V::e(V::t('Paul · Radtour')) ?></b><small><?= V::e(V::t('Alarm in')) ?> <span class="js-cd">4:59</span></small></div></div>
            <span class="p-btn quiet"><?= V::e(V::t('Gesehen')) ?></span>
          </div>
          <div class="p-tabs"><i class="on"></i><i></i><i></i><i></i></div>
        </div>
      </div>
    </div>
  </div>
</section>

<section class="wrap kpis" aria-label="<?= V::e(V::t('Auf einen Blick')) ?>">
  <?php foreach ($kpis as $i => [$n, $t]): ?>
    <div class="kpi<?= $i === 0 ? ' big' : '' ?>"><b><?= V::e($n) ?></b><span><?= V::e($t) ?></span></div>
  <?php endforeach; ?>
</section>

<section class="wrap news" id="neu">
  <p class="eyebrow center"><?= V::e(V::t('Neu in der App')) ?></p>
  <h2 class="center"><?= V::e(V::t('Das ist neu')) ?></h2>
  <div class="news-grid">
    <?php $gl = V::lang() === 'en' ? 'en' : 'de';
    foreach ([
        ['map', '0.26', '🗺️', V::t('Karte mit Route'), V::t('Wo ist jemand gerade, und welchen Weg ist er gegangen? Die Karte zeigt es direkt in der App, mit OpenStreetMap statt Google. Nur während der Tour, verschlüsselt.')],
        ['loud', '0.25', '🔔', V::t('Lauter Alarm trotz Lautlos'), V::t('Ein Alarm klingelt auf Android laut, auch wenn das Handy auf lautlos steht oder „Nicht stören“ an ist. Die App prüft, ob alles richtig eingestellt ist.')],
        ['confirm', '0.25', '👍', V::t('„Gesehen“ direkt aus der Meldung'), V::t('Meldung antippen, und die App öffnet gleich „Bitte bestätigen“. Oder in der Meldung selbst auf „Gesehen“ oder „Ich kümmere mich“ tippen.')],
        ['mama', '0.25', '👵', V::t('Einfache App, groß und mit „Nochmal erinnern“'), V::t('Für Mama ist alles groß und gut lesbar. Hat noch niemand bestätigt, erinnert ein Tipp alle noch einmal mit Ton.')],
    ] as [$k, $ver, $ic, $title, $text]): ?>
      <article class="news-card">
        <div class="news-shot"><img src="<?= V::asset('/shot-' . $k . '-' . $gl . '.webp') ?>" alt="<?= V::e($title) ?>" width="420" height="909" loading="lazy"></div>
        <div class="news-copy">
          <p class="news-tag"><?= V::e(V::t('Neu')) ?> · <?= V::e($ver) ?></p>
          <h3><span aria-hidden="true"><?= $ic ?></span> <?= V::e($title) ?></h3>
          <p><?= V::e($text) ?></p>
        </div>
      </article>
    <?php endforeach; ?>
  </div>
</section>

<section class="wrap feature" id="funktionen">
  <div class="f-copy">
    <p class="eyebrow"><?= V::e(V::t('Unterwegs melden')) ?></p>
    <h2><?= V::e(V::t('Zwei Klicks, und alle wissen, wo du bist.')) ?></h2>
    <ul class="bul">
      <li><?= V::e(V::t('Aktivität wählen: Wandern, Rad, Garten, Einkaufen, Reise oder eine eigene wie „Auszeit“.')) ?></li>
      <li><?= V::e(V::t('Zeitfenster festlegen, jetzt oder später, mit +1, +3, +6 Stunden oder einer eigenen Dauer.')) ?></li>
      <li><?= V::e(V::t('Live-Standort und Route auf der Karte in der App, solange du unterwegs bist, verschlüsselt und nur für dein Netzwerk.')) ?></li>
      <li><?= V::e(V::t('Link zur Tour dazu, zum Beispiel von Komoot oder Bergfex.')) ?></li>
      <li><?= V::e(V::t('Wählen, welches Netzwerk Bescheid bekommt.')) ?></li>
    </ul>
  </div>
  <div class="f-art" aria-hidden="true">
    <div class="mock">
      <p class="m-label"><?= V::e(V::t('Was hast du vor?')) ?></p>
      <div class="chips"><span class="on"><?= V::icon('map', 16) ?> <?= V::e(V::t('Wandern')) ?></span><span><?= V::e(V::t('Rad')) ?></span><span><?= V::e(V::t('Einkaufen')) ?></span><span>🧘 <?= V::e(V::t('Auszeit')) ?></span><span>＋ <?= V::e(V::t('Eigenes')) ?></span></div>
      <p class="m-label"><?= V::e(V::t('Zurück bis')) ?></p>
      <div class="chips"><span>+1 h</span><span class="on">+3 h</span><span>+6 h</span><span>⏱ <?= V::e(V::t('Dauer')) ?></span></div>
      <p class="m-label"><?= V::e(V::t('Wer bekommt Bescheid?')) ?></p>
      <div class="m-check on"><?= V::icon('check', 14) ?> <?= V::e(V::t('Familie')) ?> <small><?= V::e(V::t('4 Personen')) ?></small></div>
      <div class="m-check"><i></i> <?= V::e(V::t('Wandergruppe')) ?> <small><?= V::e(V::t('7 Personen')) ?></small></div>
    </div>
  </div>
</section>

<section class="wrap feature flip" id="check-in">
  <div class="f-copy">
    <p class="eyebrow"><?= V::e(V::t('Täglicher Check-in')) ?></p>
    <h2><?= V::e(V::t('Jeden Tag kurz Grün, Gelb oder Rot.')) ?></h2>
    <ul class="bul">
      <li><?= V::e(V::t('Zu festen Zeiten, zum Beispiel 9 und 20 Uhr, erinnert die App, bis eine Antwort kommt.')) ?></li>
      <li><?= V::e(V::t('Grün heißt alles gut. Gelb: „Bitte ruft mich an“. Rot: Alarm an alle mit Standort.')) ?></li>
      <li><?= V::e(V::t('Bleibt die Meldung aus, erfährt es das Netzwerk, später kommt ein Alarm.')) ?></li>
      <li><?= V::e(V::t('Im Reiter Check-in sehen alle, wie es heute allen geht.')) ?></li>
    </ul>
  </div>
  <div class="f-art" aria-hidden="true">
    <div class="mock daily">
      <p class="m-label"><?= V::e(V::t('Check-in heute')) ?></p>
      <div class="m-person"><span class="dot g"></span><b><?= V::e(V::t('Mama')) ?></b><small><?= V::e(V::t('9:02 · alles gut')) ?></small></div>
      <div class="m-person"><span class="dot y"></span><b>Paul</b><small><?= V::e(V::t('„Bitte ruft mich an“')) ?></small></div>
      <div class="m-person"><span class="dot o"></span><b>Anna</b><small><?= V::e(V::t('fällig um 20:00')) ?></small></div>
      <div class="m-slider"><i class="n"></i><i class="g"></i><i class="y"></i><i class="r"></i><span class="knob">👉</span></div>
      <p class="m-sub center"><?= V::e(V::t('Nach rechts schieben: Grün, Gelb oder Rot')) ?></p>
    </div>
  </div>
</section>

<section class="wrap feature">
  <div class="f-copy">
    <p class="eyebrow"><?= V::e(V::t('Erinnerung und Alarm')) ?></p>
    <h2><?= V::e(V::t('Erst eine leise Erinnerung, dann ein lauter Alarm.')) ?></h2>
    <ul class="bul">
      <li><?= V::e(V::t('15 Minuten vor deinem Ende fragt dich die App: zurück, verlängern oder abbrechen.')) ?></li>
      <li><?= V::e(V::t('Verlängern geht mit einem kurzen Grund, damit sich niemand Sorgen macht.')) ?></li>
      <li><?= V::e(V::t('Kommt nichts, läuft für dein Netzwerk ein Countdown von 5 Minuten.')) ?></li>
      <li><?= V::e(V::t('Danach Alarm an alle, mit deinem Link und den Notrufnummern 144, 133 und 112.')) ?></li>
    </ul>
  </div>
  <div class="f-art" aria-hidden="true">
    <div class="mock alarm">
      <p class="m-head"><?= V::icon('alert', 20) ?> <?= V::e(V::t('Paul ist überfällig')) ?></p>
      <p class="m-big"><?= V::e(V::t('Alarm in')) ?> <span class="js-cd">4:59</span></p>
      <p class="m-sub"><?= V::e(V::t('Radtour · Wienerwald · sollte um 16:00 zurück sein')) ?></p>
      <div class="m-btns"><span><?= V::e(V::t('Ich kümmere mich')) ?></span><span class="quiet"><?= V::e(V::t('Anrufen')) ?></span></div>
    </div>
  </div>
</section>

<section class="wrap feature flip">
  <div class="f-copy">
    <p class="eyebrow"><?= V::e(V::t('Netzwerke')) ?></p>
    <h2><?= V::e(V::t('Familie, Freunde, Wandergruppe. Jede Runde für sich.')) ?></h2>
    <ul class="bul">
      <li><?= V::e(V::t('Netzwerk gründen und per Link einladen, direkt aus der App.')) ?></li>
      <li><?= V::e(V::t('Gründer und Moderatoren verwalten, alle anderen sind einfach dabei.')) ?></li>
      <li><?= V::e(V::t('Einer tippt „Gesehen“, alle anderen wissen, dass sich jemand kümmert.')) ?></li>
      <li><?= V::e(V::t('Mama ohne Konto: ein Code, zwei große Knöpfe, fertig.')) ?></li>
    </ul>
  </div>
  <div class="f-art" aria-hidden="true">
    <div class="mock">
      <p class="m-label"><?= V::e(V::t('Familie')) ?></p>
      <div class="m-person"><span class="av">C</span><b>Christoph</b><small><?= V::e(V::t('Gründer')) ?></small></div>
      <div class="m-person"><span class="av">M</span><b><?= V::e(V::t('Mama')) ?></b><small><?= V::e(V::t('Handy gekoppelt')) ?></small></div>
      <div class="m-person"><span class="av">A</span><b>Anna</b><small><?= V::e(V::t('Moderatorin')) ?></small></div>
      <div class="m-person"><span class="av">P</span><b>Paul</b><small><?= V::e(V::t('Mitglied')) ?></small></div>
      <div class="m-invite"><?= V::icon('share', 16) ?> <?= V::e(V::t('Einladungs-Link teilen')) ?></div>
    </div>
  </div>
</section>

<section class="wrap feature" id="wetter">
  <div class="f-copy">
    <p class="eyebrow"><?= V::e(V::t('Jahreszeit und Wetter')) ?></p>
    <h2><?= V::e(V::t('Schirm mitnehmen? Die App sagt es dir.')) ?></h2>
    <ul class="bul">
      <li><?= V::e(V::t('Hinweis auf der Übersicht, wenn Regen, Schnee, Glätte, Gewitter, Sturm, Nebel oder Hitze kommt. Auch auf Mamas Handy, in großer Schrift.')) ?></li>
      <li><?= V::e(V::t('Die Statuskarte zeigt eine bewegte Landschaft je nach Jahreszeit: Tulpen im Frühling, Sonne im Sommer, Blätter im Herbst, Schneemann im Winter.')) ?></li>
      <li><?= V::e(V::t('Zu Advent, Silvester und Ostern mit Christbaum, Feuerwerk und Osterhase, und das echte Wetter liegt darüber.')) ?></li>
      <li><?= V::e(V::t('Kostenloser Wetterdienst Open-Meteo, nur der ungefähre Ort wird gesendet. Abschaltbar.')) ?></li>
    </ul>
  </div>
  <div class="f-art">
    <img class="f-shot" src="<?= V::asset('/shot-season-' . (V::lang() === 'en' ? 'en' : 'de') . '.webp') ?>" alt="<?= V::e(V::t('Statuskarte zu Weihnachten im Regen, im Frühling, im Sommer bei Hitze, im Herbst bei Sturm und im Winter bei Schnee')) ?>" width="420" height="909" loading="lazy">
  </div>
</section>

<section class="wrap feature">
  <div class="f-copy">
    <p class="eyebrow"><?= V::e(V::t('Statistik')) ?></p>
    <h2><?= V::e(V::t('Sehen, wie oft alles gut gegangen ist.')) ?></h2>
    <ul class="bul">
      <li><?= V::e(V::t('Touren, Stunden unterwegs und wie oft alle pünktlich zurück waren.')) ?></li>
      <li><?= V::e(V::t('Wie schnell das Netzwerk auf Alarme reagiert.')) ?></li>
      <li><?= V::e(V::t('Nach Woche, Wochentag, Person und Aktivität.')) ?></li>
      <li><?= V::e(V::t('Verlauf aller Touren nach Woche, Monat oder Jahr, ältere werden beim Scrollen nachgeladen.')) ?></li>
    </ul>
  </div>
  <div class="f-art" aria-hidden="true">
    <div class="mock">
      <div class="m-kpis"><div><b>42</b><small><?= V::e(V::t('Touren')) ?></small></div><div><b>96 %</b><small><?= V::e(V::t('pünktlich')) ?></small></div><div><b><?= V::e(V::t('3 Min')) ?></b><small><?= V::e(V::t('Reaktion')) ?></small></div></div>
      <div class="m-cols"><?php foreach ([40, 65, 30, 80, 55, 90, 70, 45] as $h): ?><i style="--h:<?= $h ?>%"></i><?php endforeach; ?></div>
      <p class="m-sub"><?= V::e(V::t('Touren pro Woche')) ?></p>
    </div>
  </div>
</section>

<section class="wrap gallery-sec" id="app">
  <p class="eyebrow center"><?= V::e(V::t('So sieht die App aus')) ?></p>
  <h2 class="center"><?= V::e(V::t('Ruhig, wenn alles gut ist. Deutlich, wenn nicht.')) ?></h2>
  <div class="gallery-wrap">
  <button class="g-nav prev" type="button" hidden aria-label="<?= V::e(V::t('Vorheriges Bild')) ?>">‹</button>
  <button class="g-nav next" type="button" hidden aria-label="<?= V::e(V::t('Nächstes Bild')) ?>">›</button>
  <div class="gallery" tabindex="0" aria-label="<?= V::e(V::t('Bilder der App')) ?>">
    <?php $gl = V::lang() === 'en' ? 'en' : 'de';
    foreach ([['home', V::t('Übersicht: wer unterwegs ist, mit Landschaft der Jahreszeit und Wetter-Hinweis')], ['map', V::t('Karte mit dem bisherigen Weg, nur während der Tour')], ['history', V::t('Verlauf nach Woche, Monat oder Jahr')], ['trip', V::t('Unterwegs melden: Aktivität, Zeit, Netzwerke')], ['chat', V::t('Chat mit Fotos, Dateien und Smileys')], ['help', V::t('Hilfe mit häufigen Fragen und direkter Frage an die Verwalter')]] as [$k, $cap]): ?>
      <figure><img src="<?= V::asset('/shot-' . $k . '-' . $gl . '.webp') ?>" alt="<?= V::e($cap) ?>" width="420" height="909" loading="lazy"><figcaption><?= V::e($cap) ?></figcaption></figure>
    <?php endforeach; ?>
  </div>
  </div>
  <div class="g-dots" hidden></div>
  <p class="g-hint" hidden><?= V::e(V::t('Mit den Pfeilen blättern oder mit der Maus ziehen')) ?></p>
</section>

<section class="wrap feature" id="chat">
  <div class="f-copy">
    <p class="eyebrow"><?= V::e(V::t('Chat')) ?></p>
    <h2><?= V::e(V::t('Kurz absprechen, ohne eine weitere App.')) ?></h2>
    <ul class="bul">
      <li><?= V::e(V::t('Ein Chat pro Netzwerk und direkte Nachrichten an einzelne Personen.')) ?></li>
      <li><?= V::e(V::t('Fotos aufnehmen oder aus der Galerie, Dateien wie die Tourenbeschreibung als PDF.')) ?></li>
      <li><?= V::e(V::t('Smileys mit einem Tipp, nur Smileys werden groß gezeigt.')) ?></li>
      <li><?= V::e(V::t('Auf Nachrichten reagieren: lange drücken und einen Smiley wählen, er hängt dann direkt an der Nachricht.')) ?></li>
      <li><?= V::e(V::t('Ende-zu-Ende verschlüsselt, Benachrichtigungen ohne Inhalt.')) ?></li>
    </ul>
  </div>
  <div class="f-art" aria-hidden="true">
    <div class="mock chat">
      <div class="b in"><b>Anna</b><?= V::e(V::t('Hier die Route für Samstag')) ?><span class="file"><?= V::icon('download', 16) ?> Hochschwab.pdf</span></div>
      <div class="b out"><?= V::e(V::t('Super, ich bin dabei!')) ?></div>
      <div class="rx"><span>❤️ 2</span><span class="mine">👍</span></div>
      <div class="b out emoji">👍🥾</div>
    </div>
  </div>
</section>

<section class="wrap minis" aria-label="<?= V::e(V::t('Mehr Sicherheit')) ?>">
  <div class="mini"><span class="mi">📍</span><b><?= V::e(V::t('Live-Standort mit Karte')) ?></b><p><?= V::e(V::t('Während einer Tour sieht dein Netzwerk auf einer Karte direkt in der App, wo du gerade bist und welchen Weg du gegangen bist, auch bei geschlossener App. Ohne Google, mit OpenStreetMap.')) ?></p></div>
  <div class="mini"><span class="mi">🔋</span><b><?= V::e(V::t('Akku-Warnung')) ?></b><p><?= V::e(V::t('Fällt ein Handy auf 15 %, wissen alle im Netzwerk Bescheid.')) ?></p></div>
  <div class="mini"><span class="mi">🏡</span><b><?= V::e(V::t('Alles auf einen Blick')) ?></b><p><?= V::e(V::t('Kleine Animationen zeigen, ob alle zu Hause sind oder wer wandert, radelt oder reist.')) ?></p></div>
  <div class="mini"><span class="mi">💬</span><b><?= V::e(V::t('Hilfe in der App')) ?></b><p><?= V::e(V::t('Häufige Fragen nachlesen oder eine eigene Frage an die Verwalter schicken.')) ?></p></div>
  <div class="mini"><span class="mi">⬆️</span><b><?= V::e(V::t('Immer aktuell')) ?></b><p><?= V::e(V::t('Updates kommen automatisch, ein Tipp zum Installieren.')) ?></p></div>
</section>

<section class="wrap steps-sec" id="so-gehts">
  <h2 class="center"><?= V::e(V::t('In drei Schritten startklar')) ?></h2>
  <ol class="steps3">
    <li><span class="n">1</span><b><?= V::e(V::t('App laden und anmelden')) ?></b><p><?= V::e(V::t('Android-App installieren oder im Browser anmelden. iPhone: ntfy dazu.')) ?></p></li>
    <li><span class="n">2</span><b><?= V::e(V::t('Netzwerk gründen')) ?></b><p><?= V::e(V::t('Familie oder Freunde per Link einladen, Mama mit einem Code koppeln.')) ?></p></li>
    <li><span class="n">3</span><b><?= V::e(V::t('Unterwegs melden')) ?></b><p><?= V::e(V::t('Vor dem Losgehen kurz Bescheid sagen, danach „Bin zurück“ tippen.')) ?></p></li>
  </ol>
</section>

<section class="wrap faq" id="fragen">
  <h2 class="center"><?= V::e(V::t('Gut zu wissen')) ?></h2>
  <?php foreach ($faq as [$q, $a]): ?>
    <details><summary><?= V::e($q) ?><span class="plus" aria-hidden="true"></span></summary><div class="ans"><p><?= V::e($a) ?></p></div></details>
  <?php endforeach; ?>
</section>

<section class="wrap">
  <div class="cta-card">
    <h2><?= V::e(V::t('Bereit für den nächsten Ausflug?')) ?></h2>
    <p><?= V::e(V::t('Lade die App und sag beim nächsten Mal kurz Bescheid. Deine Familie wird es dir danken.')) ?></p>
    <div class="cta">
      <?php if ($d['apk']): ?><a class="btn lg light" href="<?= V::e($d['apk']['url']) ?>"><?= V::icon('download', 20) ?> <?= V::e(V::t('App für Android laden')) ?></a><?php endif; ?>
      <a class="btn lg outline" href="<?= V::e($d['backend'] . '/anmelden') ?>"><?= V::e(V::t('Anmelden')) ?></a>
    </div>
  </div>
</section>
<?php if ($s['donate_url'] !== ''): ?>
<section class="wrap donate" id="unterstuetzen">
  <h2 class="center">☕ <?= V::e(V::t('Mom Watch unterstützen')) ?></h2>
  <p class="center"><?= V::e($s['donate_text'] !== '' ? $s['donate_text'] : V::t('Mom Watch ist kostenlos und ohne Werbung. Wenn du magst, hilf mit, die Serverkosten zu decken. Danke!')) ?></p>
  <p class="center"><a class="btn lg" href="<?= V::e($s['donate_url']) ?>" target="_blank" rel="noopener"><?= V::e(V::t('Spenden')) ?></a></p>
</section>
<?php endif; ?>
</main>
