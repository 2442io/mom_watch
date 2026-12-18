<?php use MomWatchWeb\Site as V;
$faq = [
    [V::t('Was kostet Mom Watch?'), V::t('Nichts. Die App läuft auf dem eigenen Server deiner Familie. Es gibt kein Abo, keine Werbung und keine Käufe in der App.')],
    [V::t('Wo liegen meine Daten?'), V::t('Auf dem Server des Betreibers dieser Seite, nicht bei einem großen Anbieter. Gespeichert wird nur, was für die Sicherheit nötig ist: wer wann wohin unterwegs ist und wer eine Meldung gesehen hat.')],
    [V::t('Funktioniert das auch am iPhone?'), V::t('Ja. Auf dem iPhone gibt es Mom Watch als Web-App: in Safari „Zum Home-Bildschirm“ wählen, dann kommen Erinnerungen, Alarme und Nachrichten als Push (ab iOS 16.4). Für laute Alarme trotz „Nicht stören“ zusätzlich die kostenlose App ntfy.')],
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
<?php $gl = V::lang() === 'en' ? 'en' : 'de'; ?>
<main>
<section class="hero">
  <div class="topo" aria-hidden="true"></div>
  <div class="wrap hero-in">
    <div class="hero-copy">
      <a class="news-pill" href="#neu"><b><?= V::e(V::t('Neu')) ?></b> <?= V::e(V::t('Schritte und Akku pro Tour, Web-App fürs iPhone')) ?> <?= V::icon('arrow-right', 16) ?></a>
      <p class="kicker"><?= V::icon('heart', 16) ?> <?= V::e(V::setting($s, 'badge')) ?></p>
      <h1><?= V::e(V::setting($s, 'title1')) ?> <em><?= V::e(V::setting($s, 'title2')) ?></em></h1>
      <p class="lead"><?= V::e(V::setting($s, 'lead')) ?></p>
      <div class="cta">
        <?php if ($d['apk']): ?><a class="btn lg" href="<?= V::e($d['apk']['url']) ?>"><?= V::icon('download', 20) ?> <?= V::e(V::t('App für Android laden')) ?></a><?php endif; ?>
        <a class="btn lg <?= $d['apk'] ? 'ghost' : '' ?>" href="<?= V::e($d['backend'] . '/anmelden') ?>"><?= V::e(V::t('Anmelden')) ?> <?= V::icon('arrow-right', 18) ?></a>
      </div>
      <?php if ($d['apk']): ?><p class="apk-note"><?= V::icon('android', 16) ?> <?= V::e(V::t('Android-App')) ?> <?= V::e($d['apk']['release']) ?><?= !empty($d['apk']['size']) ? ' · ' . round($d['apk']['size'] / 1048576) . ' MB' : '' ?> · <?= V::icon('apple', 16) ?> <?= V::e(V::t('iPhone als Web-App')) ?></p><?php endif; ?>
    </div>
    <div class="hero-art">
      <div class="halo" aria-hidden="true"></div>
      <div class="device demo">
        <div class="demo-track" tabindex="0" role="group" aria-roledescription="<?= V::e(V::t('Karussell')) ?>" aria-label="<?= V::e(V::t('Die App zum Ausprobieren: wischen oder antippen')) ?>">
          <?php foreach ([['home', V::t('Übersicht: wer unterwegs ist, mit Landschaft der Jahreszeit und Wetter-Hinweis')], ['trip', V::t('Unterwegs melden: Aktivität, Zeit, Netzwerke')], ['map', V::t('Karte mit dem bisherigen Weg, nur während der Tour')], ['confirm', V::t('„Gesehen“ direkt aus der Meldung')], ['chat', V::t('Chat mit Fotos, Dateien und Smileys')], ['mama', V::t('Fokus Mode: große Schrift, Check-in und Notruf-Knopf')]] as $i => [$k, $cap]): ?>
            <img src="<?= V::asset('/shot-' . $k . '-' . $gl . '.webp') ?>" alt="<?= V::e($cap) ?>" data-cap="<?= V::e($cap) ?>" width="420" height="909"<?= $i === 0 ? ' fetchpriority="high"' : ' loading="lazy"' ?> draggable="false">
          <?php endforeach; ?>
        </div>
      </div>
      <div class="demo-ui"><p class="demo-cap" aria-live="polite"></p><div class="demo-dots"></div><p class="demo-hint"><?= V::icon('arrow-right', 14) ?> <?= V::e(V::t('Wischen oder antippen')) ?></p></div>
      <div class="float f1" aria-hidden="true"><span class="fi ok"><?= V::icon('check', 18) ?></span><div><b><?= V::e(V::t('Anna ist zurück')) ?></b><small><?= V::e(V::t('Wandern · Schneeberg · 17:24')) ?></small></div></div>
      <div class="float f2" aria-hidden="true"><span class="fi dotg"></span><div><b><?= V::e(V::t('Mama · Check-in')) ?></b><small><?= V::e(V::t('9:02 · alles gut')) ?></small></div></div>
      <div class="float f3" aria-hidden="true"><span class="fi warn"><?= V::icon('bell', 18) ?></span><div><b><?= V::e(V::t('Paul · Radtour')) ?></b><small><?= V::e(V::t('Alarm in')) ?> <span class="js-cd">4:59</span></small></div><span class="fbtn"><?= V::e(V::t('Gesehen')) ?></span></div>
    </div>
  </div>
  <div class="wrap">
    <ul class="trust" aria-label="<?= V::e(V::t('Auf einen Blick')) ?>">
      <li><?= V::icon('lock', 20) ?><span><b><?= V::e(V::t('Ende-zu-Ende verschlüsselt')) ?></b><?= V::e(V::t('Chat, Fotos und Standort')) ?></span></li>
      <li><?= V::icon('server', 20) ?><span><b><?= V::e(V::t('Daten auf eigenem Server')) ?></b><?= V::e(V::t('nicht bei einem großen Anbieter')) ?></span></li>
      <li><?= V::icon('heart', 20) ?><span><b><?= V::e(V::t('Kostenlos, ohne Abo')) ?></b><?= V::e(V::t('keine Werbung, keine Käufe')) ?></span></li>
      <li><?= V::icon('globe', 20) ?><span><b>Made in Austria</b><?= V::e(V::t('Deutsch und Englisch')) ?></span></li>
    </ul>
  </div>
</section>

<section class="wrap news" id="neu">
  <div class="sec-head">
    <p class="eyebrow"><?= V::e(V::t('Neu in der App')) ?></p>
    <h2><?= V::e(V::t('Das ist neu')) ?></h2>
  </div>
  <div class="news-grid">
    <?php foreach ([
        ['schritte', '0.36', V::t('Schritte und Akku'), V::t('Jede Tour zeigt, wie viele Schritte es waren und wie viel Akku sie gekostet hat. Dazu Schritte pro Tag, Woche, Monat und Jahr, für dich und dein Netzwerk, mit Rangliste. Gezählt wird nur unterwegs, mit der Android-App.')],
        ['webapp', '0.34', V::t('Web-App fürs iPhone'), V::t('Kein Android? Mom Watch kommt als Web-App auf den Home-Bildschirm des iPhones, mit Push für Erinnerungen, Alarme und Chat. Einchecken, unterwegs melden und die Karte gibt es dort auch. Ohne App Store.')],
        ['weg', '0.33', V::t('Weg nachgehen'), V::t('Im Verlauf zeigt die Karte den ganzen Weg einer Tour, 90 Tage lang. Mit dem eigenen Standort geht man ihn direkt in der App nach, oder schickt ihn an Google Maps oder als GPX-Datei an Komoot.')],
        ['einfach', '0.30', V::t('Fokus Mode im Browser'), V::t('Kein Android-Handy? Die großen Knöpfe gibt es jetzt auch im Browser, am Tablet, Computer oder iPhone. Einmal den Code eingeben, fertig.')],
    ] as $i => [$k, $ver, $title, $text]): ?>
      <article class="news-card n<?= $i ?>">
        <div class="news-copy">
          <p class="news-tag"><?= V::e(V::t('Neu')) ?> · <?= V::e($ver) ?></p>
          <h3><?= V::e($title) ?></h3>
          <p><?= V::e($text) ?></p>
        </div>
        <div class="news-shot"><img class="phone-img" data-lb="neu" src="<?= V::asset('/shot-' . $k . '-' . $gl . '.webp') ?>" alt="<?= V::e($title) ?>" width="420" height="909" loading="lazy"></div>
      </article>
    <?php endforeach; ?>
  </div>
</section>

<section class="wrap flow" id="ablauf">
  <div class="sec-head">
    <p class="eyebrow"><?= V::e(V::t('Erinnerung und Alarm')) ?></p>
    <h2><?= V::e(V::t('Was passiert, wenn sich jemand nicht meldet?')) ?></h2>
    <p class="sec-lead"><?= V::e(V::t('Erst eine leise Erinnerung, dann ein lauter Alarm.')) ?> <?= V::e(V::t('Niemand muss ständig nachfragen, und trotzdem bleibt niemand allein.')) ?></p>
  </div>
  <ol class="flow-steps">
    <li>
      <span class="when"><?= V::e(V::t('Vor dem Losgehen')) ?></span>
      <span class="node"><?= V::icon('map', 20) ?></span>
      <b><?= V::e(V::t('Kurz Bescheid sagen')) ?></b>
      <p><?= V::e(V::t('Aktivität, Rückkehrzeit und wer Bescheid bekommt. Zwei Tipps.')) ?></p>
      <div class="chip"><?= V::e(V::t('Wandern · Schneeberg')) ?> · <?= V::e(V::t('bis 17:30 zurück')) ?></div>
    </li>
    <li>
      <span class="when"><?= V::e(V::t('15 Min vorher')) ?></span>
      <span class="node"><?= V::icon('clock', 20) ?></span>
      <b><?= V::e(V::t('Leise Erinnerung')) ?></b>
      <p><?= V::e(V::t('15 Minuten vor deinem Ende fragt dich die App: zurück, verlängern oder abbrechen.')) ?></p>
      <div class="chip"><?= V::e(V::t('Bin zurück')) ?> · <?= V::e(V::t('Verlängern')) ?></div>
    </li>
    <li class="amber">
      <span class="when"><?= V::e(V::t('Zeit ist um')) ?></span>
      <span class="node"><?= V::icon('users', 20) ?></span>
      <b><?= V::e(V::t('Countdown für dein Netzwerk')) ?></b>
      <p><?= V::e(V::t('Kommt nichts, läuft für dein Netzwerk ein Countdown von 5 Minuten.')) ?> <?= V::e(V::t('Einer tippt „Gesehen“, alle wissen Bescheid.')) ?></p>
      <div class="chip"><?= V::e(V::t('Alarm in')) ?> <span class="js-cd">4:59</span></div>
    </li>
    <li class="red">
      <span class="when"><?= V::e(V::t('5 Min später')) ?></span>
      <span class="node"><?= V::icon('alert', 20) ?></span>
      <b><?= V::e(V::t('Alarm an alle')) ?></b>
      <p><?= V::e(V::t('Danach Alarm an alle, mit deinem Link und den Notrufnummern 144, 133 und 112.')) ?></p>
      <div class="chip"><?= V::e(V::t('Ich kümmere mich')) ?></div>
    </li>
  </ol>
</section>

<section class="wrap parents" id="fokus">
  <span id="pensionisten" aria-hidden="true"></span>
  <div class="parents-card">
    <div class="topo soft" aria-hidden="true"></div>
    <div class="p-copy">
      <p class="eyebrow"><?= V::e(V::t('Fokus Mode')) ?></p>
      <h2><?= V::e(V::t('Alles größer. Alles einfacher.')) ?></h2>
      <p class="sec-lead"><?= V::e(V::t('Für Mama, Papa, Oma und Opa gibt es eine eigene, einfache App: ohne Konto, ohne Passwort, ohne kleine Schrift. Jemand aus der Familie koppelt das Handy einmal mit einem Code, fertig.')) ?></p>
      <ul class="ticks">
        <li><?= V::e(V::t('Schrift und Symbole auf jeder Seite um 40 % größer, die Knöpfe groß und gut zu treffen.')) ?></li>
        <li><?= V::e(V::t('Nur das Wichtigste: „Ich gehe weg“, „Bin zurück“ und der tägliche Check-in.')) ?></li>
        <li><?= V::e(V::t('Ein großer Notruf-Knopf, der alle im Netzwerk mit Standort alarmiert.')) ?></li>
        <li><?= V::e(V::t('Hat noch niemand bestätigt, erinnert ein Tipp alle noch einmal mit Ton.')) ?></li>
        <li><?= V::e(V::t('Die Familie richtet alles ein und hilft aus der Ferne, Mama muss nichts einstellen.')) ?></li>
        <li><?= V::e(V::t('Auch ohne App: dieselben großen Knöpfe im Browser, zum Beispiel am Tablet. Code eingeben, fertig.')) ?></li>
      </ul>
      <a class="link-arrow dark" href="<?= V::e($d['backend'] . '/einfach') ?>"><?= V::e(V::t('Fokus Mode im Browser öffnen')) ?> <?= V::icon('arrow-right', 16) ?></a>
    </div>
    <div class="p-art">
      <div class="device sm"><img data-lb="pens" src="<?= V::asset('/shot-mama-' . $gl . '.webp') ?>" alt="<?= V::e(V::t('Fokus Mode: große Schrift, Check-in und Notruf-Knopf')) ?>" width="420" height="909" loading="lazy"></div>
      <span class="big-badge" aria-hidden="true">A<b>A</b></span>
    </div>
  </div>
</section>

<section class="wrap daily-sec" id="check-in">
  <div class="tile wide daily-tile">
    <div class="t-copy">
      <p class="eyebrow"><?= V::e(V::t('Täglicher Check-in')) ?></p>
      <h3><?= V::e(V::t('Jeden Tag kurz Grün, Gelb oder Rot.')) ?></h3>
      <ul class="ticks sm">
        <li><?= V::e(V::t('Zu festen Zeiten, zum Beispiel 9 und 20 Uhr, erinnert die App, bis eine Antwort kommt.')) ?></li>
        <li><?= V::e(V::t('Grün heißt alles gut. Gelb: „Bitte ruft mich an“. Rot: Alarm an alle mit Standort.')) ?></li>
        <li><?= V::e(V::t('Bleibt die Meldung aus, erfährt es das Netzwerk, später kommt ein Alarm.')) ?></li>
        <li><?= V::e(V::t('Im Reiter Check-in sehen alle, wie es heute allen geht.')) ?></li>
      </ul>
    </div>
    <div class="mock daily" aria-hidden="true">
      <p class="m-label"><?= V::e(V::t('Check-in heute')) ?></p>
      <div class="m-person"><span class="dot g"></span><b><?= V::e(V::t('Mama')) ?></b><small><?= V::e(V::t('9:02 · alles gut')) ?></small></div>
      <div class="m-person"><span class="dot y"></span><b>Paul</b><small><?= V::e(V::t('„Bitte ruft mich an“')) ?></small></div>
      <div class="m-person"><span class="dot o"></span><b>Anna</b><small><?= V::e(V::t('fällig um 20:00')) ?></small></div>
      <div class="m-slider"><i class="n"></i><i class="g"></i><i class="y"></i><i class="r"></i><span class="knob">👉</span></div>
      <p class="m-sub center"><?= V::e(V::t('Nach rechts schieben: Grün, Gelb oder Rot')) ?></p>
    </div>
  </div>
</section>

<section class="wrap web-sec" id="web">
  <div class="sec-head">
    <p class="eyebrow"><?= V::e(V::t('App oder Browser')) ?></p>
    <h2><?= V::e(V::t('Geht auch ganz ohne App.')) ?></h2>
    <p class="sec-lead"><?= V::e(V::t('Mom Watch läuft auch im Browser, am Computer, Tablet oder iPhone. Einfach anmelden und loslegen.')) ?></p>
  </div>
  <ul class="ways">
    <li><span class="ti"><?= V::icon('android', 22) ?></span><b><?= V::e(V::t('Android-App')) ?></b><p><?= V::e(V::t('Mit Meldungen, lautem Alarm trotz Lautlos, Karte und Fokus Mode.')) ?></p></li>
    <li><span class="ti"><?= V::icon('apple', 22) ?></span><b>iPhone</b><p><?= V::e(V::t('Mom Watch als Web-App vom Home-Bildschirm, mit Push. Für laute Alarme zusätzlich die kostenlose App ntfy.')) ?></p></li>
    <li><span class="ti"><?= V::icon('globe', 22) ?></span><b><?= V::e(V::t('Im Browser')) ?></b><p><?= V::e(V::t('Unterwegs melden, „Gesehen“ tippen, Check-in, Chat, Netzwerke und die Karte einer Tour. Auf jedem Computer.')) ?></p><a class="link-arrow dark" href="<?= V::e($d['backend'] . '/anmelden') ?>"><?= V::e(V::t('Im Browser anmelden')) ?> <?= V::icon('arrow-right', 16) ?></a><a class="link-arrow dark" href="<?= V::e($d['backend'] . '/einfach') ?>"><?= V::e(V::t('Große, einfache Ansicht')) ?> <?= V::icon('arrow-right', 16) ?></a></li>
  </ul>
</section>

<section class="wrap ios-sec" id="iphone">
  <div class="ios-copy">
    <div class="sec-head">
      <p class="eyebrow"><?= V::e(V::t('iPhone')) ?></p>
      <h2><?= V::e(V::t('Mom Watch aufs iPhone, ohne App Store.')) ?></h2>
      <p class="sec-lead"><?= V::e(V::t('Auf dem iPhone kommt Mom Watch als Web-App auf den Home-Bildschirm. Sie startet wie eine App und bekommt Mitteilungen, auch wenn sie zu ist.')) ?></p>
    </div>
    <ol class="ios-steps">
      <li><span class="n">1</span><div><b><?= V::e(V::t('In Safari öffnen')) ?></b><p><?= V::e(V::t('Die Adresse deines Mom-Watch-Servers in Safari aufrufen.')) ?></p></div></li>
      <li><span class="n">2</span><div><b><?= V::e(V::t('Zum Home-Bildschirm')) ?></b><p><?= V::e(V::t('Unten auf Teilen tippen, dann „Zum Home-Bildschirm“ und „Hinzufügen“.')) ?></p></div></li>
      <li><span class="n">3</span><div><b><?= V::e(V::t('Öffnen und anmelden')) ?></b><p><?= V::e(V::t('Mom Watch vom Home-Bildschirm starten und einmal anmelden.')) ?></p></div></li>
      <li><span class="n">4</span><div><b><?= V::e(V::t('Mitteilungen einschalten')) ?></b><p><?= V::e(V::t('Unter „Handy“ antippen und erlauben. Gleich danach kommt eine Test-Meldung.')) ?></p></div></li>
    </ol>
    <div class="ios-can">
      <div><b><?= V::icon('check-circle', 18) ?> <?= V::e(V::t('Geht')) ?></b><p><?= V::e(V::t('Push für Erinnerungen, Alarme und Chat, Einchecken, unterwegs melden, „Gesehen“ tippen, Chat und die Karte einer Tour.')) ?></p></div>
      <div><b><?= V::icon('alert', 18) ?> <?= V::e(V::t('Geht nicht')) ?></b><p><?= V::e(V::t('Lauter Alarm trotz Lautlos oder „Nicht stören“ und Standort im Hintergrund. Für laute Alarme zusätzlich die kostenlose App ntfy einrichten.')) ?></p></div>
    </div>
    <p class="ios-note"><?= V::e(V::t('Ab iOS 16.4. Die Mitteilungen sind für jedes Gerät einzeln verschlüsselt.')) ?></p>
    <a class="link-arrow dark" href="<?= V::e($d['backend'] . '/anmelden') ?>"><?= V::e(V::t('Jetzt in Safari öffnen')) ?> <?= V::icon('arrow-right', 16) ?></a>
  </div>
  <div class="ios-shot"><img class="ios-device" data-lb="iphone" src="<?= V::asset('/shot-iphone-lock-' . $gl . '.webp') ?>" alt="<?= V::e(V::t('Mitteilungen von Mom Watch auf dem Sperrbildschirm eines iPhones')) ?>" width="520" height="954" loading="lazy"></div>
</section>

<section class="wrap bento-sec" id="funktionen">
  <div class="sec-head">
    <p class="eyebrow"><?= V::e(V::t('Funktionen')) ?></p>
    <h2><?= V::e(V::t('Alles, was eine Familie braucht. Nichts, was nervt.')) ?></h2>
  </div>
  <div class="bento">
    <article class="tile wide">
      <div class="t-copy">
        <p class="eyebrow"><?= V::e(V::t('Unterwegs melden')) ?></p>
        <h3><?= V::e(V::t('Zwei Klicks, und alle wissen, wo du bist.')) ?></h3>
        <ul class="ticks sm">
          <li><?= V::e(V::t('Aktivität wählen: Wandern, Rad, Garten, Einkaufen, Reise oder eine eigene wie „Auszeit“.')) ?></li>
          <li><?= V::e(V::t('Zeitfenster festlegen, jetzt oder später, mit +1, +3, +6 Stunden oder einer eigenen Dauer.')) ?></li>
          <li><?= V::e(V::t('Live-Standort und Route auf der Karte in der App, solange du unterwegs bist, verschlüsselt und nur für dein Netzwerk.')) ?></li>
          <li><?= V::e(V::t('Link zur Tour dazu, zum Beispiel von Komoot oder Bergfex.')) ?></li>
          <li><?= V::e(V::t('Wählen, welches Netzwerk Bescheid bekommt.')) ?></li>
        </ul>
      </div>
      <div class="mock" aria-hidden="true">
        <p class="m-label"><?= V::e(V::t('Was hast du vor?')) ?></p>
        <div class="chips"><span class="on"><?= V::icon('map', 16) ?> <?= V::e(V::t('Wandern')) ?></span><span><?= V::e(V::t('Rad')) ?></span><span><?= V::e(V::t('Einkaufen')) ?></span><span>🧘 <?= V::e(V::t('Auszeit')) ?></span><span>＋ <?= V::e(V::t('Eigenes')) ?></span></div>
        <p class="m-label"><?= V::e(V::t('Zurück bis')) ?></p>
        <div class="chips"><span>+1 h</span><span class="on">+3 h</span><span>+6 h</span><span>⏱ <?= V::e(V::t('Dauer')) ?></span></div>
        <p class="m-label"><?= V::e(V::t('Wer bekommt Bescheid?')) ?></p>
        <div class="m-check on"><?= V::icon('check', 14) ?> <?= V::e(V::t('Familie')) ?> <small><?= V::e(V::t('4 Personen')) ?></small></div>
        <div class="m-check"><i></i> <?= V::e(V::t('Wandergruppe')) ?> <small><?= V::e(V::t('7 Personen')) ?></small></div>
      </div>
    </article>
    <article class="tile alarm-tile">
      <p class="eyebrow"><?= V::e(V::t('Im Notfall')) ?></p>
      <h3><?= V::e(V::t('Paul ist überfällig')) ?></h3>
      <p class="m-big"><?= V::e(V::t('Alarm in')) ?> <span class="js-cd">4:59</span></p>
      <p class="m-sub"><?= V::e(V::t('Radtour · Wienerwald · sollte um 16:00 zurück sein')) ?></p>
      <div class="m-btns" aria-hidden="true"><span><?= V::e(V::t('Ich kümmere mich')) ?></span><span class="quiet"><?= V::e(V::t('Anrufen')) ?></span></div>
      <p class="t-foot"><?= V::e(V::t('Verlängern geht mit einem kurzen Grund, damit sich niemand Sorgen macht.')) ?></p>
    </article>
    <article class="tile">
      <p class="eyebrow"><?= V::e(V::t('Netzwerke')) ?></p>
      <h3><?= V::e(V::t('Familie, Freunde, Wandergruppe. Jede Runde für sich.')) ?></h3>
      <div class="mock flat" aria-hidden="true">
        <div class="m-person"><span class="av">C</span><b>Christoph</b><small><?= V::e(V::t('Gründer')) ?></small></div>
        <div class="m-person"><span class="av">M</span><b><?= V::e(V::t('Mama')) ?></b><small><?= V::e(V::t('Handy gekoppelt')) ?></small></div>
        <div class="m-person"><span class="av">A</span><b>Anna</b><small><?= V::e(V::t('Moderatorin')) ?></small></div>
        <div class="m-invite"><?= V::icon('share', 16) ?> <?= V::e(V::t('Einladungs-Link teilen')) ?></div>
      </div>
      <ul class="ticks sm">
        <li><?= V::e(V::t('Netzwerk gründen und per Link einladen, direkt aus der App.')) ?></li>
        <li><?= V::e(V::t('Einer tippt „Gesehen“, alle anderen wissen, dass sich jemand kümmert.')) ?></li>
        <li><?= V::e(V::t('Gründer und Moderatoren verwalten, alle anderen sind einfach dabei.')) ?></li>
      </ul>
    </article>
    <article class="tile wide season" id="wetter">
      <div class="t-copy">
        <p class="eyebrow"><?= V::e(V::t('Jahreszeit und Wetter')) ?></p>
        <h3><?= V::e(V::t('Schirm mitnehmen? Die App sagt es dir.')) ?></h3>
        <ul class="ticks sm">
          <li><?= V::e(V::t('Hinweis auf der Übersicht, wenn Regen, Schnee, Glätte, Gewitter, Sturm, Nebel oder Hitze kommt. Auch auf Mamas Handy, in großer Schrift.')) ?></li>
          <li><?= V::e(V::t('Die Statuskarte zeigt eine bewegte Landschaft je nach Jahreszeit: Tulpen im Frühling, Sonne im Sommer, Blätter im Herbst, Schneemann im Winter.')) ?></li>
          <li><?= V::e(V::t('Zu Advent, Silvester und Ostern mit Christbaum, Feuerwerk und Osterhase, und das echte Wetter liegt darüber.')) ?></li>
          <li><?= V::e(V::t('Kostenloser Wetterdienst Open-Meteo, nur der ungefähre Ort wird gesendet. Abschaltbar.')) ?></li>
        </ul>
      </div>
      <div class="t-shot"><img class="phone-img" data-lb="wetter" src="<?= V::asset('/shot-season-' . $gl . '.webp') ?>" alt="<?= V::e(V::t('Statuskarte zu Weihnachten im Regen, im Frühling, im Sommer bei Hitze, im Herbst bei Sturm und im Winter bei Schnee')) ?>" width="420" height="909" loading="lazy"></div>
    </article>
    <article class="tile">
      <p class="eyebrow"><?= V::e(V::t('Statistik')) ?></p>
      <h3><?= V::e(V::t('Sehen, wie oft alles gut gegangen ist.')) ?></h3>
      <div class="mock flat" aria-hidden="true">
        <div class="m-kpis"><div><b>42</b><small><?= V::e(V::t('Touren')) ?></small></div><div><b>96 %</b><small><?= V::e(V::t('pünktlich')) ?></small></div><div><b><?= V::e(V::t('3 Min')) ?></b><small><?= V::e(V::t('Reaktion')) ?></small></div></div>
        <div class="m-cols"><?php foreach ([40, 65, 30, 80, 55, 90, 70, 45] as $h): ?><i style="--h:<?= $h ?>%"></i><?php endforeach; ?></div>
      </div>
      <ul class="ticks sm">
        <li><?= V::e(V::t('Touren, Stunden unterwegs und wie oft alle pünktlich zurück waren.')) ?></li>
        <li><?= V::e(V::t('Verlauf aller Touren nach Woche, Monat oder Jahr, ältere werden beim Scrollen nachgeladen.')) ?></li>
      </ul>
    </article>
    <article class="tile wide" id="chat">
      <div class="t-copy">
        <p class="eyebrow"><?= V::e(V::t('Chat')) ?></p>
        <h3><?= V::e(V::t('Kurz absprechen, ohne eine weitere App.')) ?></h3>
        <ul class="ticks sm">
          <li><?= V::e(V::t('Ein Chat pro Netzwerk und direkte Nachrichten an einzelne Personen.')) ?></li>
          <li><?= V::e(V::t('Fotos aufnehmen oder aus der Galerie, Dateien wie die Tourenbeschreibung als PDF.')) ?></li>
          <li><?= V::e(V::t('Auf Nachrichten reagieren: lange drücken und einen Smiley wählen, er hängt dann direkt an der Nachricht.')) ?></li>
          <li><?= V::e(V::t('Ende-zu-Ende verschlüsselt, Benachrichtigungen ohne Inhalt.')) ?></li>
        </ul>
      </div>
      <div class="mock chat" aria-hidden="true">
        <div class="b in"><b>Anna</b><?= V::e(V::t('Hier die Route für Samstag')) ?><span class="file"><?= V::icon('download', 16) ?> Hochschwab.pdf</span></div>
        <div class="b out"><?= V::e(V::t('Super, ich bin dabei!')) ?></div>
        <div class="rx"><span>❤️ 2</span><span class="mine">👍</span></div>
        <div class="b out emoji">👍🥾</div>
      </div>
    </article>
  </div>
  <ul class="minis" aria-label="<?= V::e(V::t('Mehr Sicherheit')) ?>">
    <li><span class="mi">🔋</span><b><?= V::e(V::t('Akku-Warnung')) ?></b><p><?= V::e(V::t('Fällt ein Handy auf 15 %, wissen alle im Netzwerk Bescheid.')) ?></p></li>
    <li><span class="mi">🏡</span><b><?= V::e(V::t('Alles auf einen Blick')) ?></b><p><?= V::e(V::t('Kleine Animationen zeigen, ob alle zu Hause sind oder wer wandert, radelt oder reist.')) ?></p></li>
    <li><span class="mi">💬</span><b><?= V::e(V::t('Hilfe in der App')) ?></b><p><?= V::e(V::t('Häufige Fragen nachlesen oder eine eigene Frage an die Verwalter schicken.')) ?></p></li>
    <li><span class="mi">⬆️</span><b><?= V::e(V::t('Immer aktuell')) ?></b><p><?= V::e(V::t('Updates kommen automatisch, ein Tipp zum Installieren.')) ?></p></li>
  </ul>
</section>

<section class="trust-sec" id="sicherheit">
  <div class="topo" aria-hidden="true"></div>
  <div class="wrap trust-in">
    <div class="ts-head">
      <p class="eyebrow"><?= V::e(V::t('Sicherheit und Datenschutz')) ?></p>
      <h2><?= V::e(V::t('Eure Daten gehören eurer Familie.')) ?></h2>
      <p class="sec-lead"><?= V::e(V::t('Mom Watch läuft auf einem eigenen Server und verdient kein Geld mit euren Daten. Kein Abo, keine Werbung, kein Tracking.')) ?></p>
      <a class="link-arrow" href="<?= V::url('/datenschutz') ?>"><?= V::e(V::t('Datenschutz im Detail')) ?> <?= V::icon('arrow-right', 16) ?></a>
      <div class="shield" aria-hidden="true"><i></i><i></i><i></i><span><?= V::icon('lock', 34) ?></span></div>
    </div>
    <ul class="ts-grid">
      <li><span class="ti"><?= V::icon('lock', 22) ?></span><b><?= V::e(V::t('Ende-zu-Ende verschlüsselt')) ?></b><p><?= V::e(V::t('Nachrichten, Fotos, Tour-Links und Standorte können nur die Handys und Browser im Netzwerk lesen, nicht der Server.')) ?></p></li>
      <li><span class="ti"><?= V::icon('server', 22) ?></span><b><?= V::e(V::t('Eigener Server')) ?></b><p><?= V::e(V::t('Die Daten liegen auf dem Server des Betreibers dieser Seite, nicht bei einem großen Anbieter, und werden nicht verkauft.')) ?></p></li>
      <li><span class="ti"><?= V::icon('pin', 22) ?></span><b><?= V::e(V::t('Standort nur unterwegs')) ?></b><p><?= V::e(V::t('Nur solange du unterwegs gemeldet bist. Die Route wird 90 Tage nach dem Ende gelöscht. Im Alltag verfolgt dich Mom Watch nicht.')) ?></p></li>
      <li><span class="ti"><?= V::icon('eye-off', 22) ?></span><b><?= V::e(V::t('Keine Werbung, kein Tracking')) ?></b><p><?= V::e(V::t('Keine Werbe- oder Analyse-Cookies. Die Benachrichtigung am Handy zeigt keinen Chat-Inhalt.')) ?></p></li>
    </ul>
  </div>
</section>

<section class="wrap gallery-sec" id="app">
  <div class="sec-head">
    <p class="eyebrow"><?= V::e(V::t('So sieht die App aus')) ?></p>
    <h2><?= V::e(V::t('Ruhig, wenn alles gut ist. Deutlich, wenn nicht.')) ?></h2>
  </div>
  <div class="gallery-wrap">
  <button class="g-nav prev" type="button" hidden aria-label="<?= V::e(V::t('Vorheriges Bild')) ?>">‹</button>
  <button class="g-nav next" type="button" hidden aria-label="<?= V::e(V::t('Nächstes Bild')) ?>">›</button>
  <div class="gallery" tabindex="0" aria-label="<?= V::e(V::t('Bilder der App')) ?>">
    <?php foreach ([['home', V::t('Übersicht: wer unterwegs ist, mit Landschaft der Jahreszeit und Wetter-Hinweis')], ['map', V::t('Karte mit dem bisherigen Weg, nur während der Tour')], ['history', V::t('Verlauf nach Woche, Monat oder Jahr')], ['trip', V::t('Unterwegs melden: Aktivität, Zeit, Netzwerke')], ['chat', V::t('Chat mit Fotos, Dateien und Smileys')], ['help', V::t('Hilfe mit häufigen Fragen und direkter Frage an die Verwalter')]] as [$k, $cap]): ?>
      <figure><img data-lb="app" src="<?= V::asset('/shot-' . $k . '-' . $gl . '.webp') ?>" alt="<?= V::e($cap) ?>" width="420" height="909" loading="lazy"><figcaption><?= V::e($cap) ?></figcaption></figure>
    <?php endforeach; ?>
  </div>
  </div>
  <div class="g-dots" hidden></div>
  <p class="g-hint" hidden><?= V::e(V::t('Mit den Pfeilen blättern oder mit der Maus ziehen')) ?></p>
</section>

<section class="wrap steps-sec" id="so-gehts">
  <div class="sec-head">
    <p class="eyebrow"><?= V::e(V::t('So geht\'s')) ?></p>
    <h2><?= V::e(V::t('In drei Schritten startklar')) ?></h2>
  </div>
  <ol class="steps3">
    <li><span class="n">1</span><b><?= V::e(V::t('App laden und anmelden')) ?></b><p><?= V::e(V::t('Android-App installieren. iPhone: Web-App auf den Home-Bildschirm holen.')) ?></p></li>
    <li><span class="n">2</span><b><?= V::e(V::t('Netzwerk gründen')) ?></b><p><?= V::e(V::t('Familie oder Freunde per Link einladen, Mama mit einem Code koppeln.')) ?></p></li>
    <li><span class="n">3</span><b><?= V::e(V::t('Unterwegs melden')) ?></b><p><?= V::e(V::t('Vor dem Losgehen kurz Bescheid sagen, danach „Bin zurück“ tippen.')) ?></p></li>
  </ol>
</section>

<section class="wrap faq" id="fragen">
  <div class="faq-head">
    <p class="eyebrow"><?= V::e(V::t('Fragen')) ?></p>
    <h2><?= V::e(V::t('Gut zu wissen')) ?></h2>
    <p class="sec-lead"><?= V::e(V::t('Die wichtigsten Antworten. Mehr steht in der App unter Hilfe, dort kannst du auch selbst eine Frage stellen.')) ?></p>
  </div>
  <div class="faq-list">
  <?php foreach ($faq as [$q, $a]): ?>
    <details><summary><?= V::e($q) ?><span class="plus" aria-hidden="true"></span></summary><div class="ans"><p><?= V::e($a) ?></p></div></details>
  <?php endforeach; ?>
  </div>
</section>

<section class="wrap">
  <div class="cta-card">
    <div class="topo" aria-hidden="true"></div>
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
