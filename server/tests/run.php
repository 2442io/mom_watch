<?php
declare(strict_types=1);

/**
 * Tests ohne Abhängigkeiten:  php tests/run.php
 * Nutzt SQLite in einem temporären Ordner; ntfy und FCM werden abgefangen.
 */

$tmp = sys_get_temp_dir() . '/mw-test-' . bin2hex(random_bytes(4));
mkdir($tmp, 0700, true);
putenv("MW_DATA_DIR=$tmp");
putenv("MW_ENV_FILE=$tmp/.env");
file_put_contents("$tmp/.env", "APP_URL=https://mom.example.at\nDB_DRIVER=sqlite\nDB_PATH=$tmp/db.sqlite\nCRON_KEY=k\n");

require dirname(__DIR__) . '/src/bootstrap.php';

use MomWatch\{Auth, Checkins, Db, Fcm, Logic, Members, Networks, Notify};

$failures = 0;
$count = 0;
function check(string $name, bool $ok, string $info = ''): void
{
    global $failures, $count;
    $count++;
    if ($ok) { echo "  ✓ $name\n"; return; }
    $failures++;
    echo "  ✗ $name" . ($info !== '' ? "  ($info)" : '') . "\n";
}

$sent = [];
Notify::$transport = static function (string $url, array $p) use (&$sent) {
    $sent[] = ['via' => 'ntfy', 'topic' => $p['topic'], 'title' => $p['title'], 'body' => $p['message'] ?? '', 'priority' => $p['priority'], 'actions' => $p['actions'], 'click' => $p['click'] ?? ''];
    return ['ok' => true, 'detail' => 'HTTP 200'];
};
$fcmSent = [];
Fcm::$transport = static function (array $m) use (&$fcmSent) {
    $fcmSent[] = $m['message'];
    if ($m['message']['token'] === 'dead') return ['ok' => false, 'gone' => true, 'detail' => 'HTTP 404'];
    return ['ok' => true, 'gone' => false, 'detail' => 'HTTP 200'];
};

echo "Logik\n";
$t0 = 1765101600; // 2025-12-07 10:00 UTC = 11:00 Wien
$base = ['activity' => 'einkaufen', 'traveler_name' => 'Mama', 'duration_min' => 30, 'started_at' => $t0, 'deadline' => $t0 + 1800,
    'reminder_sent' => 0, 'reescalated' => 0, 'handled_by' => null];
$m = Logic::messages(null, $base + ['status' => 'active']);
check('neuer Check-in → Kinder', count($m) === 1 && $m[0]['to'] === 'kids' && str_contains($m[0]['body'], '11:30'), json_encode($m));
// Teilen-Knopf (WhatsApp, Signal …)
$sh = Logic::shareText($base + ['status' => 'active', 'member_id' => 'm', 'traveler_name' => 'Mama', 'activity' => 'wandern', 'link' => 'https://tour.example/1', 'lat' => 47.1, 'lng' => 15.4], 'm', (int) $base['started_at'] + 60);
check('Teilen: eigener Text mit Tour-Link, ohne Standort', str_starts_with($sh, 'Ich bin unterwegs: ') && str_contains($sh, 'Tour: https://tour.example/1') && !str_contains($sh, 'maps'), $sh);
$sh = Logic::shareText($base + ['status' => 'escalated', 'member_id' => 'm', 'traveler_name' => 'Mama', 'lat' => 47.1, 'lng' => 15.4, 'link' => 'javascript:x'], 'k');
check('Teilen: Alarm mit letztem Standort, kein unsicherer Link', str_contains($sh, 'Mama wollte um') && str_contains($sh, 'Letzter Standort') && !str_contains($sh, 'javascript'), $sh);
check('vor Ablauf nichts', Logic::tick($base + ['status' => 'active'], $t0 + 60) === null);
check('Erinnerung nach 10 Min, wenn niemand bestätigt hat', (Logic::tick($base + ['status' => 'active'], $t0 + 601)['remind'] ?? false) === true);
check('keine Erinnerung, wenn einer bestätigt hat', Logic::tick($base + ['status' => 'active', 'acks' => [['member_id' => 'x']]], $t0 + 601) === null);
check('nach 15 Min ohne Bestätigung: Hinweis an die Person', (Logic::tick(array_merge($base, ['status' => 'active', 'reminder_sent' => 1, 'deadline' => $t0 + 7200]), $t0 + 901)['noack'] ?? false) === true);
$hike = array_merge($base, ['status' => 'active', 'traveler_role' => 'kind', 'deadline' => $t0 + 4 * 3600, 'acks' => [['member_id' => 'x']]]);
check('15 Min vor Ende: Erinnerung an die Person unterwegs', (Logic::tick($hike, $t0 + 4 * 3600 - 899)['soon'] ?? false) === true);
check('…nicht für Mama (eigener Wecker)', Logic::tick(array_merge($hike, ['traveler_role' => 'mama']), $t0 + 4 * 3600 - 899) === null);
check('…nicht zweimal', Logic::tick(array_merge($hike, ['soon_sent' => 1]), $t0 + 4 * 3600 - 600) === null);
$m = Logic::messages($hike, array_merge($hike, ['deadline' => $t0 + 5 * 3600, 'event_reason' => 'Hütte, Kaiserschmarrn']));
check('Verlängern mit Grund → Netzwerk', ($m[0]['type'] ?? '') === 'extended' && str_contains($m[0]['body'], 'Kaiserschmarrn'));
$m = Logic::messages($hike, array_merge($hike, ['status' => 'done', 'end_kind' => 'cancel', 'event_reason' => 'Gewitter']));
check('Abbrechen mit Grund → Netzwerk', str_contains($m[0]['title'], 'abgebrochen') && str_contains($m[0]['body'], 'Gewitter'));
check('Ablauf → due', (Logic::tick($base + ['status' => 'active', 'reminder_sent' => 1], $t0 + 1801)['update']['status'] ?? '') === 'due');
check('due → escalated nach 5 Min', (Logic::tick($base + ['status' => 'due', 'due_at' => $t0 + 1801], $t0 + 2101)['update']['status'] ?? '') === 'escalated');
check('due bleibt vor 5 Min', Logic::tick($base + ['status' => 'due', 'due_at' => $t0 + 1801], $t0 + 1900) === null);
check('Cron zu spät: active → gleich escalated', (Logic::tick($base + ['status' => 'active', 'reminder_sent' => 1], $t0 + 1800 + 400)['update']['status'] ?? '') === 'escalated');
$esc = $base + ['status' => 'escalated', 'escalated_at' => $t0 + 2100];
check('zweiter Alarm nach 10 Min', (Logic::tick($esc, $t0 + 2100 + 601)['reescalate'] ?? false) === true);
check('kein zweiter Alarm, wenn sich jemand kümmert', Logic::tick($esc + ['handled_by' => 'x'], $t0 + 2100 + 601) === null || Logic::tick(array_merge($esc, ['handled_by' => 'x']), $t0 + 2700) === null);
$m = Logic::messages($base + ['status' => 'due'], $base + ['status' => 'escalated', 'lat' => 47.07, 'lng' => 15.44, 'loc_at' => $t0]);
check('Eskalation: Alarm an Kinder mit Karte', $m[0]['alarm'] && str_contains($m[0]['body'], '47.07,15.44'));
$m = Logic::messages($base + ['status' => 'active'], $base + ['status' => 'due']);
check('due: Alarm an Mama (Absicherung)', $m[0]['to'] === 'traveler' && $m[0]['alarm']);
$m = Logic::messages($base + ['status' => 'escalated'], $base + ['status' => 'done', 'closed_by' => 'Christoph']);
check('Beenden durch Kind: Entwarnung + Mamas Alarm stoppen', $m[0]['priority'] === 4 && $m[1]['type'] === 'stop');
check('Bestätigung allein löst nichts aus', Logic::messages($base + ['status' => 'active'], $base + ['status' => 'active']) === []);

echo "Ablauf mit Datenbank\n";
Db::migrate();
check('Migrationen eingespielt', Db::pending() === [], implode(',', Db::pending()));
$mama = Members::create(['name' => 'Mama', 'phone' => '+43 664 1', 'role' => 'mama']);
$chris = Members::create(['sub' => 's-chris', 'name' => 'Christoph', 'phone' => '+43 660 2', 'role' => 'kind', 'is_admin' => 1]);
$bro = Members::create(['sub' => 's-bro', 'name' => 'Bruder', 'role' => 'kind']);
$fam = Networks::create('Familie', $chris);
Networks::join($fam['id'], $mama['id']);
Networks::join($fam['id'], $bro['id']);
$friend = Members::create(['sub' => 's-anna', 'name' => 'Anna', 'role' => 'kind']);
$hikers = Networks::create('Wanderfreunde', $chris);

// Mama koppelt ihr Handy, Christoph seine Android-App; der Bruder hat ein iPhone (nur ntfy)
$code = Auth::createPairCode($mama['id']);
$p = Auth::pair($code, 'Samsung');
check('Mama gekoppelt', $p !== null && $p['member']['role'] === 'mama');
check('Code nur einmal gültig', Auth::pair($code, 'x') === null);
$_SERVER['HTTP_AUTHORIZATION'] = 'Bearer ' . $p['token'];
check('Geräte-Token erkannt', (Auth::deviceMember()['id'] ?? '') === $mama['id']);
Db::update('devices', ['fcm_token' => 'tok-mama'], 'id = ?', [Auth::$device['id']]);
$pc = Auth::pair(Auth::createPairCode($chris['id']), 'Pixel');
Db::run('UPDATE {devices} SET fcm_token = ? WHERE member_id = ?', ['tok-chris', $chris['id']]);

$sent = []; $fcmSent = [];
$c = Checkins::start($mama, 'garten', 30, ['lat' => 47.1, 'lng' => 15.4, 'acc' => 12]);
check('Check-in angelegt', $c['status'] === 'active' && (float) $c['lat'] === 47.1);
// Live-Standort: Messzeit vom Handy zählt, ein älterer Fix überschreibt keinen neueren
$cl = Checkins::location($c, ['lat' => 40.0, 'lng' => 10.0], null, time() - 600);
check('Älterer Fix (letzter bekannter Standort) überschreibt neueren nicht', (float) $cl['lat'] === 47.1);
$cl = Checkins::location($cl, ['lat' => 47.3, 'lng' => 15.6]);
check('Standort ohne Messzeit = jetzt', (float) $cl['lat'] === 47.3 && (int) $cl['loc_at'] >= time() - 1);
Db::update('checkins', ['loc_at' => time() - 3600], 'id = ?', [$c['id']]);
$cl = Checkins::location(Checkins::load($c['id']), ['lat' => 47.4, 'lng' => 15.7], null, time() - 90);
check('Live-Standort mit Messzeit vom Handy', (float) $cl['lat'] === 47.4 && (int) $cl['loc_at'] === time() - 90);
$tr = Checkins::track($cl);
check('Route: alle Punkte in Zeitfolge (auch der ältere Fix)', count($tr) === 3 && $tr[0]['lat'] === 40.0 && $tr[1]['lat'] === 47.4 && $tr[2]['lat'] === 47.3
    && $tr[0]['at'] < $tr[1]['at'] && $tr[1]['at'] < $tr[2]['at'], json_encode($tr));
