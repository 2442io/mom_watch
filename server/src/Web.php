<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Web-App. Alle Formulare sind POST mit CSRF-Token (geprüft in App::run).
 *
 * Reiter: /  Übersicht  ·  /netzwerke  Netzwerke  ·  /handy  Mein Handy  ·  /admin  Admin (früher /system)
 * Dazu: /unterwegs (Meldung anlegen), /m/{id} (Meldung ansehen/verwalten), /netzwerke/{id}, /einladung/{token},
 * /einrichtung (geführter Weg).
 */
final class Web
{
    public static function handle(string $method, string $path, array $me): void
    {
        $me = Members::get($me['id']) ?? $me;
        $ok = isset($_GET['ok']) ? (string) $_GET['ok'] : null;

        // Einladung: auch für Neue ohne Netzwerk
        if (preg_match('#^/einladung/([A-Za-z0-9_-]{20,40})$#', $path, $m)) {
            self::invitation($method, $m[1], $me);
            return;
        }
        // Persönliche Einladung annehmen oder ablehnen
        if ($method === 'POST' && preg_match('#^/einladungen/([a-f0-9]{16})/(annehmen|ablehnen)$#', $path, $m)) {
            $n = Networks::answer($m[1], $me, $m[2] === 'annehmen');
            if ($n) self::back('/einrichtung?ok=' . rawurlencode('Willkommen in „' . $n['name'] . '“!'));
            self::back('/?ok=' . rawurlencode($n === null ? 'Diese Einladung gibt es nicht mehr.' : 'Einladung abgelehnt.'));
        }
        // Ende-zu-Ende im Browser: Schlüssel melden und Schlüssel der Empfänger holen
        if ($method === 'POST' && $path === '/e2e/key') {
            $err = E2e::saveKey($me, (string) ($_POST['pub'] ?? ''), 'web', mb_substr((string) ($_SERVER['HTTP_USER_AGENT'] ?? 'Browser'), 0, 80));
            View::json($err === null ? ['ok' => true] : ['error' => $err], $err === null ? 200 : 400);
            return;
        }
        if ($method === 'GET' && $path === '/e2e/keys') {
            if (isset($_GET['chat'])) {
                $chat = Chat::resolve((string) $_GET['chat'], $me);
                if (!$chat) { View::json(['error' => 'Nicht gefunden'], 404); return; }
                View::json(E2e::keysFor(E2e::chatMembers($chat, $me)));
                return;
            }
            $ids = isset($_GET['networks']) && $_GET['networks'] !== '' ? explode(',', (string) $_GET['networks']) : Networks::ids($me['id']);
            View::json(E2e::keysFor(E2e::networkMembers($me, $ids)));
            return;
        }
        // Web-App (PWA): Push für diesen Browser ein- und ausschalten, Test schicken (assets/pwa.js)
        if ($method === 'POST' && preg_match('#^/push/(abo|aus|test)$#', $path, $m)) {
            self::push($m[1], $me);
            return;
        }
        // Neu über das SSO, aber noch in keinem Netzwerk: offene Einladungen oder Hinweis (und das eigene Handy)
        $nets = Networks::of($me['id']);
        $pending = Networks::pendingFor($me);
        $admin = Members::isAdmin($me);
        // Admin-Bereich (früher „System“) gibt es nur für Admins. Für alle anderen existiert er nicht (auch nicht per POST).
        $adminArea = $path === '/admin' || $path === '/system' || str_starts_with($path, '/admin/') || str_starts_with($path, '/system/');
        if ($adminArea && !$admin) {
            self::notFound($me);
            return;
        }
        if ($path === '/system' && $method === 'GET') self::back('/admin' . (isset($_GET['probe']) ? '?probe=1' : ''));
        if (!$nets && !$admin && $pending && $method === 'GET' && $path === '/') {
            View::page('pending', ['me' => $me, 'ok' => $ok, 'title' => 'Einladung', 'pending' => $pending]);
            return;
        }
        if (!$nets && !$admin && !in_array($path, ['/handy'], true)) {
            View::page('message', ['title' => 'Du brauchst eine Einladung', 'me' => $me,
                'text' => 'Mom Watch funktioniert in Netzwerken – Familie, Freunde, Wandergruppe. Bitte jemanden aus einem Netzwerk um den Einladungs-Link.'], 403);
            return;
        }

        if ($method === 'GET' && $path === '/') {
            $open = Checkins::open($me);
            View::page('home', ['me' => $me, 'ok' => $ok, 'tab' => 'home', 'title' => 'Übersicht', 'refresh' => 30,
                'mine' => array_values(array_filter($open, static fn($c) => $c['member_id'] === $me['id'])),
                'others' => array_values(array_filter($open, static fn($c) => $c['member_id'] !== $me['id'])),
                'recent' => Checkins::recent(10, $me), 'journey' => self::journey($me), 'networks' => $nets, 'pending' => $pending,
                'daily' => Daily::board($me), 'dailyMine' => Daily::mine($me)]);
            return;
        }
        if ($path === '/unterwegs') {
            if ($method === 'POST') self::startTrip($me, $nets);
            View::page('trip_new', ['me' => $me, 'tab' => 'home', 'title' => 'Unterwegs melden', 'networks' => $nets,
                'error' => isset($_GET['fehler']), 'mine' => Activities::mine($me['id'])]);
            return;
        }
        // Route für die Karte auf der Detailseite (JSON, lädt assets/track.js)
        if ($method === 'GET' && preg_match('#^/m/([a-f0-9]{16})/route$#', $path, $m)) {
            $c = Checkins::load($m[1]);
            if (!$c || !Checkins::visibleTo($c, $me)) { View::json(['error' => 'Nicht gefunden'], 404); return; }
            View::json(['points' => Checkins::track($c, (int) ($_GET['since'] ?? 0), (int) ($_GET['max'] ?? 400)),
                'open' => in_array($c['status'], Logic::OPEN, true)]);
            return;
        }
        if (preg_match('#^/m/([a-f0-9]{16})$#', $path, $m)) {
            $c = Checkins::load($m[1]);
            if (!$c || !Checkins::visibleTo($c, $me)) { self::notFound($me); return; }
            if ($method === 'POST') self::tripAction($c, $me);
            View::page('trip', ['me' => $me, 'ok' => $ok, 'tab' => 'home', 'title' => Logic::label($c), 'c' => $c,
                // mit Karte lädt track.js die Seite selbst neu (außer beim Folgen oder mit eigenem Standort)
                'refresh' => in_array($c['status'], Logic::OPEN, true) && (int) ($c['loc_every'] ?? 0) < 0 && !Checkins::hasTrack($c) ? 30 : 0]);
            return;
        }
        if ($method === 'POST' && preg_match('#^/c/([a-f0-9]{16})/(ack|care|close)$#', $path, $m)) {
            $c = Checkins::load($m[1]);
            if ($c && Checkins::visibleTo($c, $me) && $c['member_id'] !== $me['id']) {
                match ($m[2]) {
                    'ack' => Checkins::ack($c, $me),
                    'care' => Checkins::takeCare($c, $me),
                    'close' => in_array($c['status'], Logic::OPEN, true) ? Checkins::finish($c, $me['name']) : null,
                };
            }
            self::back((string) ($_POST['back'] ?? '') === 'm' ? '/m/' . $m[1] : '/');
        }
        // Chat (vor allem für iPhones ohne App; die Android-App hat ihn eingebaut)
        // Täglicher Check-in: selbst melden (für iPhones ohne App) und sehen, wie es den anderen geht
        if ($path === '/taeglich') {
            if ($method === 'POST') {
                $do = (string) ($_POST['do'] ?? '');
                $flash = null;
                if ($do === 'answer') {
                    $code = (string) ($_POST['code'] ?? '');
                    $note = trim((string) ($_POST['note'] ?? '') . ' ' . implode(', ', array_map('strval', (array) ($_POST['chips'] ?? []))));
                    $r = Daily::answer($me, $code, $note);
                    $flash = $r['error'] ?? ['ok' => 'Danke! Grün ist gemeldet.', 'problem' => 'Gelb ist gemeldet, dein Netzwerk weiß Bescheid.', 'alarm' => 'Alarm ist ausgelöst.'][$code];
                } elseif ($do === 'care') {
                    $flash = Daily::care($me, (string) ($_POST['slot'] ?? '')) ?? 'Danke, die anderen wissen, dass du dich kümmerst.';
                }
                self::back('/taeglich' . ($flash ? '?ok=' . rawurlencode($flash) : ''));
            }
            View::page('daily', ['me' => $me, 'ok' => $ok, 'tab' => 'daily', 'title' => 'Täglicher Check-in', 'refresh' => 60,
                'mine' => Daily::mine($me), 'board' => Daily::board($me)]);
            return;
        }
        // Hilfe: häufige Fragen und eigene Frage an die Verwalter
        if ($path === '/hilfe') {
            if ($method === 'POST') {
                $err = Help::ask($me, (string) ($_POST['question'] ?? ''));
                self::back('/hilfe?ok=' . rawurlencode($err ?? 'Danke! Die Antwort kommt als Meldung.'));
            }
            View::page('help', ['me' => $me, 'ok' => $ok, 'tab' => '', 'title' => 'Hilfe', 'mine' => Help::mine($me)]);
            return;
        }
        if ($path === '/nachrichten') {
            View::page('chats', ['me' => $me, 'tab' => 'chat', 'title' => 'Chat', 'chats' => Chat::overview($me), 'refresh' => 30]);
            return;
        }
        if (preg_match('#^/nachrichten/([np]-[a-z0-9]{16})/datei/([a-z0-9]{16})$#', $path, $m)) {
            $chat = Chat::resolve($m[1], $me);
            $f = $chat ? Chat::file($chat, $me, $m[2]) : null;
            if (!$f) { self::notFound($me); return; }
            Chat::serveFile($f);
            return;
        }
        if (preg_match('#^/nachrichten/([np]-[a-z0-9]{16})$#', $path, $m)) {
            $chat = Chat::resolve($m[1], $me);
            if (!$chat) { self::notFound($me); return; }
            if ($method === 'POST' && isset($_POST['react'])) {
                $err = Chat::react($chat, $me, (string) $_POST['react'], (string) ($_POST['emoji'] ?? ''));
                self::back('/nachrichten/' . $chat['key'] . ($err ? '?ok=' . rawurlencode($err) : '') . '#m-' . rawurlencode((string) $_POST['react']));
            }
            if ($method === 'POST') {
                $up = $_FILES['file'] ?? null;
                $file = null; $err = null;
                if (isset($_POST['e2e_env'])) {
                    // Ende-zu-Ende aus dem Browser: Umschlag und (optional) verschlüsselte Datei
                    $b = $_FILES['blob'] ?? null;
                    $blob = is_array($b) && ($b['error'] ?? 1) === UPLOAD_ERR_OK && is_uploaded_file($b['tmp_name']) ? (string) file_get_contents($b['tmp_name']) : null;
                    $err = Chat::send($chat, $me, '', null, ['env' => (string) $_POST['e2e_env'], 'kind' => (string) ($_POST['e2e_kind'] ?? 'text'), 'blob' => $blob]);
                    self::back('/nachrichten/' . $chat['key'] . ($err ? '?ok=' . rawurlencode($err) : '') . '#ende');
                }
                if (is_array($up) && ($up['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_NO_FILE) {
                    if ($up['error'] === UPLOAD_ERR_OK && is_uploaded_file($up['tmp_name'])) $file = ['name' => (string) $up['name'], 'data' => (string) file_get_contents($up['tmp_name'])];
                    else $err = 'Die Datei ist zu groß oder kam nicht vollständig an (höchstens 10 MB).';
                }
                $err ??= Chat::send($chat, $me, (string) ($_POST['text'] ?? ''), $file);
                self::back('/nachrichten/' . $chat['key'] . ($err ? '?ok=' . rawurlencode($err) : '') . '#ende');
            }
            View::page('chat', ['me' => $me, 'ok' => $ok, 'tab' => 'chat', 'title' => $chat['name'], 'chat' => $chat,
                'messages' => Chat::messages($chat, $me)]);
            return;
        }
        if ($path === '/schritte') {
            $net = isset($_GET['netz']) && $_GET['netz'] !== '' ? (string) $_GET['netz'] : null;
            View::page('steps', ['me' => $me, 'tab' => 'stats', 'title' => 'Schritte',
                's' => Steps::stats($me, (string) ($_GET['zeit'] ?? 'week'), (int) ($_GET['zurueck'] ?? 0), $net)]);
            return;
        }
        if ($path === '/statistik') {
            $days = (int) ($_GET['tage'] ?? 30);
            $net = isset($_GET['netz']) && $_GET['netz'] !== '' ? (string) $_GET['netz'] : null;
            View::page('stats', ['me' => $me, 'tab' => 'stats', 'title' => 'Statistik', 's' => Stats::compute($me, $days, $net)]);
            return;
        }
        if ($path === '/netzwerke') {
            if ($method === 'POST' && ($_POST['do'] ?? '') === 'create') {
                $n = Networks::create((string) ($_POST['name'] ?? ''), $me);
                self::back('/netzwerke/' . $n['id'] . '?ok=' . rawurlencode('Netzwerk angelegt. Lade jetzt die anderen ein.'));
            }
            View::page('networks', ['me' => $me, 'ok' => $ok, 'tab' => 'nets', 'title' => 'Netzwerke', 'networks' => $nets]);
            return;
        }
        if (preg_match('#^/netzwerke/([a-z0-9]{16})$#', $path, $m)) {
            $n = Networks::get($m[1]);
            if (!$n || Networks::role($n['id'], $me['id']) === null) { self::notFound($me); return; }
            if ($method === 'POST') self::networkAction($n, $me);
            View::page('network', ['me' => $me, 'ok' => $ok, 'tab' => 'nets', 'title' => $n['name'], 'n' => $n,
                'myRole' => Networks::role($n['id'], $me['id']), 'canManage' => Networks::canManage($n['id'], $me),
                'members' => self::withDevices(Networks::members($n['id'])), 'invites' => Networks::openInvites($n['id']),
                'inviteLink' => isset($_GET['link']) ? Config::appUrl() . '/einladung/' . preg_replace('/[^A-Za-z0-9_-]/', '', (string) $_GET['link']) : null,
                'pairCode' => isset($_GET['pair']) ? (string) $_GET['pair'] : null,
                'pairFor' => isset($_GET['for']) ? Members::get((string) $_GET['for']) : null]);
            return;
        }
        if (in_array($path, ['/handy', '/admin', '/system', '/einrichtung', '/settings', '/familie'], true)) {
            if ($path === '/familie') self::back('/netzwerke');
            if ($method === 'POST') {
                $page = match ($path) { '/settings' => '/handy', '/system' => '/admin', default => $path };
                $flash = self::action((string) ($_POST['do'] ?? ''), $me, $page);
                self::back($page . ($flash ? '?ok=' . rawurlencode($flash) : ''));
            }
            if ($path === '/settings') self::back('/handy');
            self::render($path, $me, $ok);
            return;
        }
        self::notFound($me);
    }

    private static function push(string $what, array $me): void
    {
        if ($what === 'abo') {
            $err = WebPush::subscribe($me, (string) ($_POST['endpoint'] ?? ''), (string) ($_POST['p256dh'] ?? ''), (string) ($_POST['auth'] ?? ''),
                self::deviceLabel((string) ($_SERVER['HTTP_USER_AGENT'] ?? ''), !empty($_POST['standalone'])));
            View::json($err === null ? ['ok' => true] : ['error' => $err], $err === null ? 200 : 400);
            return;
        }
        if ($what === 'aus') {
            WebPush::unsubscribe($me, (string) ($_POST['endpoint'] ?? ''));
            View::json(['ok' => true]);
            return;
        }
        $ok = WebPush::sendTo($me, ['type' => 'test', 'title' => '🔔 Test von Mom Watch', 'body' => 'Wenn du das liest, kommen die Meldungen auf diesem Gerät an.', 'url' => 'handy', 'tag' => 'test']);
        if ($ok) Kv::set('notify_ok_' . $me['id'], (string) time());
        View::json($ok ? ['ok' => true] : ['error' => 'Der Push-Dienst hat die Meldung nicht angenommen.'], $ok ? 200 : 502);
    }

    /** „iPhone (Web-App)“, „Chrome auf Android“ … – damit man die Geräte in der Liste auseinanderhält. */
    public static function deviceLabel(string $ua, bool $standalone): string
    {
        $dev = match (true) {
            str_contains($ua, 'iPhone') => 'iPhone', str_contains($ua, 'iPad') => 'iPad', str_contains($ua, 'Android') => 'Android',
            str_contains($ua, 'Macintosh') => 'Mac', str_contains($ua, 'Windows') => 'Windows', default => 'Computer',
        };
        $br = match (true) {
            str_contains($ua, 'Edg/') => 'Edge', str_contains($ua, 'Firefox/') => 'Firefox', str_contains($ua, 'Chrome/') => 'Chrome',
            str_contains($ua, 'Safari/') || str_contains($ua, 'AppleWebKit') => 'Safari', default => 'Browser',
        };
        return $standalone ? "$dev (Web-App)" : "$br auf $dev";
    }

    private static function notFound(array $me): void
    {
        View::page('message', ['title' => 'Nicht gefunden', 'text' => 'Diese Seite gibt es nicht (mehr).', 'me' => $me, 'link' => Config::appUrl() . '/'], 404);
    }

    // ───────────── Unterwegs-Meldungen ─────────────

    private static function startTrip(array $me, array $nets): never
    {
        $tz = new \DateTimeZone('Europe/Vienna');
        $parse = static function (string $v) use ($tz): int {
            if ($v === '') return 0;
            $d = \DateTimeImmutable::createFromFormat('Y-m-d\TH:i', $v, $tz);
            return $d ? $d->getTimestamp() : 0;
        };
        $later = ($_POST['when'] ?? 'now') === 'later';
        $start = $later ? $parse((string) ($_POST['starts_at'] ?? '')) : 0;
        $until = $parse((string) ($_POST['until'] ?? ''));
        if ($until <= max(time(), $start)) self::back('/unterwegs?fehler=1');
        $chosen = array_values(array_filter((array) ($_POST['networks'] ?? []), 'is_string'));
        $act = (string) ($_POST['activity'] ?? 'sonstiges');
        $custom = null;
        if ($act === 'eigen') {
            $custom = ['label' => $_POST['activity_label'] ?? '', 'emoji' => $_POST['activity_emoji'] ?? ''];
        } elseif (str_starts_with($act, 'eigen:')) {
            foreach (Activities::mine($me['id']) as $a) if ($a['label'] === substr($act, 6)) $custom = $a;
        }
        $c = Checkins::start($me, (string) ($_POST['activity'] ?? 'sonstiges'), 0, null, [
            'title' => $_POST['title'] ?? null, 'link' => $_POST['link'] ?? null, 'note' => $_POST['note'] ?? null,
            'starts_at' => $start, 'until' => $until, 'networks' => $chosen ?: array_column($nets, 'id'),
            'secret' => ($_POST['secret'] ?? '') !== '' ? (string) $_POST['secret'] : null,
            // eigene Aktivität: gemerkte („eigen:Name“) oder neu („eigen“ mit Name + Symbol)
            'activity_label' => $custom['label'] ?? null, 'emoji' => $custom['emoji'] ?? null,
        ]);
        self::back('/m/' . $c['id'] . '?ok=' . rawurlencode('Gemeldet. Dein Netzwerk ist informiert.'));
    }

    private static function tripAction(array $c, array $me): never
    {
        $do = (string) ($_POST['do'] ?? '');
        $open = in_array($c['status'], Logic::OPEN, true);
        if (Checkins::canControl($c, $me) && $open) {
            if ($do === 'extend') {
                $min = (int) ($_POST['minutes'] ?? 30);
                // eigene Zeit: „bis 18:30“ (ab dem späteren von jetzt und bisherigem Ende; vorbei = morgen)
                if (($_POST['minutes'] ?? '') === 'until' && preg_match('/^(\d{1,2}):(\d{2})$/', (string) ($_POST['until'] ?? ''), $tm)) {
                    $base = max((int) $c['deadline'], time());
                    $end = (new \DateTimeImmutable('@' . $base))->setTimezone(new \DateTimeZone(date_default_timezone_get()))->setTime((int) $tm[1], (int) $tm[2]);
                    if ($end->getTimestamp() <= $base) $end = $end->modify('+1 day');
                    $min = intdiv($end->getTimestamp() - $base, 60);
                }
                Checkins::extend($c, $min, (string) ($_POST['reason'] ?? ''), $me);
                self::back('/m/' . $c['id'] . '?ok=' . rawurlencode('Verlängert. Dein Netzwerk weiß Bescheid.'));
            }
            if ($do === 'nudge') {
                $err = Checkins::nudge($c);
                self::back('/m/' . $c['id'] . '?ok=' . rawurlencode($err ?? 'Erinnerung mit Ton an dein Netzwerk geschickt.'));
            }
            if ($do === 'finish') { Checkins::finish($c, $c['member_id'] === $me['id'] ? null : $me['name']); self::back('/?ok=' . rawurlencode(Logic::roundTrip($c) ? 'Schön, dass du zurück bist.' : 'Schön, dass du gut angekommen bist.')); }
            if ($do === 'cancel') { Checkins::cancel($c, (string) ($_POST['reason'] ?? ''), $me); self::back('/?ok=' . rawurlencode('Abgebrochen. Dein Netzwerk weiß Bescheid.')); }
        }
        self::back('/m/' . $c['id']);
    }

    // ───────────── Netzwerke ─────────────

    private static function networkAction(array $n, array $me): never
    {
        $to = '/netzwerke/' . $n['id'];
        $r = Networks::act($n, $me, (string) ($_POST['do'] ?? ''), $_POST);
        if (isset($r['token'])) self::back($to . '?link=' . $r['token'] . (isset($r['msg']) && isset($r['known']) ? '&ok=' . rawurlencode($r['msg']) : '') . '#einladen');
        if (isset($r['code'])) self::back($to . '?pair=' . $r['code'] . '&for=' . $r['for'] . '#code');
        $msg = $r['msg'] ?? $r['error'] ?? '';
        self::back((!empty($r['gone']) ? '/netzwerke' : $to) . ($msg !== '' ? '?ok=' . rawurlencode($msg) : ''));
    }

    private static function invitation(string $method, string $token, array $me): void
    {
        $i = Networks::inviteInfo($token);
        if (!$i) {
            View::page('message', ['title' => 'Einladung abgelaufen', 'me' => $me,
                'text' => 'Dieser Link gilt nicht mehr. Bitte um einen neuen – Einladungen gelten 7 Tage.'], 410);
            return;
        }
        if (Networks::role($i['network_id'], $me['id']) !== null) self::back('/netzwerke/' . $i['network_id']);
        Networks::remember($i, $me);   // erscheint damit auch in der App
        if ($method === 'POST') {
            Networks::accept($token, $me);
            self::back('/einrichtung?ok=' . rawurlencode('Willkommen in „' . $i['network_name'] . '“!'));
        }
        View::page('invite', ['me' => $me, 'title' => 'Einladung', 'i' => $i, 'token' => $token]);
    }

    private static function withDevices(array $members): array
    {
        foreach ($members as &$m) { $m['devices'] = Db::all('SELECT * FROM {devices} WHERE member_id = ? ORDER BY created_at', [$m['id']]); $m['webpush'] = WebPush::has($m['id']); }
        return $members;
    }

    // ───────────── Mein Handy, System, Einrichtung ─────────────

    private static function render(string $path, array $me, ?string $ok): void
    {
        $common = ['me' => $me, 'ok' => $ok];
        switch ($path) {
            case '/einrichtung':
                View::page('journey', $common + ['tab' => 'home', 'title' => 'Einrichtung', 'journey' => self::journey($me)]);
                return;
            case '/handy':
                View::page('phone', $common + ['tab' => 'phone', 'title' => 'Mein Handy',
                    'devices' => Db::all('SELECT * FROM {devices} WHERE member_id = ? ORDER BY created_at', [$me['id']]),
                    'webpush' => WebPush::of($me['id']),
                    'notifyOk' => Kv::get('notify_ok_' . $me['id']) !== null,
                    'testSent' => isset($_GET['test']),
                    'pairCode' => isset($_GET['pair'], $_GET['self']) ? (string) $_GET['pair'] : null]);
                return;
            case '/admin':
                View::page('admin', $common + ['tab' => 'admin', 'title' => 'Admin', 'status' => self::status(),
                    'ops' => Stats::ops(30),
                    'questions' => Help::inbox(),
                    'fcm' => Fcm::account()['project_id'] ?? null,
                    'outbound' => isset($_GET['probe']) ? Notify::probe() : null,
                    'site' => Site::settings(),
                    'admins' => Members::adminList(),
                    'log' => Db::all('SELECT l.*, m.name FROM {notify_log} l LEFT JOIN {members} m ON m.id = l.member_id ORDER BY l.at DESC LIMIT 20')]);
                return;
        }
    }

    /**
     * Der geführte Weg: eigenes Handy → Nummer → (wer verwaltet) Mama/Angehörige mit Code → andere einladen → erste Meldung.
     * @return array{steps: list<array>, done: int, total: int, next: ?array}
     */
    public static function journey(array $me): array
    {
        $myPush = (int) Db::value('SELECT COUNT(*) FROM {devices} WHERE member_id = ? AND fcm_token IS NOT NULL', [$me['id']]) > 0 || WebPush::has($me['id']);
        $notifyOk = $myPush || Kv::get('notify_ok_' . $me['id']) !== null;
        $managed = array_values(array_filter(Networks::of($me['id']), static fn($n) => in_array($n['role'], ['founder', 'moderator'], true)));
        $first = $managed[0]['id'] ?? null;
        $steps = [];
        $steps[] = ['key' => 'me', 'title' => 'Dein Handy einrichten', 'done' => $notifyOk,
            'text' => 'Damit dich ein Alarm sicher erreicht, auch nachts und bei „Nicht stören“.', 'href' => '/handy', 'cta' => 'Benachrichtigungen einrichten'];
        $steps[] = ['key' => 'phone', 'title' => 'Deine Telefonnummer', 'done' => $me['phone'] !== '',
            'text' => 'Damit dich andere im Notfall mit einem Tipp anrufen können.', 'href' => '/handy#nummer', 'cta' => 'Nummer eintragen'];
        if ($first) {
            $mama = Db::one("SELECT m.id FROM {members} m JOIN {network_members} nm ON nm.member_id = m.id
                WHERE m.role = 'mama' AND nm.network_id IN (SELECT network_id FROM {network_members} WHERE member_id = ?) LIMIT 1", [$me['id']]);
            $mamaPaired = $mama && (int) Db::value('SELECT COUNT(*) FROM {devices} WHERE member_id = ?', [$mama['id']]) > 0;
            $steps[] = ['key' => 'mama', 'title' => 'Mama (oder Oma, Opa …) dazunehmen', 'done' => $mamaPaired,
                'text' => 'Für alle ohne eigenes Konto: Sie bekommen die einfache App mit großen Knöpfen und koppeln sich mit einem Code.',
                'href' => '/netzwerke/' . $first . '#mama-neu', 'cta' => $mama ? 'Code fürs Handy' : 'Mama anlegen'];
            $others = (int) Db::value('SELECT COUNT(*) FROM {network_members} WHERE network_id = ?', [$first]);
            $steps[] = ['key' => 'invite', 'title' => 'Andere einladen', 'done' => $others > 2,
                'text' => 'Einladungs-Link schicken. Wer ihn öffnet, meldet sich an und ist dabei.', 'href' => '/netzwerke/' . $first . '#einladen', 'cta' => 'Einladen'];
        }
        $everTrip = (bool) Db::value('SELECT 1 FROM {checkins} WHERE member_id = ? LIMIT 1', [$me['id']]);
        $steps[] = ['key' => 'trip', 'title' => 'Erste Unterwegs-Meldung', 'done' => $everTrip,
            'text' => 'Zum Ausprobieren: kurz „unterwegs“ melden und gleich wieder beenden.', 'href' => '/unterwegs', 'cta' => 'Unterwegs melden'];
        $done = count(array_filter($steps, static fn($s) => $s['done']));
        $next = null;
        foreach ($steps as $s) if (!$s['done']) { $next = $s; break; }
        return ['steps' => $steps, 'done' => $done, 'total' => count($steps), 'next' => $next];
    }

    /** Technischer Zustand für die Verwaltung. */
    public static function status(): array
    {
        $cli = (int) (Kv::get('cron_cli') ?? 0);
        $web = (int) (Kv::get('cron_web') ?? 0);
        $cmd = defined('MW_CRON_CLI') ? (string) MW_CRON_CLI : 'php ' . MW_ROOT . '/cron.php';
        return [
            ['Server und Datenbank', true, 'läuft'],
            ['Anmeldung über das SSO', true, 'Zugang für die App im SSO auf „offen“ stellen – Mom Watch lässt nur Eingeladene hinein'],
            ['Cron alle 5 Minuten', $cli > time() - 900, $cli ? 'zuletzt ' . View::ago($cli) : 'Noch nie gelaufen. Beim Hoster als Cronjob eintragen: ' . $cmd],
            ['Minuten-Timer (optional)', $web > time() - 300, $web ? 'zuletzt ' . View::ago($web) : 'Für genauere Zeiten: cron-job.org jede Minute auf die Adresse unten'],
            ['Push an die Android-App', Fcm::enabled(), Fcm::enabled() ? 'Firebase aktiv' : 'Firebase-Schlüssel unten hochladen – bis dahin kommt alles über ntfy'],
            ['Firebase-Werte für die App', Fcm::clientConfig() !== null, Fcm::clientConfig() !== null ? 'Die App meldet sich damit selbst bei Firebase an'
                : (Kv::get('fcm_client_error') ?: 'Kommen automatisch mit dem Schlüssel, sonst google-services.json einfügen')],
            ['App zum Herunterladen', App::apkFile() !== null, App::apkFile() !== null ? 'bereit unter /app' : 'APK fehlt – Server-ZIP aus dem Release verwenden'],
        ];
    }

    private static function action(string $do, array $me, string $page): ?string
    {
        switch ($do) {
            case 'profile':
                Members::update($me['id'], ['phone' => $_POST['phone'] ?? '', 'name' => $_POST['name'] ?? '']);
                return 'Gespeichert.';
            case 'topic':
                Members::newTopic($me['id']);
                Db::run('DELETE FROM {kv} WHERE k = ?', ['notify_ok_' . $me['id']]);
                return 'Neues Thema erstellt. Bitte in ntfy das alte entfernen und das neue abonnieren.';
            case 'test':
            case 'test_alarm':
                $alarm = $do === 'test_alarm';
                $ok = Notify::send(Members::get($me['id']), ['type' => 'test', 'priority' => $alarm ? 5 : 4,
                    'title' => $alarm ? '🚨 Probealarm von Mom Watch' : '🔔 Test von Mom Watch',
                    'body' => $alarm ? 'So klingt ein Alarm. Alles ok, das ist nur ein Test.' : 'Wenn du das liest, kommen die Meldungen an.']);
                if ($ok) self::back($page . '?test=' . ($alarm ? 'alarm' : 'normal') . '#test');
                return 'Konnte nicht verschickt werden. Details unter Admin › Protokoll.';
            case 'notify_ok':
                Kv::set('notify_ok_' . $me['id'], (string) time());
                return 'Super, dein Handy ist eingerichtet.';
            case 'pair_me':
                self::back('/handy?pair=' . Auth::createPairCode($me['id']) . '&self=1#code');
            case 'unpair':
                $id = (string) ($_POST['id'] ?? '');
                $owner = Db::value('SELECT member_id FROM {devices} WHERE id = ?', [$id]);
                if ($owner !== null && (Members::isAdmin($me) || $owner === $me['id'])) Db::run('DELETE FROM {devices} WHERE id = ?', [$id]);
                return 'Handy entkoppelt.';
            case 'unpair_web':
                WebPush::unsubscribe($me, (string) ($_POST['id'] ?? ''));
                return 'Gerät entfernt. Es bekommt keine Meldungen mehr.';
            case 'admin_on':
            case 'admin_off':
                if ($page !== '/admin') return null;
                return Members::setAdmin($me, (string) ($_POST['id'] ?? ''), $do === 'admin_on') ?? ($do === 'admin_on' ? 'Ist jetzt Admin.' : 'Admin-Rechte entzogen.');
            case 'answer':
                if ($page !== '/admin') return null;
                return Help::answer($me, (string) ($_POST['id'] ?? ''), (string) ($_POST['answer'] ?? '')) ?? 'Antwort verschickt.';
            case 'fcm':
                if (!Members::isAdmin($me)) return null;
                $err = Fcm::saveAccount((string) ($_POST['json'] ?? ''));
                return $err ?? 'Firebase-Schlüssel gespeichert. Push an die Android-App ist aktiv.';
            case 'fcm_client':
                if (!Members::isAdmin($me)) return null;
                return Fcm::saveClientJson((string) ($_POST['json'] ?? '')) ?? 'App-Werte gespeichert.';
            case 'site':
                if (!Members::isAdmin($me)) return null;
                return Site::save($_POST) ?? 'Webseite gespeichert.';
            case 'fcm_discover':
                if (!Members::isAdmin($me)) return null;
                return Fcm::discoverClient(true) ? 'App-Werte aus Firebase geholt.' : (Kv::get('fcm_client_error') ?: 'Hat nicht geklappt.');
            case 'github':
                if (!Members::isAdmin($me)) return null;
                $t = (string) ($_POST['token'] ?? '');
                return AppRelease::saveToken($t) ?? (trim($t) === '' ? 'GitHub-Token entfernt.' : 'GitHub-Token gespeichert und geprüft.');
            case 'app_check':
                if (!Members::isAdmin($me)) return null;
                return AppRelease::check();
        }
        return null;
    }

    private static function back(string $to): never
    {
        header('Location: ' . Config::appUrl() . $to, true, 303);
        exit;
    }
}