check('Route: nur neue Punkte mit since', count(Checkins::track($cl, $tr[1]['at'])) === 1);
check('Route: ausgedünnt, letzter Punkt bleibt', count($t2 = Checkins::track($cl, 0, 2)) === 2 && $t2[1]['lat'] === 47.3);
check('Christoph per FCM benachrichtigt', count($fcmSent) === 1 && $fcmSent[0]['token'] === 'tok-chris' && $fcmSent[0]['data']['type'] === 'checkin');
check('Bruder per ntfy benachrichtigt', count($sent) === 1 && $sent[0]['topic'] === $bro['ntfy_topic']);
check('ntfy-Meldung hat Knopf „Gesehen“', str_contains($sent[0]['actions'][0]['url'] ?? '', '/a/'));

$tok = substr($sent[0]['actions'][0]['url'], strlen('https://mom.example.at/a/'));
$act = Auth::verifyAction($tok);
check('Aktions-Link gültig', $act !== null && $act[0] === $bro['id'] && $act[2] === 'ack');
check('manipulierter Link ungültig', Auth::verifyAction($tok . 'x') === null);
// „Nochmal erinnern“, solange niemand bestätigt hat: erst nach 3 Min., dann höchstens alle 5 Min., mit Ton
check('Erinnern gleich nach dem Melden noch nicht möglich', Checkins::nudge(Checkins::load($c['id'])) !== null);
Db::update('checkins', ['created_at' => time() - 200, 'started_at' => time() - 200], 'id = ?', [$c['id']]);
$sent = []; $fcmSent = [];
check('Erinnern nach 3 Min. möglich', Checkins::nudge(Checkins::load($c['id'])) === null);
check('Erinnerung an Christoph mit Ton (loud=1)', (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris' && $m['data']['type'] === 'nudge' && $m['data']['loud'] === '1'));
check('Erinnerung an Bruder per ntfy mit höchster Priorität und „Gesehen“', (bool) array_filter($sent, fn($m) => $m['topic'] === $bro['ntfy_topic'] && $m['priority'] === 5 && str_contains($m['actions'][0]['url'] ?? '', '/a/')));
check('Mama selbst bekommt ihre Erinnerung nicht', !array_filter($fcmSent, fn($m) => $m['token'] === 'tok-mama'));
check('gleich nochmal erinnern: gesperrt', Checkins::nudge(Checkins::load($c['id'])) === 'Bitte noch kurz warten.');
check('nudgeAt = letzte + 5 Min.', Logic::nudgeAt(Checkins::load($c['id']), Checkins::lastNudge($c['id'])) === Checkins::lastNudge($c['id']) + 300);
$sent = []; $fcmSent = [];
Checkins::ack(Checkins::load($c['id']), $bro);

check('Erstes „Gesehen“: Christoph erfährt es', (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris' && $m['data']['type'] === 'acked'));
$sent = []; $fcmSent = [];
check('nach „Gesehen“ kein Erinnern mehr', Checkins::nudge(Checkins::load($c['id'])) === 'Schon bestätigt.');
Checkins::tick((int) $c['started_at'] + 601);
check('keine Erinnerung mehr (einer hat bestätigt)', count($fcmSent) === 0 && count($sent) === 0);

$sent = []; $fcmSent = [];
Checkins::tick((int) $c['deadline'] + 10);
$c = Checkins::load($c['id']);
check('Zeit abgelaufen → due', $c['status'] === 'due');
check('Mama bekommt Alarm per FCM', (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-mama' && $m['data']['alarm'] === '1'));

$sent = []; $fcmSent = [];
Checkins::tick((int) $c['deadline'] + 301);
$c = Checkins::load($c['id']);
check('keine Reaktion → escalated', $c['status'] === 'escalated');
check('Alarm an Christoph (FCM) und Bruder (ntfy, Priorität 5)',
    (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris' && $m['data']['alarm'] === '1')
    && ($sent[0]['priority'] ?? 0) === 5 && str_contains(json_encode($sent[0]['actions'], JSON_UNESCAPED_UNICODE), 'Ich kümmere mich'));

$sent = []; $fcmSent = [];
$c = Checkins::takeCare($c, $chris);
check('Christoph kümmert sich', $c['handled_by'] === $chris['id']);
check('Bruder und Mama erfahren es', count($sent) === 1 && (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-mama' && $m['data']['type'] === 'handled'));
Checkins::tick((int) $c['deadline'] + 2000);
check('kein zweiter Alarm, weil sich jemand kümmert', (int) Checkins::load($c['id'])['reescalated'] === 0);

$sent = []; $fcmSent = [];
$c = Checkins::extend($c, 15);
check('Mama verlängert → wieder aktiv', $c['status'] === 'active' && (int) $c['deadline'] > time());
check('Entwarnung an die Kinder', (bool) array_filter($sent, fn($m) => str_contains($m['title'], 'Entwarnung')));
$c = Checkins::finish($c);
check('Bin zurück → done', $c['status'] === 'done' && Checkins::openFor($mama['id']) === null);

$sent = []; $fcmSent = [];
$s = Checkins::sos($mama, 'Ruft Rettung (144)', ['lat' => 47.2, 'lng' => 15.5]);
check('SOS ohne Check-in', $s['status'] === 'sos');
check('SOS-Alarm an alle Kinder', count($sent) === 1 && $sent[0]['priority'] === 5 && count($fcmSent) === 1);
Checkins::finish($s, 'Christoph');

echo "Netzwerke\n";
$inv = Networks::invite($hikers['id'], $chris);
check('Einladungs-Link gültig', (Networks::inviteInfo($inv)['network_name'] ?? '') === 'Wanderfreunde');
check('Einladung angenommen', Networks::accept($inv, $friend) !== null && Networks::role($hikers['id'], $friend['id']) === 'member');
check('falscher Link ungültig', Networks::inviteInfo($inv . 'x') === null);
// Persönliche Einladungen (per E-Mail, erscheinen direkt in der App)
$sent = []; $fcmSent = [];
$r = Networks::inviteEmail($hikers, $chris, 'Neu@Beispiel.at');
check('Einladung per E-Mail an Unbekannte', isset($r['token']) && !$r['known'] && !isset($r['error']));
check('E-Mail-Einladung: ungültige Adresse', isset(Networks::inviteEmail($hikers, $chris, 'kein-mail')['error']));
$newbie = Members::create(['sub' => 'sso-neu', 'email' => 'neu@beispiel.at', 'name' => 'Neu', 'role' => 'kind']);
$pend = Networks::pendingFor($newbie);
check('…erscheint nach der Registrierung', count($pend) === 1 && $pend[0]['network_name'] === 'Wanderfreunde' && $pend[0]['by_name'] === $chris['name']);
check('…nicht bei anderen', Networks::pendingFor($mama) === []);
$nn = Networks::answer($pend[0]['id'], $newbie, true);
check('…annehmen', $nn !== null && Networks::role($hikers['id'], $newbie['id']) === 'member' && Networks::pendingFor($newbie) === []);
$fam2 = Networks::create('Testfamilie', $chris);
$r = Networks::inviteEmail($fam2, $chris, 'neu@beispiel.at');
check('Einladung an bestehendes Konto: sofort mit Meldung', $r['known'] === true && count(Networks::pendingFor($newbie)) === 1);
check('…schon Mitglied wird erkannt', isset(Networks::inviteEmail($hikers, $chris, 'neu@beispiel.at')['error']));
check('…ablehnen', Networks::answer(Networks::pendingFor($newbie)[0]['id'], $newbie, false) === [] && Networks::pendingFor($newbie) === [] && Networks::role($fam2['id'], $newbie['id']) === null);
$lnk = Networks::inviteInfo(Networks::invite($fam2['id'], $chris));
Networks::remember($lnk, $newbie);
check('Link angemeldet geöffnet → auch in der App', count(Networks::pendingFor($newbie)) === 1);
Networks::join($fam2['id'], $newbie['id']);
check('…nach dem Beitritt erledigt', Networks::pendingFor($newbie) === []);
Networks::delete($fam2['id']);
Members::delete($newbie['id']);

check('Mitglied darf nicht verwalten', !Networks::canManage($hikers['id'], $friend));
Networks::setRole($hikers['id'], $friend['id'], 'moderator');
check('Moderator darf verwalten', Networks::canManage($hikers['id'], $friend));
Networks::setRole($hikers['id'], $chris['id'], 'member');
check('Gründer bleibt Gründer', Networks::role($hikers['id'], $chris['id']) === 'founder');

$sent = []; $fcmSent = [];
$hike = Checkins::start($chris, 'wandern', 240, null, ['title' => 'Hochschwab', 'link' => 'komoot.com/tour/123', 'networks' => [$hikers['id']]]);
check('Christoph meldet sich unterwegs (nur Wanderfreunde)', $hike['link'] === 'https://komoot.com/tour/123' && count($hike['networks']) === 1);
check('nur Anna wird benachrichtigt, nicht Mama/Bruder', count($sent) === 1 && $sent[0]['topic'] === $friend['ntfy_topic'] && str_contains($sent[0]['title'], 'Hochschwab'));
check('Anna sieht die Meldung, der Bruder nicht', Checkins::visibleTo($hike, $friend) && !Checkins::visibleTo($hike, $bro));
check('offene Meldungen je Person', count(Checkins::open($friend)) === 1 && count(Checkins::open($bro)) === 0);
$sent = []; $fcmSent = [];
Checkins::tick((int) $hike['deadline'] - 600);
check('15 Min vor Ende: Christoph wird erinnert', (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris' && $m['data']['type'] === 'soon'));
$sent = []; $fcmSent = [];
$hike = Checkins::extend(Checkins::load($hike['id']), 60, 'Hütte, Kaiserschmarrn', $chris);
check('Verlängert mit Grund, Anna erfährt es', str_contains($sent[0]['body'] ?? '', 'Kaiserschmarrn') && (int) $hike['soon_sent'] === 0);
$sent = []; $fcmSent = [];
$hike = Checkins::cancel($hike, 'Gewitter', $chris);
check('Abgebrochen mit Grund', $hike['status'] === 'done' && $hike['end_kind'] === 'cancel' && str_contains($sent[0]['body'] ?? '', 'Gewitter'));
check('Verlauf mit Gründen', count($hike['events']) === 3 && $hike['events'][1]['reason'] === 'Hütte, Kaiserschmarrn');
$sent = []; $fcmSent = [];
$later = Checkins::start($chris, 'rad', 0, null, ['starts_at' => time() + 3600, 'until' => time() + 4 * 3600]);
check('geplante Meldung an alle eigenen Netzwerke', count($later['networks']) === 2 && str_contains($sent[0]['body'] ?? $fcmSent[0]['data']['body'] ?? '', 'Geplant'));
Checkins::finish($later);

echo "Eigene Aktivität\n";
$sent = []; $fcmSent = [];
$own = Checkins::start($chris, 'egal', 90, null, ['activity_label' => '  Auszeit ', 'emoji' => '🧘']);
check('eigene Aktivität gespeichert', $own['activity'] === 'sonstiges' && $own['activity_label'] === 'Auszeit' && $own['emoji'] === '🧘');
check('…Titel und Push zeigen sie', Logic::label($own) === 'Auszeit' && str_contains(($sent[0]['title'] ?? $fcmSent[0]['data']['title'] ?? ''), '🧘'));
check('…API liefert Name und Symbol', \MomWatch\Api::checkin($own)['emoji'] === '🧘' && \MomWatch\Api::checkin($own)['activity_label'] === 'Auszeit');
check('…für nächstes Mal gemerkt', \MomWatch\Activities::mine($chris['id']) === [['label' => 'Auszeit', 'emoji' => '🧘']]);
Checkins::finish($own);
\MomWatch\Activities::add($chris['id'], 'Schlafen', '<b>');
check('…ungültiges Symbol wird 📍', in_array(['label' => 'Schlafen', 'emoji' => '📍'], \MomWatch\Activities::mine($chris['id']), true));
for ($k = 0; $k < 15; $k++) \MomWatch\Activities::add($chris['id'], "Akt $k", '😌');
check('…höchstens 12 gemerkt', count(\MomWatch\Activities::mine($chris['id'])) === 12);
\MomWatch\Activities::forget($chris['id'], 'Akt 14');
check('…entfernen', !in_array('Akt 14', array_column(\MomWatch\Activities::mine($chris['id']), 'label'), true));
check('…ohne Namen keine eigene', \MomWatch\Activities::clean('  ', '😌') === null);
check('Dauer bis 24 Std. (Mama: andere Dauer)', (int) ($m24 = Checkins::start($mama, 'garten', 20 * 60))['deadline'] - (int) $m24['started_at'] === 20 * 3600);
Checkins::finish($m24);

echo "Fehlerfälle\n";
Db::run('UPDATE {devices} SET fcm_token = ? WHERE member_id = ?', ['dead', $chris['id']]);
$sent = []; $fcmSent = [];
$c2 = Checkins::start($mama, 'arzt', 60);
check('ungültiges FCM-Token wird entfernt', Db::value('SELECT fcm_token FROM {devices} WHERE member_id = ?', [$chris['id']]) === null);
check('…und Christoph bekommt es dann über ntfy', (bool) array_filter($sent, fn($m) => $m['topic'] === $chris['ntfy_topic']));
Checkins::finish($c2);
check('Rate-Limit greift', (function () { $ok = true; for ($i = 0; $i < 11; $i++) $ok = \MomWatch\RateLimit::hit('x', 10, 900); return $ok === false; })());

echo "Statistik\n";
$st = \MomWatch\Stats::compute($chris, 30);
check('Statistik zählt sichtbare Meldungen', $st['totals']['trips'] > 0 && $st['totals']['hours'] >= 0, json_encode($st['totals']));
check('Statistik je Person und Aktivität', count($st['people']) >= 1 && count($st['activities']) >= 1);
check('Statistik: Pünktlichkeit in Prozent', $st['totals']['on_time_pct'] === null || ($st['totals']['on_time_pct'] >= 0 && $st['totals']['on_time_pct'] <= 100));
$sa = \MomWatch\Stats::compute($friend, 30);
check('Statistik: Anna sieht keine Familien-Meldungen', !array_filter($sa['people'], fn($p) => $p['name'] === 'Mama'));
check('Statistik: Wochen und Wochentage', count($st['weeks']) >= 4 && count($st['weekdays']) === 7);

echo "App-Update\n";
$verFile = dirname(MW_ROOT) . '/VERSION';
if (is_file($verFile)) check('VERSION und MW_RELEASE gleich', trim((string) file_get_contents($verFile)) === MW_RELEASE, trim((string) file_get_contents($verFile)) . ' / ' . MW_RELEASE);
$apk = MW_ROOT . '/public/mom-watch.apk'; $meta = MW_ROOT . '/public/mom-watch.json';
check('ohne APK kein Update-Angebot', \MomWatch\App::apkInfo() === null || is_file($apk));
if (!is_file($apk)) {
    file_put_contents($apk, 'APK'); file_put_contents($meta, json_encode(['build' => 18, 'sha256' => hash('sha256', 'APK')]));
    $info = \MomWatch\App::apkInfo();
    unlink($apk); unlink($meta);
    check('APK-Build und Prüfsumme für die App', ($info['build'] ?? 0) === 18 && $info['sha256'] === hash('sha256', 'APK') && str_ends_with($info['url'], '/mom-watch.apk'));
}

echo "App von GitHub\n";
use MomWatch\AppRelease;
$ghCalls = [];
$ghBody = str_repeat('A', 1_100_000);
$ghRel = ['tag_name' => 'build-9001', 'name' => 'Mom Watch 9.0.0 (v9001)', 'assets' => [['name' => 'mom-watch.apk', 'url' => 'https://api.github.com/repos/x/y/releases/assets/7', 'digest' => 'sha256:' . hash('sha256', $ghBody)]]];
AppRelease::$fake = static function (string $m, string $p) use (&$ghCalls, &$ghRel, $ghBody): array {
    $ghCalls[] = "$m $p";
    if ($m === 'DL') return ['status' => 200, 'body' => $ghBody];
    if (str_ends_with($p, '/releases/latest')) return ['status' => 200, 'body' => json_encode($ghRel)];
    return ['status' => 200, 'body' => '{}'];
};
check('GitHub: ohne Token nichts', str_contains(AppRelease::check(), 'Kein GitHub-Token') && $ghCalls === []);
check('GitHub: falscher Token abgelehnt', AppRelease::saveToken('passwort123') !== null);
check('GitHub: Token gespeichert, nicht ausgegeben', AppRelease::saveToken('github_pat_' . str_repeat('x', 40)) === null && AppRelease::info()['token'] === true && !str_contains(json_encode(AppRelease::info()), 'github_pat_'));
check('GitHub: Token-Datei nur für den Server lesbar', (fileperms(\MomWatch\Paths::data('github-token.txt')) & 0077) === 0);
$msg = AppRelease::check();
$ai = \MomWatch\App::apkInfo();
check('GitHub: neue App geholt und angeboten', str_contains($msg, '9.0.0 (v9001)') && ($ai['build'] ?? 0) === 9001 && $ai['sha256'] === hash('sha256', $ghBody) && $ai['size'] === strlen($ghBody), $msg);
check('GitHub: Download-Datei wird ausgeliefert', \MomWatch\App::apkFile() === \MomWatch\Paths::data('app/mom-watch-v9001.apk'));
$n = count($ghCalls);
check('GitHub: gleicher Build wird nicht nochmal geladen', str_contains(AppRelease::check(), 'aktuell') && count(array_filter(array_slice($ghCalls, $n), static fn($c) => str_starts_with($c, 'DL'))) === 0);
$n = count($ghCalls);
AppRelease::maybeCheck();
check('GitHub: höchstens stündlich', count($ghCalls) === $n);
$ghRel['tag_name'] = 'build-9002'; $ghRel['assets'][0]['digest'] = 'sha256:' . str_repeat('0', 64);
check('GitHub: falsche Prüfsumme wird verworfen', str_contains(AppRelease::check(), 'Prüfsumme') && \MomWatch\App::apkInfo()['build'] === 9001 && glob(\MomWatch\Paths::data('app/.dl-*')) === []);
foreach ([9002, 9003, 9004] as $b) { $ghRel['tag_name'] = "build-$b"; $ghRel['assets'][0]['digest'] = 'sha256:' . hash('sha256', $ghBody); AppRelease::check(); }
check('GitHub: nur die letzten zwei behalten', count(glob(\MomWatch\Paths::data('app/*.apk'))) === 2 && \MomWatch\App::apkInfo()['build'] === 9004);
check('GitHub: Token entfernen', AppRelease::saveToken('') === null && AppRelease::info()['token'] === false);
exec('rm -rf ' . escapeshellarg(\MomWatch\Paths::data('app')));
AppRelease::$fake = null;

echo "Chat und Anmelden aus der App\n";
use MomWatch\Chat;
$sent = []; $fcmSent = [];
$ch = Chat::resolve('n-' . $hikers['id'], $chris);
check('Chat ans Netzwerk erlaubt', $ch !== null && $ch['name'] === 'Wanderfreunde');
check('Chat in fremdem Netzwerk verboten', Chat::resolve('n-' . $hikers['id'], $bro) === null);
check('Chat mit Mama nicht möglich', Chat::resolve('p-' . $mama['id'], $chris) === null);
check('leere Nachricht abgelehnt', Chat::send($ch, $chris, '   ') !== null);
check('Nachricht ans Netzwerk', Chat::send($ch, $chris, "Wer kommt mit?\nSamstag 8 Uhr") === null);
check('…Anna bekommt eine Meldung', (bool) array_filter($sent, fn($m) => $m['topic'] === $friend['ntfy_topic'] && str_contains($m['title'], 'Wanderfreunde') && str_contains($m['click'], '/nachrichten/n-')));
$ov = Chat::overview($friend);
$row = array_values(array_filter($ov, fn($c) => $c['key'] === 'n-' . $hikers['id']))[0] ?? [];
check('…ungelesen bei Anna', ($row['unread'] ?? 0) === 1 && ($row['last_from'] ?? '') === 'Christoph');
$msgs = Chat::messages(Chat::resolve('n-' . $hikers['id'], $friend), $friend);
check('…lesen markiert als gelesen', count($msgs) === 1 && !$msgs[0]['mine'] && Chat::unreadTotal($friend) === 0);
$dm = Chat::resolve('p-' . $chris['id'], $friend);
check('Nachricht an eine Person', $dm !== null && Chat::send($dm, $friend, 'Ich komme!') === null);
$back = Chat::messages(Chat::resolve('p-' . $friend['id'], $chris), $chris);
check('…kommt bei Christoph an, nicht beim Bruder', count($back) === 1 && $back[0]['from'] === 'Anna'
    && Chat::messages(Chat::resolve('n-' . $hikers['id'], $chris), $chris)[0]['mine'] === true && !array_filter(Chat::overview($bro), fn($c) => $c['unread'] > 0));
$png = base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
$sent = [];
check('Bild im Chat ohne Text', Chat::send($dm, $friend, '', ['name' => 'urlaub.png', 'data' => $png]) === null);
$img = array_values(array_filter(Chat::messages(Chat::resolve('p-' . $friend['id'], $chris), $chris), fn($g) => $g['file'] !== null))[0] ?? null;
check('…als Bild erkannt (am Inhalt)', $img && $img['file']['image'] && $img['file']['mime'] === 'image/png' && $img['file']['name'] === 'urlaub.png');
check('…Push sagt nur „Neues Foto“', str_contains(json_encode($sent, JSON_UNESCAPED_UNICODE), 'Neues Foto'), json_encode($sent, JSON_UNESCAPED_UNICODE));
check('…Christoph darf es laden', ($f = Chat::file(Chat::resolve('p-' . $friend['id'], $chris), $chris, $img['id'])) !== null && \MomWatch\Vault::openBytes((string) file_get_contents($f['path'])) === $png);
check('…der Bruder nicht', Chat::resolve('p-' . $friend['id'], $bro) === null || Chat::file(Chat::resolve('p-' . $friend['id'], $bro), $bro, $img['id']) === null);
check('…und nicht über einen anderen Chat', Chat::file(Chat::resolve('n-' . $hikers['id'], $chris), $chris, $img['id']) === null);
check('HTML als „Bild“ getarnt wird nur Download', Chat::sniff('<html><script>alert(1)</script>') === 'application/octet-stream' && Chat::sniff('%PDF-1.4') === 'application/pdf');
check('Dateiname ohne Pfad', Chat::send($dm, $friend, 'Plan', ['name' => '../../etc/passwd', 'data' => 'x']) === null
    && !array_filter(Chat::messages(Chat::resolve('p-' . $friend['id'], $chris), $chris), fn($g) => $g['file'] && str_contains($g['file']['name'], '/')));
check('zu große Datei abgelehnt', Chat::send($dm, $friend, '', ['name' => 'a.bin', 'data' => str_repeat('a', Chat::MAX_FILE + 1)]) !== null);
$sent = [];
Chat::send($dm, $friend, 'Geheimer Treffpunkt beim Brunnen');
check('Push ohne Nachrichtentext', !str_contains(json_encode($sent, JSON_UNESCAPED_UNICODE), 'Brunnen') && str_contains(json_encode($sent, JSON_UNESCAPED_UNICODE), 'Neue Nachricht'));
check('Datenbank enthält keinen Klartext', !\MomWatch\Db::value("SELECT COUNT(*) FROM {messages} WHERE body LIKE '%Brunnen%' OR body LIKE '%Ich komme%' OR file_name LIKE '%urlaub%'")
    && \MomWatch\Db::value("SELECT COUNT(*) FROM {messages} WHERE body LIKE 'v1:%'") > 0, 'evtl. alte unverschlüsselte Zeilen');
check('…aber lesbar im Chat', str_contains(json_encode(Chat::messages(Chat::resolve('p-' . $friend['id'], $chris), $chris), JSON_UNESCAPED_UNICODE), 'Brunnen'));
$f = Chat::file(Chat::resolve('p-' . $friend['id'], $chris), $chris, $img['id']);
check('Datei auf der Platte verschlüsselt', !str_contains((string) file_get_contents($f['path']), 'IHDR') && \MomWatch\Vault::openBytes((string) file_get_contents($f['path'])) === $png);
\MomWatch\Db::insert('messages', ['id' => \MomWatch\Db::id(), 'network_id' => null, 'to_member' => $chris['id'], 'from_member' => $friend['id'], 'body' => 'alt und offen', 'created_at' => time()]);
check('alte Nachrichten werden nachträglich verschlüsselt', Chat::sealLegacy() >= 1 && !\MomWatch\Db::value("SELECT COUNT(*) FROM {messages} WHERE body LIKE '%alt und offen%'")
    && str_contains(json_encode(Chat::messages(Chat::resolve('p-' . $friend['id'], $chris), $chris), JSON_UNESCAPED_UNICODE), 'alt und offen'));
check('Schlüssel nur für den Server lesbar', (fileperms(\MomWatch\Paths::data('vault.key')) & 0077) === 0);
check('Vorschau für Foto und Datei', Chat::preview(['body' => '', 'file_id' => 'x', 'file_mime' => 'image/png', 'file_name' => 'a.png']) === '📷 Foto'
    && Chat::preview(['body' => '', 'file_id' => 'x', 'file_mime' => 'application/pdf', 'file_name' => 'Plan.pdf']) === '📎 Plan.pdf');
// Reaktionen
$chMsg = Chat::messages(Chat::resolve('n-' . $hikers['id'], $friend), $friend)[0];
check('Reaktion setzen', Chat::react(Chat::resolve('n-' . $hikers['id'], $friend), $friend, $chMsg['id'], '👍') === null);
check('…zweite Person, anderer Smiley', Chat::react(Chat::resolve('n-' . $hikers['id'], $chris), $chris, $chMsg['id'], '❤️') === null);
$rx = array_column(Chat::reactions([$chMsg['id']], $chris)[$chMsg['id']] ?? [], null, 'emoji');
check('…gruppiert, mit „meine“ und Namen', count($rx) === 2 && ($rx['👍']['names'] ?? []) === ['Anna'] && !$rx['👍']['mine'] && $rx['❤️']['mine']);
check('…hängt an der Nachricht', count(Chat::messages(Chat::resolve('n-' . $hikers['id'], $chris), $chris)[0]['reactions'] ?? []) === 2);
Chat::react(Chat::resolve('n-' . $hikers['id'], $chris), $chris, $chMsg['id'], '👍');
$rx = Chat::reactions([$chMsg['id']], $chris)[$chMsg['id']] ?? [];
check('…ändern statt zweite Reaktion', count($rx) === 1 && $rx[0]['count'] === 2 && $rx[0]['mine']);
Chat::react(Chat::resolve('n-' . $hikers['id'], $chris), $chris, $chMsg['id'], '👍');
check('…gleicher Smiley noch einmal entfernt', (Chat::reactions([$chMsg['id']], $chris)[$chMsg['id']][0]['count'] ?? 0) === 1);
check('…nur Smileys', Chat::react(Chat::resolve('n-' . $hikers['id'], $chris), $chris, $chMsg['id'], '<b>') !== null
    && Chat::react(Chat::resolve('n-' . $hikers['id'], $chris), $chris, $chMsg['id'], 'ok') !== null);
check('…nicht über fremden Chat', Chat::react(Chat::resolve('p-' . $friend['id'], $chris), $chris, $chMsg['id'], '👍') !== null);
check('…recentIds enthält die Nachricht', in_array($chMsg['id'], Chat::recentIds(Chat::resolve('n-' . $hikers['id'], $chris), $chris), true));

$nonce = bin2hex(random_bytes(16));
check('App-Login: wartet vor der Anmeldung', \MomWatch\Auth::loginPoll($nonce, 'Pixel') === null);
\MomWatch\Auth::approveAppLogin($nonce, $friend);
$lg = \MomWatch\Auth::loginPoll($nonce, 'Pixel');
check('App-Login: nach der Anmeldung Geräte-Token', strlen($lg['token'] ?? '') === 64 && $lg['member']['id'] === $friend['id']);
check('App-Login: nur einmal', \MomWatch\Auth::loginPoll($nonce, 'Pixel') === null);

echo "Ende-zu-Ende\n";
require_once __DIR__ . '/E2eRef.php';
use MomWatch\E2e;
$kc = E2eRef::keypair(); $kf = E2eRef::keypair(); $kb = E2eRef::keypair();
check('Schlüssel melden', E2e::saveKey($chris, base64_encode($kc['pk']), 'app') === null && E2e::saveKey($friend, base64_encode($kf['pk']), 'web') === null && E2e::saveKey($bro, base64_encode($kb['pk']), 'app') === null);
check('…fremden Schlüssel nicht übernehmen', E2e::saveKey($bro, base64_encode($kc['pk']), 'app') !== null && E2e::saveKey($bro, 'kaputt', 'app') !== null);
$dmc = Chat::resolve('p-' . $friend['id'], $chris);
$ks = E2e::keysFor(E2e::chatMembers($dmc, $chris));
check('Schlüssel eines Direkt-Chats: nur die beiden', count($ks['keys']) === 2 && !in_array(base64_encode($kb['pk']), array_column($ks['keys'], 'pub'), true));
$env = E2eRef::seal(json_encode(['text' => 'Treffpunkt Schutzhaus 14 Uhr']), array_map(fn($k) => base64_decode($k['pub']), $ks['keys']));
$sent = [];
check('E2E-Nachricht senden', Chat::send($dmc, $chris, '', null, ['env' => $env, 'kind' => 'text']) === null);
check('…Server speichert keinen Klartext', !\MomWatch\Db::value("SELECT COUNT(*) FROM {messages} WHERE body LIKE '%Schutzhaus%'") && !str_contains(json_encode($sent), 'Schutzhaus'));
$e2l = array_values(array_filter(Chat::messages(Chat::resolve('p-' . $chris['id'], $friend), $friend), fn($g) => $g['e2e'] && !$g['file'])); $last = $e2l[0] ?? null;
check('…Anna kann sie öffnen, der Bruder nicht', $last && $last['e2e'] && json_decode((string) E2eRef::open($last['e2e'], $kf), true)['text'] === 'Treffpunkt Schutzhaus 14 Uhr' && E2eRef::open($last['e2e'], $kb) === null);
check('…ungültiger Umschlag abgelehnt', Chat::send($dmc, $chris, '', null, ['env' => '{"v":1}', 'kind' => 'text']) !== null);
$f = E2eRef::sealFile('PDFDATEN');
$env2 = E2eRef::seal(json_encode(['text' => '', 'file' => ['name' => 'Route.pdf', 'mime' => 'application/pdf', 'size' => 8, 'key' => $f['key'], 'nonce' => $f['nonce']]]), array_map(fn($k) => base64_decode($k['pub']), $ks['keys']));
check('E2E-Datei senden', Chat::send($dmc, $chris, '', null, ['env' => $env2, 'kind' => 'file', 'blob' => $f['blob']]) === null);
$e2l = array_values(array_filter(Chat::messages(Chat::resolve('p-' . $chris['id'], $friend), $friend), fn($g) => $g['e2e'] && $g['file'])); $fm = $e2l[0] ?? null;
$fr = Chat::file(Chat::resolve('p-' . $chris['id'], $friend), $friend, $fm['id']);
$meta = json_decode((string) E2eRef::open($fm['e2e'], $kf), true)['file'];
check('…Datei auf dem Server nur Geheimtext, Anna kann sie öffnen', $fr && !str_contains((string) file_get_contents($fr['path']), 'PDFDATEN') && E2eRef::openFile((string) file_get_contents($fr['path']), $meta['key'], $meta['nonce']) === 'PDFDATEN' && $fm['file']['name'] === '');
check('…Vorschau ohne Inhalt', Chat::preview(['body' => 'e2e:{}', 'file_mime' => 'e2e/file']) === '🔒 📎 Datei' && Chat::preview(['body' => 'e2e:{}', 'file_mime' => null]) === '🔒 Nachricht');
// Check-in mit verschlüsseltem Link und Standort
$nk = E2e::keysFor(E2e::networkMembers($friend, [$hikers['id']]));
check('Schlüssel eines Netzwerks (inkl. mir)', in_array(base64_encode($kf['pk']), array_column($nk['keys'], 'pub'), true) && in_array(base64_encode($kc['pk']), array_column($nk['keys'], 'pub'), true));
$sec = E2eRef::seal(json_encode(['link' => 'https://komoot.de/tour/42', 'lat' => 47.6, 'lng' => 15.1]), array_map(fn($k) => base64_decode($k['pub']), $nk['keys']));
$sent = [];
$tc = \MomWatch\Checkins::start($friend, 'wandern', 120, ['lat' => 1, 'lng' => 2], ['networks' => [$hikers['id']], 'link' => 'https://klartext.example', 'secret' => $sec, 'secret_loc' => true]);
check('Meldung mit verschlüsseltem Link/Standort: kein Klartext gespeichert', $tc['secret'] !== null && $tc['link'] === null && $tc['lat'] === null && (int) $tc['loc_at'] > 0);
check('…Push enthält weder Link noch Ort', !str_contains(json_encode($sent), 'komoot') && !str_contains(json_encode($sent), 'klartext') && !str_contains(json_encode($sent), '47.6'));
check('…Christoph kann sie öffnen', json_decode((string) E2eRef::open($tc['secret'], $kc), true)['link'] === 'https://komoot.de/tour/42');
check('…Alarmtext verweist auf die App', str_contains(\MomWatch\Logic::locationText($tc), 'verschlüsselt'));
$tc2 = \MomWatch\Checkins::location($tc, [], E2eRef::seal(json_encode(['lat' => 47.7, 'lng' => 15.2]), array_map(fn($k) => base64_decode($k['pub']), $nk['keys'])));
check('Standort-Update verschlüsselt', $tc2['secret'] !== $tc['secret'] && $tc2['lat'] === null);
$tt = \MomWatch\Checkins::track($tc2);
check('Route verschlüsselt: nur Umschläge, kein Klartext', count($tt) >= 1 && isset($tt[0]['secret']) && !isset($tt[0]['lat'])
    && json_decode((string) E2eRef::open($tt[count($tt) - 1]['secret'], $kc), true)['lat'] === 47.7);
\MomWatch\Checkins::finish($tc2);
check('Route bleibt nach dem Ende im Verlauf (90 Tage)', \MomWatch\Checkins::purgeTracks() === 0 && \MomWatch\Checkins::track($tc2) !== []
    && \MomWatch\Checkins::purgeTracks(time() + 89 * 86400) === 0 && \MomWatch\Checkins::TRACK_KEEP_DAYS === 90);
check('…Verlauf weiß, welche Tour eine Route hat', \MomWatch\Checkins::withTrack([$tc2['id'], $tc['id'], 'kein-id']) === [$tc2['id'] => true]);
\MomWatch\Checkins::purgeTracks(time() + \MomWatch\Checkins::TRACK_KEEP + 60);
check('…danach gelöscht', \MomWatch\Checkins::track($tc2) === []);

echo "Akku\n";
use MomWatch\Battery;
$sent = [];
check('Akku 40 %: keine Warnung', Battery::report($friend, 40, false) === false && $sent === []);
$tp = static fn($m) => \MomWatch\Members::get($m['id'])['ntfy_topic'] ?? '-';
check('Akku 15 %: Warnung an sie selbst und ihre Netzwerke', Battery::report($friend, 15, false) === true
    && in_array($tp($friend), array_column($sent, 'topic'), true) && in_array($tp($chris), array_column($sent, 'topic'), true)
    && str_contains(json_encode($sent, JSON_UNESCAPED_UNICODE), 'Akku nur noch 15 %'), json_encode($sent, JSON_UNESCAPED_UNICODE));
check('…nicht an Mama', !in_array($tp($mama), array_column($sent, 'topic'), true));
$sent = [];
check('…nur einmal', Battery::report($friend, 12, false) === false && $sent === []);
check('…Christoph sieht den Akku in der Übersicht', ($lb = Battery::lowPeers($chris)) && $lb[0]['level'] === 12);
check('beim Laden keine Warnung und wieder scharf', Battery::report($friend, 10, true) === false && Battery::lowPeers($chris) === [] && Battery::report($friend, 14, false) === true);
Battery::report($friend, 80, false);

echo "Akku und Schritte pro Tour\n";
use MomWatch\Steps;
$tr = Checkins::start($friend, 'wandern', 120, null, ['meter' => ['battery' => 90, 'charging' => false, 'steps' => 10000]]);
check('Tour merkt Akku und Schritte zum Start', (int) $tr['battery_start'] === 90 && (int) $tr['steps_start'] === 10000 && (int) $tr['steps'] === 0);
Battery::report($friend, 84, false, 12500, []);
$tr = Checkins::load($tr['id']);
check('…Meldungen unterwegs zählen in die Tour', (int) $tr['battery_end'] === 84 && (int) $tr['steps'] === 2500 && (int) $tr['battery_charged'] === 0);
Checkins::finish($tr, null, null, Steps::meterIn(['battery' => 81, 'charging' => false, 'steps' => 14210]));
$tr = Checkins::load($tr['id']);
check('…beim Ende: Verbrauch und Schritte im Verlauf', (int) $tr['battery_end'] === 81 && (int) $tr['steps'] === 4210
    && Steps::tripLine($tr) === '🔋 −9 % (90 → 81 %) · 👣 4.210 Schritte', Steps::tripLine($tr));
$j = \MomWatch\Api::checkin($tr);
check('…und in der App-Schnittstelle', $j['battery_start'] === 90 && $j['battery_end'] === 81 && $j['steps'] === 4210 && $j['battery_charged'] === false);
Battery::report($friend, 50, false, 20000, []);
check('…nach dem Ende ändert sich nichts mehr', (int) Checkins::load($tr['id'])['steps'] === 4210);
$tr = Checkins::start($friend, 'rad', 60); // ohne Werte aus der Anfrage: frisch gemeldete der Person
check('Tour ohne Werte nimmt die zuletzt gemeldeten', (int) $tr['battery_start'] === 50 && (int) $tr['steps_start'] === 20000);
Battery::report($friend, 70, true, 20100, []);
Checkins::cancel(Checkins::load($tr['id']), 'Regen');
$tr = Checkins::load($tr['id']);
check('…zwischendurch geladen wird erkannt', (int) $tr['battery_charged'] === 1 && str_contains(Steps::tripLine($tr), 'geladen') && (int) $tr['steps'] === 100);
$tr = Checkins::start($friend, 'spazieren', 60, null, ['starts_at' => time() + 3600]);
check('Geplante Tour: noch keine Startwerte', $tr['battery_start'] === null && $tr['steps_start'] === null);
Db::update('checkins', ['started_at' => time() - 60], 'id = ?', [$tr['id']]);
Battery::report($friend, 66, false, 30000, []);
$tr = Checkins::load($tr['id']);
check('…erste Meldung nach dem Start wird zum Startwert', (int) $tr['battery_start'] === 66 && (int) $tr['steps_start'] === 30000 && (int) $tr['steps'] === 0);
Battery::report($friend, 65, false, 29000, []); // App neu installiert: Summe kleiner
check('…kleinere Summe (neu installiert) zählt ab dort weiter', (int) Checkins::load($tr['id'])['steps_start'] === 29000);
Checkins::finish(Checkins::load($tr['id']));
check('Tour ohne Android-Werte: keine Zeile im Verlauf', Steps::tripLine(['battery_start' => null, 'battery_end' => null, 'steps' => null]) === '');

echo "Schritte pro Tag und Statistik\n";
$today = (new DateTimeImmutable('today', new DateTimeZone('Europe/Vienna')));
$d = static fn(int $back) => $today->modify("-$back days")->format('Y-m-d');
$dayOf = static fn(string $id, string $day) => (int) Db::value('SELECT steps FROM {steps_daily} WHERE member_id = ? AND day = ?', [$id, $day]);
check('Tages-Schritte kommen nur aus Touren (4.210 + 100)', $dayOf($friend['id'], $d(0)) === 4310, (string) $dayOf($friend['id'], $d(0)));
Battery::report($friend, 80, false, 50000, [$d(0) => 99999, $d(1) => 12000]); // ohne Tour, alte App schickt ganzen Tag
check('…ohne eigene Tour wird nichts gezählt (auch nicht von alten Apps)', $dayOf($friend['id'], $d(0)) === 4310 && $dayOf($friend['id'], $d(1)) === 0);
Steps::addDay($friend['id'], $d(1), 999999);
check('…Messfehler gedeckelt', $dayOf($friend['id'], $d(1)) === Steps::MAX_DAY);
Db::run('DELETE FROM {kv} WHERE k = ?', ['steps_trip_only']);
Db::run('DELETE FROM {steps_daily}');
Db::insert('steps_daily', ['member_id' => $friend['id'], 'day' => $d(0), 'steps' => 15000, 'updated_at' => time()]); // Ganztag aus 0.36–0.38
Steps::tripOnly();
check('Update: alte Ganztags-Werte werden aus den Touren neu aufgebaut', $dayOf($friend['id'], $d(0)) === 4310 && (int) Db::value('SELECT COUNT(*) FROM {steps_daily}') === 1);
Steps::tripOnly();
check('…nur einmal', $dayOf($friend['id'], $d(0)) === 4310);
Steps::addDay($chris['id'], $d(0), 8000);
Db::insert('steps_daily', ['member_id' => $chris['id'], 'day' => $d(2), 'steps' => 2000, 'updated_at' => time()]);
Db::insert('steps_daily', ['member_id' => $chris['id'], 'day' => $today->modify('-400 days')->format('Y-m-d'), 'steps' => 100, 'updated_at' => time()]);
$sw = Steps::stats($chris, 'week');
$pc = array_values(array_filter($sw['people'], fn($p) => $p['me']))[0];
check('Woche: 7 Tage ab Montag', count($sw['buckets']) === 7 && (new DateTimeImmutable($sw['buckets'][0]))->format('N') === '1' && $sw['label'] === 'Diese Woche');
check('Woche: eigene Schritte heute im richtigen Balken', $pc['series'][array_search($d(0), $sw['buckets'], true)] === 8000);
check('Woche: Christoph sieht Anna (gemeinsames Netzwerk)', in_array('Anna', array_column($sw['people'], 'name'), true));
$sf = Steps::stats($friend, 'week');
check('…Anna sieht Mama nicht (kein gemeinsames Netzwerk)', !in_array('Mama', array_column($sf['people'], 'name'), true));
$sd = Steps::stats($chris, 'day');
$pc = array_values(array_filter($sd['people'], fn($p) => $p['me']))[0];
check('Tag: heute mit Schnitt der 7 Tage davor', $sd['label'] === 'Heute' && $pc['total'] === 8000 && $pc['avg7'] === 2000 && count($sd['buckets']) === 1);
check('Tag: wer zählt, steht vor wem nicht', $sd['people'][0]['counts'] === true && end($sd['people'])['counts'] === false || count(array_filter($sd['people'], fn($p) => !$p['counts'])) === 0);
$sm = Steps::stats($chris, 'month');
check('Monat: alle Tage des Monats', count($sm['buckets']) === (int) $today->format('t') && $sm['buckets'][0] === $today->format('Y-m-01'));
$sy = Steps::stats($chris, 'year');
$pc = array_values(array_filter($sy['people'], fn($p) => $p['me']))[0];
check('Jahr: 12 Monate, Summe und bester Tag', count($sy['buckets']) === 12 && $pc['best'] === 8000 && $pc['best_day'] === $d(0)
    && array_sum($pc['series']) === $pc['total'] && $pc['total'] === 8000 + ($d(2) >= $today->format('Y-01-01') ? 2000 : 0));
check('Jahr: ältere Zeiträume vorhanden → mehr', $sy['more'] === true);
$sy1 = Steps::stats($chris, 'year', 1);
check('Vorjahr per offset', $sy1['from'] === ((int) $today->format('Y') - 1) . '-01-01' && $sy1['label'] === (string) ((int) $today->format('Y') - 1));
$nets = \MomWatch\Networks::of($chris['id']);
$sn = Steps::stats($chris, 'week', 0, $nets[0]['id']);
check('Netzwerk: nur dessen Mitglieder', $sn['network'] === $nets[0]['id'] && count($sn['people']) === count(\MomWatch\Networks::members($nets[0]['id'])));
check('Fremdes Netzwerk wird ignoriert', Steps::stats($friend, 'week', 0, 'gibtsnicht12345')['network'] === null);
check('Label Woche/Monat', Steps::label('week', new DateTimeImmutable('2026-12-07'), 2) === 'KW 50 · 7.12.–13.12.' && Steps::label('month', new DateTimeImmutable('2026-03-01'), 1) === 'März 2026'
    && Steps::label('month', new DateTimeImmutable('2026-01-01'), 1) === 'Jänner 2026');

echo "Hilfe\n";
use MomWatch\Help;
$sent = [];
check('Frage stellen', Help::ask($friend, 'Wie lade ich meinen Bruder ein?') === null);
check('…Verwalter bekommt eine Meldung', str_contains(json_encode($sent, JSON_UNESCAPED_UNICODE), 'Frage von Anna'), json_encode($sent, JSON_UNESCAPED_UNICODE));
$hq = Help::mine($friend)[0];
check('…steht bei ihr, noch ohne Antwort', $hq['question'] === 'Wie lade ich meinen Bruder ein?' && $hq['answer'] === null);
check('…nur Verwalter dürfen antworten', Help::answer($bro, $hq['id'], 'x') !== null);
check('Antworten', Help::answer($chris, $hq['id'], 'Netzwerke › Familie › Einladen') === null && Help::mine($friend)[0]['answer'] === 'Netzwerke › Familie › Einladen');
check('…Posteingang des Verwalters', Help::inbox()[0]['from'] === 'Anna' && !\MomWatch\Db::value("SELECT COUNT(*) FROM {help_questions} WHERE question LIKE '%Bruder%'"));

echo "Täglicher Check-in\n";
use MomWatch\Daily;
foreach (\MomWatch\Db::all("SELECT id FROM {checkins} WHERE status IN ('active','due','escalated','sos')") as $r) Checkins::finish(Checkins::load($r['id']));
Db::run('UPDATE {devices} SET fcm_token = ? WHERE member_id = ?', ['tok-chris', $chris['id']]);
$tzv = new DateTimeZone('Europe/Vienna');
$d0 = (new DateTimeImmutable('2030-03-04 00:00', $tzv))->getTimestamp(); // Montag
check('Bruder darf Mama nicht einrichten (kein Moderator)', Daily::save($bro, $mama['id'], ['times' => ['09:00']], $d0) !== null);
check('Mama richtet sich nicht selbst ein', Daily::save($mama, $mama['id'], ['times' => ['09:00']], $d0) !== null);
$sent = []; $fcmSent = [];
check('Christoph (Gründer) richtet Mama ein', Daily::save($chris, $mama['id'], ['times' => ['20:00', '9:00', 'x'], 'days' => '7123456', 'repeat_min' => 4, 'grace_min' => 29], $d0) === null);
$pl = Daily::plan($mama['id']);
check('…Zeiten sortiert, Werte gerundet', $pl['times'] === ['09:00', '20:00'] && $pl['days'] === '1234567' && (int) $pl['repeat_min'] === 3 && (int) $pl['grace_min'] === 30, json_encode($pl));
check('…Mama erfährt es', (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-mama' && $m['data']['type'] === 'daily_info'));
check('Termine nach Wiener Zeit', Daily::dueTimes($pl, $d0, $d0 + 86399) === [$d0 + 9 * 3600, $d0 + 20 * 3600]);
check('nächster Termin', Daily::nextDue($pl, $d0 + 10 * 3600) === $d0 + 20 * 3600);
$nine = $d0 + 9 * 3600;
$sent = []; $fcmSent = [];
Daily::tick($nine - 60);
check('vor 9:00 nichts', $fcmSent === [] && Daily::openSlot($mama['id']) === null);
Daily::tick($nine + 30);
$sl = Daily::openSlot($mama['id']);
check('9:00: Termin offen, Mama bekommt den Wecker (FCM)', $sl && (int) $sl['due_at'] === $nine
    && (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-mama' && $m['data']['type'] === 'daily_due' && $m['data']['alarm'] === '1'));
check('…Netzwerk noch nicht', !array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris'));
$fcmSent = [];
Daily::tick($nine + 90);
check('…nicht schon nach 1 Min. wieder', $fcmSent === []);
Daily::tick($nine + 200);
check('…nach 3 Min. wieder', count(array_filter($fcmSent, fn($m) => $m['data']['type'] === 'daily_due')) === 1);
$sent = []; $fcmSent = [];
Daily::tick($nine + 30 * 60 + 5);
check('nach 30 Min.: „noch nicht gemeldet“ an Christoph und Bruder', (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris' && $m['data']['type'] === 'daily_missed')
    && (bool) array_filter($sent, fn($m) => $m['topic'] === $bro['ntfy_topic'] && str_contains($m['title'], 'noch nicht gemeldet')));
$miss = array_values(array_filter($sent, fn($m) => $m['topic'] === $bro['ntfy_topic']))[0] ?? [];
check('…ntfy mit „Ich kümmere mich“ und Anrufen', str_contains(json_encode($miss['actions'] ?? [], JSON_UNESCAPED_UNICODE), 'Ich kümmere mich')
    && str_contains(json_encode($miss['actions'] ?? []), 'tel:'), json_encode($miss, JSON_UNESCAPED_UNICODE));
check('…Anna (anderes Netzwerk) bekommt nichts', !array_filter($sent, fn($m) => $m['topic'] === $friend['ntfy_topic']));
$sent = []; $fcmSent = [];
Daily::tick($nine + 60 * 60 + 5);
check('nach 60 Min.: Alarm', (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris' && $m['data']['type'] === 'daily_alarm' && $m['data']['alarm'] === '1'));
$sent = []; $fcmSent = [];
$r = Daily::answer($mama, 'ok', '', null, null, $nine + 61 * 60);
check('Mama meldet Grün: Termin erledigt', ($r['slot']['status'] ?? '') === 'ok' && Daily::openSlot($mama['id']) === null);
check('…Entwarnung ans Netzwerk (war schon gemeldet)', (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris' && $m['data']['type'] === 'daily_ok'));
check('…Wecker auf Mamas Handy aus', (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-mama' && $m['data']['type'] === 'daily_stop'));
$sent = []; $fcmSent = [];
$r = Daily::answer($mama, 'ok', '', null, null, $d0 + 19 * 3600 + 40 * 60);
check('Grün 20 Min. vor 20:00 zählt für 20:00 – still', ($r['slot']['due_at'] ?? 0) === $d0 + 20 * 3600 && !array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris') && $sent === []);
Daily::tick($d0 + 20 * 3600 + 60);
check('…um 20:00 kein Wecker mehr', !array_filter($fcmSent, fn($m) => $m['data']['type'] === 'daily_due'));
$sent = []; $fcmSent = [];
$r = Daily::answer($mama, 'problem', 'Bitte ruft mich an', null, null, $d0 + 21 * 3600);
check('Gelb zwischendurch → Netzwerk mit Grund', ($r['slot']['status'] ?? '') === 'problem'
    && (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris' && $m['data']['type'] === 'daily_problem' && str_contains($m['data']['body'], 'Bitte ruft mich an')));
check('Bruder kümmert sich', Daily::care($bro, $r['slot']['id']) === null);
$b = Daily::board($chris, $d0 + 21 * 3600 + 60);
check('Übersicht: Mama mit Gelb, kümmert sich: Bruder', ($b[0]['name'] ?? '') === 'Mama' && $b[0]['latest']['status'] === 'problem' && $b[0]['latest']['handled_by'] === 'Bruder'
    && $b[0]['week'][6]['codes'] === ['ok', 'ok', 'problem'], json_encode($b, JSON_UNESCAPED_UNICODE));
check('Anna sieht Mama nicht', Daily::board($friend, $d0 + 21 * 3600) === []);
check('Anna darf nicht kümmern', Daily::care($friend, $r['slot']['id']) !== null);
$sent = []; $fcmSent = [];
$r = Daily::answer($mama, 'alarm', 'gestürzt', ['lat' => 47.2, 'lng' => 15.5], null, $d0 + 22 * 3600);
$ck = Checkins::openFor($mama['id']);
check('Rot → Notruf wie Hilfe-Knopf (Alarm, Standort)', $ck && $ck['status'] === 'sos' && str_contains((string) $ck['sos_reason'], 'gestürzt') && $r['slot']['checkin_id'] === $ck['id']
    && (bool) array_filter($fcmSent, fn($m) => $m['token'] === 'tok-chris' && $m['data']['type'] === 'sos' && $m['data']['alarm'] === '1'));
Checkins::finish($ck);
$nine2 = $d0 + 86400 + 9 * 3600;
$mi = Daily::mine($mama, $nine2 + 20);
check('Wecker läutet, Cron war noch nicht da: App sieht den Termin trotzdem offen', ($mi['open']['due_at'] ?? 0) === $nine2, json_encode($mi));
$sent = []; $fcmSent = [];
$r = Daily::answer($mama, 'ok', '', null, null, $nine2 + 40);
Daily::tick($nine2 + 300);
check('…Antwort zählt für diesen Termin, danach kein Wecker', ($r['slot']['due_at'] ?? 0) === $nine2 && ($r['slot']['status'] ?? '') === 'ok'
    && !array_filter($fcmSent, fn($m) => $m['data']['type'] === 'daily_due'));
check('Pausieren schließt offene Termine', Daily::save($chris, $mama['id'], ['times' => ['09:00'], 'paused_until' => $d0 + 5 * 86400], $d0 + 2 * 86400) === null
    && Daily::nextDue(Daily::plan($mama['id']), $d0 + 2 * 86400) === $d0 + 5 * 86400 + 9 * 3600);
$fcmSent = [];
Daily::tick($d0 + 3 * 86400 + 9 * 3600 + 10);
check('…in der Pause kein Wecker', $fcmSent === []);
check('Selbst einrichten (Christoph)', Daily::save($chris, $chris['id'], ['times' => ['21:00'], 'networks' => [$hikers['id']]], $d0) === null
    && Daily::networksOf($chris['id']) === [$hikers['id']]);
check('…nur Wanderfreunde sehen es', Daily::visibleTo($chris['id'], $friend) && !Daily::visibleTo($chris['id'], $bro));
check('Entfernen', Daily::save($chris, $chris['id'], ['delete' => 1]) === null && Daily::plan($chris['id']) === null);

echo "Webseite\n";
$pj = \MomWatch\Site::publicJson();
check('Webseite: Standardtexte', $pj['site']['title1'] !== '' && $pj['site']['impressum'] === '' && $pj['server']['release'] === MW_RELEASE);
check('Webseite: falsche Kontakt-Adresse abgelehnt', \MomWatch\Site::save(['contact' => 'keine-mail']) !== null);
check('Webseite: speichern', \MomWatch\Site::save(['impressum' => "Christoph Muster\r\nWien", 'title1' => '', 'contact' => 'info@example.at']) === null);
$ss = \MomWatch\Site::settings();
check('Webseite: Impressum mit Zeilen, leere Überschrift = Standard', $ss['impressum'] === "Christoph Muster\nWien" && $ss['title1'] === \MomWatch\Site::DEFAULTS['title1'] && $ss['contact'] === 'info@example.at');

// Spenden-Link: optional, nur https
check('Spenden: ohne Link kein Knopf', \MomWatch\Site::donate() === null);
check('Spenden: http abgelehnt', \MomWatch\Site::save(['donate_url' => 'http://paypal.me/x']) !== null);
check('Spenden: https gespeichert, Standardtext', \MomWatch\Site::save(['donate_url' => 'https://paypal.me/x']) === null
    && (\MomWatch\Site::donate()['text'] ?? '') === \MomWatch\Site::DONATE_DEFAULT);

// Ohne Netz gemeldet: echte Zeit wird übernommen (höchstens 12 Std. zurück)
$late = Checkins::start($mama, 'garten', 60);
$t0 = time() - 600;
Db::run('UPDATE {checkins} SET started_at = ? WHERE id = ?', [time() - 3600, $late['id']]);
$late = Checkins::load($late['id']);
Checkins::finish($late, null, $t0);
check('Offline beendet: Endzeit = Zeit des Drückens', (int) Checkins::load($late['id'])['ended_at'] === $t0);
$late2 = Checkins::start($mama, 'garten', 60);
Checkins::finish($late2, null, time() - 86400);
check('Offline beendet: zu alte Zeit wird ignoriert', (int) Checkins::load($late2['id'])['ended_at'] >= time() - 5);
check('Bin zurück vs. angekommen', Logic::finishLabel(['activity' => 'wandern']) === 'Bin zurück'
    && Logic::finishLabel(['activity' => 'reise']) === 'Bin angekommen'
    && Logic::finishLabel(['activity' => 'wandern', 'activity_label' => 'Arbeitsweg']) === 'Bin angekommen');
$gs = Checkins::start($mama, 'gassi', 30);
check('Neue Aktivität Gassi gehen bleibt erhalten', Checkins::load($gs['id'])['activity'] === 'gassi'
    && Logic::actOf(Checkins::load($gs['id']))['emoji'] === '🐕' && Logic::finishLabel(['activity' => 'friseur']) === 'Bin zurück'
    && Logic::finishLabel(['activity' => 'auto']) === 'Bin angekommen');
Checkins::finish(Checkins::load($gs['id']));

// Standort pro Tour: live / alle N Min. / aus
$lm = Checkins::start($mama, 'wandern', 60, ['lat' => 47.1, 'lng' => 15.1], ['loc_every' => -1]);
check('Standort aus: kein Standort beim Start', $lm['lat'] === null && (int) $lm['loc_every'] === -1);
$lm = Checkins::location($lm, ['lat' => 47.2, 'lng' => 15.2]);
check('Standort aus: Updates werden ignoriert', $lm['lat'] === null);
$lm = Checkins::setLocEvery($lm, 15);
$lm = Checkins::location($lm, ['lat' => 47.2, 'lng' => 15.2]);
check('Standort alle 15 Min.: Update gespeichert', (float) $lm['lat'] === 47.2 && (int) $lm['loc_every'] === 15);
$lm = Checkins::setLocEvery($lm, -1);
check('Standort ausschalten löscht den letzten Punkt', $lm['lat'] === null && $lm['loc_at'] === null);
check('…und die Route', Checkins::track($lm) === [] && !Db::value('SELECT 1 FROM {track} WHERE checkin_id = ?', [$lm['id']]));
check('Standort: ungültiger Modus = live', Checkins::locEvery(7) === 0);
Checkins::finish($lm);

// Gemeinsame Tour: Bruder ist mit dabei und darf beenden; Fremde (Anna nicht in Familie) werden ignoriert
$sent = [];
$gt = Checkins::start($chris, 'wandern', 120, null, ['networks' => [$fam['id']], 'with' => [$bro['id'], $friend['id'], $chris['id']]]);
check('Gemeinsam: nur Leute aus dem Netzwerk dabei', array_column($gt['companions'], 'id') === [$bro['id']]);
check('Gemeinsam: Mitreisender darf beenden', Checkins::canControl($gt, $bro) && !Checkins::canControl($gt, $mama));
check('Gemeinsam: Meldung nennt beide', (bool) array_filter($sent, static fn($x) => str_contains(json_encode($x, JSON_UNESCAPED_UNICODE), 'Christoph + Bruder')));
$gt = Checkins::finish($gt, 'Bruder');
check('Gemeinsam: vom Mitreisenden beendet', $gt['status'] === 'done' && $gt['closed_by'] === 'Bruder');

// Verlauf nach Woche/Monat/Jahr mit Seiten
$old = Checkins::start($chris, 'spazieren', 30, null, ['networks' => [$fam['id']]]);
Checkins::finish($old);
Db::update('checkins', ['started_at' => strtotime('-40 days')], 'id = ?', [$old['id']]);
$h0 = Checkins::history($bro, 'week', 0);
check('Verlauf Woche: 4 Wochen pro Seite, neueste zuerst', count($h0['periods']) === 4 && $h0['periods'][0]['from'] > $h0['periods'][1]['from']
    && $h0['periods'][0]['from'] <= time() && $h0['periods'][0]['to'] > time());
check('Verlauf Woche: diese Woche hat die neuen Touren', $h0['periods'][0]['count'] > 0 && $h0['more'] === true);
$ids = static fn($h) => array_merge(...array_map(static fn($p) => array_column($p['items'], 'id'), $h['periods']));
$h1 = Checkins::history($bro, 'week', 1);
check('Verlauf Woche Seite 2: ältere Tour gefunden', in_array($old['id'], $ids($h1), true) && !in_array($old['id'], $ids($h0), true));
$hm = Checkins::history($bro, 'month', 0);
check('Verlauf Monat: 3 Monate, ältere Tour drin', count($hm['periods']) === 3 && in_array($old['id'], $ids($hm), true));
$hy = Checkins::history($bro, 'year', 0);
check('Verlauf Jahr: 1 Jahr pro Seite', count($hy['periods']) === 1 && $hy['periods'][0]['count'] >= 1);
check('Verlauf: Fremde sehen nichts', Checkins::history($friend, 'year', 0)['periods'][0]['count'] === 0 || !in_array($old['id'], $ids(Checkins::history($friend, 'month', 0)), true));
check('Verlauf: unbekannte Gruppierung = Woche', Checkins::history($bro, 'xx', 0)['group'] === 'week');

echo "\nWeb-Push (Web-App / PWA)\n";
use MomWatch\WebPush;
// Empfänger-Seite nach RFC 8291 (wie der Browser): zum Prüfen der Verschlüsselung
$wpDecrypt = static function (string $body, \OpenSSLAsymmetricKey $ua, string $uaPub, string $auth): ?string {
    $salt = substr($body, 0, 16); $idlen = ord($body[20]); $as = substr($body, 21, $idlen); $ct = substr($body, 21 + $idlen);
    $pem = "-----BEGIN PUBLIC KEY-----\n" . chunk_split(base64_encode(hex2bin('3059301306072a8648ce3d020106082a8648ce3d030107034200') . $as), 64, "\n") . "-----END PUBLIC KEY-----\n";
    $shared = openssl_pkey_derive(openssl_pkey_get_public($pem), $ua, 32);
    $ikm = hash_hkdf('sha256', $shared, 32, "WebPush: info\0" . $uaPub . $as, $auth);
    $cek = hash_hkdf('sha256', $ikm, 16, "Content-Encoding: aes128gcm\0", $salt);
    $nonce = hash_hkdf('sha256', $ikm, 12, "Content-Encoding: nonce\0", $salt);
    $pt = openssl_decrypt(substr($ct, 0, -16), 'aes-128-gcm', $cek, OPENSSL_RAW_DATA, $nonce, substr($ct, -16));
    return $pt === false ? null : substr($pt, 0, (int) strrpos($pt, "\x02"));
};
$uaKey = openssl_pkey_new(['private_key_type' => OPENSSL_KEYTYPE_EC, 'curve_name' => 'prime256v1']);
$ec = openssl_pkey_get_details($uaKey)['ec'];
$uaPub = "\x04" . str_pad($ec['x'], 32, "\0", STR_PAD_LEFT) . str_pad($ec['y'], 32, "\0", STR_PAD_LEFT);
$uaAuth = random_bytes(16);
$vk = WebPush::publicKey();
check('VAPID-Schlüssel wird selbst erzeugt (65 Bytes, unkomprimiert)', strlen((string) WebPush::unb64u($vk)) === 65 && WebPush::unb64u($vk)[0] === "\x04");
check('VAPID-Schlüssel bleibt gleich', WebPush::publicKey() === $vk && str_starts_with((string) Db::value("SELECT v FROM {kv} WHERE k = 'webpush_vapid'"), 'v1:'));
$enc = WebPush::encrypt('{"title":"Hallo ü"}', $uaPub, $uaAuth);
check('Verschlüsselung aes128gcm: Browser kann entschlüsseln', $wpDecrypt($enc, $uaKey, $uaPub, $uaAuth) === '{"title":"Hallo ü"}');
check('Verschlüsselung: Kopf mit Datensatzgröße 4096 und Absenderschlüssel', unpack('N', substr($enc, 16, 4))[1] === 4096 && ord($enc[20]) === 65);
$jwt = WebPush::jwt('https://web.push.apple.com/QAbc', 1000);
[$jh, $jc, $js] = explode('.', $jwt);
$claims = json_decode((string) WebPush::unb64u($jc), true);
$raw = (string) WebPush::unb64u($js);
$derInt = static function (string $i): string { $i = ltrim($i, "\0"); if ($i === '' || ord($i[0]) & 0x80) $i = "\0" . $i; return "\x02" . chr(strlen($i)) . $i; };
$der = $derInt(substr($raw, 0, 32)) . $derInt(substr($raw, 32)); $der = "\x30" . chr(strlen($der)) . $der;
$vpem = "-----BEGIN PUBLIC KEY-----\n" . chunk_split(base64_encode(hex2bin('3059301306072a8648ce3d020106082a8648ce3d030107034200') . WebPush::unb64u($vk)), 64, "\n") . "-----END PUBLIC KEY-----\n";
check('VAPID-JWT: Ursprung des Push-Dienstes, 12 h, Kontakt-Adresse', $claims['aud'] === 'https://web.push.apple.com' && $claims['exp'] === 1000 + 43200 && $claims['sub'] === 'https://mom.example.at');
check('VAPID-JWT: ES256-Signatur passt zum öffentlichen Schlüssel', strlen($raw) === 64 && openssl_verify("$jh.$jc", $der, $vpem, OPENSSL_ALGO_SHA256) === 1);
check('Nur echte Push-Dienste', WebPush::allowedEndpoint('https://web.push.apple.com/QX') && WebPush::allowedEndpoint('https://fcm.googleapis.com/fcm/send/x')
    && WebPush::allowedEndpoint('https://wns2-par02p.notify.windows.com/w/?token=x') && !WebPush::allowedEndpoint('https://evil.example/web.push.apple.com')
    && !WebPush::allowedEndpoint('http://web.push.apple.com/x') && !WebPush::allowedEndpoint('https://notify.windows.com.evil.at/x'));
$wpBro = Members::create(['sub' => 's-wp', 'name' => 'iPhone-Bruder', 'role' => 'kind']);
check('Abo mit kaputtem Schlüssel abgelehnt', WebPush::subscribe($wpBro, 'https://web.push.apple.com/abc', 'xyz', WebPush::b64u($uaAuth), 'x') !== null);
check('Abo gespeichert', WebPush::subscribe($wpBro, 'https://web.push.apple.com/abc', WebPush::b64u($uaPub), WebPush::b64u($uaAuth), 'iPhone (Web-App)') === null && WebPush::has($wpBro['id']));
WebPush::subscribe($wpBro, 'https://web.push.apple.com/abc', WebPush::b64u($uaPub), WebPush::b64u($uaAuth), 'iPhone (Web-App)');
check('Erneutes Abonnieren: kein Doppel', count(WebPush::of($wpBro['id'])) === 1);
$wpSent = [];
$wpCode = 201;
WebPush::$transport = static function (string $url, array $h, string $body) use (&$wpSent, &$wpCode, $wpDecrypt, $uaKey, $uaPub, $uaAuth) {
    $wpSent[] = ['url' => $url, 'h' => $h, 'p' => json_decode((string) $wpDecrypt($body, $uaKey, $uaPub, $uaAuth), true)];
    return ['code' => $wpCode, 'detail' => "HTTP $wpCode"];
};
$sent = [];
Notify::send($wpBro, ['type' => 'chat', 'title' => 'Christoph', 'body' => 'Neue Nachricht', 'priority' => 3, 'chat' => 'abc123']);
$w = $wpSent[0] ?? null;
check('Normale Meldung: nur Web-Push, kein ntfy', count($wpSent) === 1 && $sent === []);
check('Web-Push: entschlüsselbar, Ziel in der Web-App', ($w['p']['title'] ?? '') === 'Christoph' && ($w['p']['url'] ?? '') === 'nachrichten/abc123' && ($w['p']['alarm'] ?? true) === false);
check('Web-Push: Kopfzeilen', str_starts_with($w['h']['Authorization'] ?? '', 'vapid t=') && str_contains($w['h']['Authorization'], 'k=' . $vk)
    && ($w['h']['Content-Encoding'] ?? '') === 'aes128gcm' && ($w['h']['Urgency'] ?? '') === 'normal');
$wpSent = []; $sent = [];
$wpTrip = ['id' => 'aaaabbbbccccdddd', 'activity' => 'wandern', 'deadline' => time(), 'link' => ''];
Notify::send($wpBro, ['type' => 'escalated', 'title' => '🚨 Alarm', 'body' => 'Mama ist überfällig', 'priority' => 5, 'alarm' => true], $wpTrip);
check('Alarm: Web-Push UND ntfy', count($wpSent) === 1 && count($sent) === 1);
check('Alarm: dringend, bleibt stehen, öffnet die Meldung', ($wpSent[0]['h']['Urgency'] ?? '') === 'high' && ($wpSent[0]['p']['alarm'] ?? false) === true
    && ($wpSent[0]['p']['url'] ?? '') === 'm/aaaabbbbccccdddd');
$wpSent = []; $sent = []; $wpCode = 500;
Notify::send($wpBro, ['type' => 'remind', 'title' => 'x', 'body' => 'y', 'priority' => 3], $wpTrip);
check('Push-Dienst gestört: Rückfall auf ntfy', count($wpSent) === 1 && count($sent) === 1 && (int) Db::value('SELECT fails FROM {webpush} WHERE member_id = ?', [$wpBro['id']]) === 1);
$wpSent = []; $sent = []; $wpCode = 410;
Notify::send($wpBro, ['type' => 'remind', 'title' => 'x', 'body' => 'y', 'priority' => 3], $wpTrip);
check('Abo abgelaufen (410): Gerät entfernt, ntfy übernimmt', !WebPush::has($wpBro['id']) && count($sent) === 1);
$wpSent = [];
Notify::send($mama, ['type' => 'remind', 'title' => 'x', 'body' => 'y']);
check('Mama bekommt keinen Web-Push', $wpSent === []);
check('Gerätename', \MomWatch\Web::deviceLabel('Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 Version/17.2 Mobile/15E148 Safari/604.1', true) === 'iPhone (Web-App)'
    && \MomWatch\Web::deviceLabel('Mozilla/5.0 (Windows NT 10.0) AppleWebKit/537.36 Chrome/120 Safari/537.36', false) === 'Chrome auf Windows');
WebPush::$transport = null;

// Verwalter: nur sie sehen „System“; Mama nie; der letzte Verwalter bleibt
check('Verwalter: Christoph ja, Bruder nein, Mama nie', Members::isAdmin(Members::get($chris['id'])) && !Members::isAdmin(Members::get($bro['id']))
    && !Members::isAdmin(['role' => 'mama', 'is_admin' => 1]));
check('Verwalter: Nicht-Verwalter darf niemanden ernennen', Members::setAdmin(Members::get($bro['id']), $bro['id'], true) !== null && !Members::isAdmin(Members::get($bro['id'])));
check('Verwalter: Mama kann nicht Verwalter werden', Members::setAdmin(Members::get($chris['id']), $mama['id'], true) !== null);
check('Verwalter: letzter kann nicht entfernt werden', Members::setAdmin(Members::get($chris['id']), $chris['id'], false) !== null && Members::isAdmin(Members::get($chris['id'])));
check('Verwalter: Bruder ernennen und wieder entziehen', Members::setAdmin(Members::get($chris['id']), $bro['id'], true) === null && Members::isAdmin(Members::get($bro['id']))
    && Members::setAdmin(Members::get($chris['id']), $bro['id'], false) === null && !Members::isAdmin(Members::get($bro['id'])));
$al = Members::adminList();
check('Verwalter: Liste nur mit Konten, Verwalter zuerst', $al[0]['id'] === $chris['id'] && !in_array($mama['id'], array_column($al, 'id'), true));
// SSO-Rolle „admin“: gilt nur, solange sie besteht
$b = Members::syncSsoAdmin(Members::get($bro['id']), true);
check('SSO-Rolle admin macht zum Verwalter', Members::isAdmin($b) && Members::adminViaSso($bro['id']));
check('Über SSO-Rolle: nur im SSO zu entziehen', str_contains((string) Members::setAdmin(Members::get($chris['id']), $bro['id'], false), 'SSO') && Members::isAdmin(Members::get($bro['id'])));
$b = Members::syncSsoAdmin(Members::get($bro['id']), false);
check('SSO-Rolle weg: keine Verwaltung mehr', !Members::isAdmin($b) && !Members::isAdmin(Members::get($bro['id'])));
check('Ernannter Verwalter bleibt ohne SSO-Rolle', Members::setAdmin(Members::get($chris['id']), $bro['id'], true) === null
    && Members::isAdmin(Members::syncSsoAdmin(Members::get($bro['id']), false)));
Members::setAdmin(Members::get($chris['id']), $bro['id'], false);
Db::update('members', ['is_admin' => 1, 'admin_by' => ''], 'id = ?', [$bro['id']]);   // Altlast aus der Zeit vor 0.35.1
check('Alte Verwaltungsrechte ohne SSO-Rolle fallen weg', !Members::isAdmin(Members::syncSsoAdmin(Members::get($bro['id']), false)));
check('Der letzte Verwalter bleibt auch ohne SSO-Rolle', Db::update('members', ['admin_by' => 'sso'], 'id = ?', [$chris['id']]) >= 0
    && Members::isAdmin(Members::syncSsoAdmin(Members::get($chris['id']), false)));
Db::update('members', ['admin_by' => 'setup'], 'id = ?', [$chris['id']]);

echo "\n$count Tests, $failures fehlgeschlagen\n";
exec('rm -rf ' . escapeshellarg($tmp));
exit($failures ? 1 : 0);
