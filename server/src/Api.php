<?php
declare(strict_types=1);

namespace MomWatch;

/** JSON-API für die Android-App (Mama und alle anderen). Anmeldung: einmal koppeln, danach Bearer-Token. */
final class Api
{
    public static function handle(string $method, string $path): void
    {
        header('Cache-Control: no-store');
        $in = json_decode((string) file_get_contents('php://input'), true);
        $in = is_array($in) ? $in : [];

        // Anmelden aus der App: App hat /app-login/<Geheimnis> im Browser geöffnet und fragt hier, ob es geklappt hat
        if ($method === 'POST' && $path === '/login-poll') {
            $nonce = (string) ($in['nonce'] ?? '');
            if (!preg_match('/^[a-f0-9]{32,64}$/', $nonce)) { View::json(['error' => 'Ungültig'], 400); return; }
            $r = Auth::loginPoll($nonce, (string) ($in['device'] ?? 'Handy'));
            if ($r === null) { View::json(['waiting' => true]); return; }
            View::json(['token' => $r['token'], 'name' => $r['member']['name'], 'role' => $r['member']['role']]);
            return;
        }
        if ($method === 'POST' && $path === '/pair') {
            if (!RateLimit::hit('pair:' . ($_SERVER['REMOTE_ADDR'] ?? ''), 10, 900)) { View::json(['error' => 'Zu viele Versuche. Bitte später nochmal.'], 429); return; }
            $r = Auth::pair((string) ($in['code'] ?? ''), (string) ($in['device'] ?? 'Handy'));
            if (!$r) { View::json(['error' => 'Dieser Code ist ungültig oder abgelaufen.'], 400); return; }
            View::json(['token' => $r['token'], 'name' => $r['member']['name'], 'role' => $r['member']['role']]);
            return;
        }

        $me = Auth::deviceMember();
        if (!$me) { View::json(['error' => 'Nicht gekoppelt'], 401); return; }
        Checkins::maybeTick();
        $loc = isset($in['lat'], $in['lng']) ? ['lat' => $in['lat'], 'lng' => $in['lng'], 'acc' => $in['acc'] ?? null] : null;

        if ($method === 'GET' && $path === '/state') {
            self::state($me);
            return;
        }
        // Netzwerke verwalten und Einladungen annehmen (nicht für Mama)
        if ($me['role'] !== 'mama' && (str_starts_with($path, '/networks') || str_starts_with($path, '/invites/'))) {
            self::networks($method, $path, $in, $me);
            return;
        }
        // Nachrichten (nicht für die einfache App)
        if ($me['role'] !== 'mama' && ($path === '/chats' || str_starts_with($path, '/chats/'))) {
            if ($path === '/chats') { View::json(['chats' => Chat::overview($me)]); return; }
            $parts = explode('/', substr($path, 7));
            $chat = Chat::resolve($parts[0], $me);
            if (!$chat) { View::json(['error' => 'Diesen Chat gibt es nicht.'], 404); return; }
            // Datei/Bild einer Nachricht: /chats/<key>/file/<nachricht>
            if (count($parts) === 3 && $parts[1] === 'file' && $method === 'GET') {
                $f = Chat::file($chat, $me, $parts[2]);
                if (!$f) { View::json(['error' => 'Datei nicht gefunden'], 404); return; }
                Chat::serveFile($f);
                return;
            }
            // Schlüssel aller, die diesen Chat lesen dürfen (für Ende-zu-Ende)
            if (count($parts) === 2 && $parts[1] === 'keys' && $method === 'GET') {
                View::json(E2e::keysFor(E2e::chatMembers($chat, $me)));
                return;
            }
            // Reaktion (Smiley) auf eine Nachricht: setzen, ändern, gleicher noch einmal = entfernen
            if (count($parts) === 2 && $parts[1] === 'react' && $method === 'POST') {
                $err = Chat::react($chat, $me, (string) ($in['id'] ?? ''), (string) ($in['emoji'] ?? ''));
                if ($err !== null) { View::json(['error' => $err], 400); return; }
                View::json(['reactions' => Chat::reactions(Chat::recentIds($chat, $me), $me)]);
                return;
            }
            if (count($parts) !== 1) { View::json(['error' => 'Nicht gefunden'], 404); return; }
            if ($method === 'POST' && is_array($in['e2e'] ?? null)) {
                $blob = isset($in['e2e']['blob']) ? base64_decode((string) $in['e2e']['blob'], true) : null;
                if ($blob === false) { View::json(['error' => 'Die Datei ist beschädigt angekommen.'], 400); return; }
                $err = Chat::send($chat, $me, '', null, ['env' => $in['e2e']['env'] ?? null, 'kind' => $in['e2e']['kind'] ?? 'text', 'blob' => $blob]);
                if ($err !== null) { View::json(['error' => $err], 400); return; }
            } elseif ($method === 'POST') {
                $file = null;
                if (is_array($in['file'] ?? null)) {
                    $data = base64_decode((string) ($in['file']['data'] ?? ''), true);
                    if ($data === false) { View::json(['error' => 'Die Datei ist beschädigt angekommen.'], 400); return; }
                    $file = ['name' => (string) ($in['file']['name'] ?? ''), 'data' => $data];
                }
                $err = Chat::send($chat, $me, (string) ($in['text'] ?? ''), $file);
                if ($err !== null) { View::json(['error' => $err], 400); return; }
            }
            View::json(['chat' => ['key' => $chat['key'], 'kind' => $chat['kind'], 'name' => $chat['name']],
                'messages' => Chat::messages($chat, $me, max(0, (int) ($_GET['after'] ?? 0))),
                // Reaktionen auch auf ältere Nachrichten (die App lädt nur neue nach)
                'reactions' => Chat::reactions(Chat::recentIds($chat, $me), $me),
                'reaction_choices' => Chat::REACTIONS]);
            return;
        }
        if ($method === 'GET' && $path === '/history') {
            $h = Checkins::history($me, (string) ($_GET['group'] ?? 'week'), (int) ($_GET['page'] ?? 0));
            foreach ($h['periods'] as &$p) $p['items'] = self::withTrackFlag($p['items']);
            unset($p);
            View::json($h);
            return;
        }
        if ($method === 'GET' && $path === '/steps') {
            View::json(Steps::stats($me, (string) ($_GET['period'] ?? 'week'), (int) ($_GET['offset'] ?? 0),
                isset($_GET['network']) && $_GET['network'] !== '' ? (string) $_GET['network'] : null));
            return;
        }
        if ($method === 'GET' && $path === '/stats') {
            View::json(Stats::compute($me, (int) ($_GET['days'] ?? 30), isset($_GET['network']) && $_GET['network'] !== '' ? (string) $_GET['network'] : null));
            return;
        }
        // Eigenes Profil und Test-Meldung
        if ($method === 'POST' && $path === '/me') {
            Members::update($me['id'], ['name' => $in['name'] ?? $me['name'], 'phone' => $in['phone'] ?? $me['phone']]);
            self::state(Members::get($me['id']));
            return;
        }
        if ($method === 'POST' && $path === '/me/test') {
            $alarm = !empty($in['alarm']);
            $ok = Notify::send($me, ['type' => 'test', 'priority' => $alarm ? 5 : 4,
                'title' => $alarm ? '🚨 Probealarm von Mom Watch' : '🔔 Test von Mom Watch',
                'body' => $alarm ? 'So klingt ein Alarm. Alles ok, das ist nur ein Test.' : 'Wenn du das liest, kommen die Meldungen an.']);
            View::json(['ok' => $ok, 'msg' => $ok ? 'Test verschickt.' : 'Konnte nicht verschickt werden. Details im Protokoll.']);
            return;
        }
        // Admin-Bereich (nur Admins): dasselbe wie /admin im Web
        if (str_starts_with($path, '/admin')) {
            if (!Members::isAdmin($me)) { View::json(['error' => 'Nur für Admins'], 403); return; }
            self::admin($method, $path, $in, $me);
            return;
        }
        // Ende-zu-Ende: eigenen öffentlichen Schlüssel melden; Schlüssel der Empfänger einer Meldung holen
        if ($method === 'POST' && $path === '/e2e/key') {
            $err = E2e::saveKey($me, (string) ($in['pub'] ?? ''), 'app', (string) ($in['label'] ?? ''));
            if ($err !== null) { View::json(['error' => $err], 400); return; }
            View::json(['ok' => true]);
            return;
        }
        if ($method === 'GET' && $path === '/e2e/keys') {
            if (isset($_GET['checkin'])) {
                $c = Checkins::load((string) $_GET['checkin']);
                if (!$c || $c['member_id'] !== $me['id']) { View::json(['error' => 'Nicht gefunden'], 404); return; }
                $nets = array_column($c['networks'] ?? [], 'id');
            } else {
                $nets = isset($_GET['networks']) && $_GET['networks'] !== '' ? explode(',', (string) $_GET['networks']) : Networks::ids($me['id']);
            }
            View::json(E2e::keysFor(E2e::networkMembers($me, $nets)));
            return;
        }
        // Hilfe: Fragen an die Verwalter
        if ($path === '/help' || preg_match('#^/help/([a-f0-9]{16})/answer$#', $path, $hm)) {
            $err = null;
            if ($method === 'POST' && $path === '/help') $err = Help::ask($me, (string) ($in['question'] ?? ''));
            elseif ($method === 'POST' && isset($hm[1])) $err = Help::answer($me, $hm[1], (string) ($in['answer'] ?? ''));
            elseif ($method !== 'GET') { View::json(['error' => 'Nicht gefunden'], 404); return; }
            if ($err !== null) { View::json(['error' => $err], 400); return; }
            View::json(['mine' => Help::mine($me), 'inbox' => Members::isAdmin($me) ? Help::inbox() : null, 'admin' => Members::isAdmin($me)]);
            return;
        }
        // Täglicher Check-in: melden (Grün/Gelb/Rot), kümmern, einrichten
        if ($path === '/daily' || str_starts_with($path, '/daily/')) {
            self::daily($method, $path, $in, $me, $loc);
            return;
        }
        if ($method === 'POST' && $path === '/battery') {
            if (!isset($in['level']) || !is_numeric($in['level'])) { View::json(['error' => 'level fehlt'], 400); return; }
            View::json(['ok' => true, 'warned' => Battery::report($me, (int) $in['level'], !empty($in['charging']),
                isset($in['steps_life']) && is_numeric($in['steps_life']) ? (int) $in['steps_life'] : null,
                is_array($in['steps_days'] ?? null) ? $in['steps_days'] : [])]);
            return;
        }
        if ($method === 'POST' && $path === '/push-token') {
            $t = trim((string) ($in['token'] ?? ''));
            if ($t !== '' && strlen($t) <= 255) {
                // Ein Token gehört immer nur zu einem Gerät
                Db::run('UPDATE {devices} SET fcm_token = NULL WHERE fcm_token = ? AND id <> ?', [$t, Auth::$device['id']]);
                Db::update('devices', ['fcm_token' => $t, 'platform' => mb_substr((string) ($in['platform'] ?? 'android'), 0, 20)], 'id = ?', [Auth::$device['id']]);
            }
            View::json(['ok' => true, 'push' => Fcm::enabled()]);
            return;
        }
        // Route einer Tour für die Karte in der App (nur wer die Meldung sehen darf)
        if ($method === 'GET' && preg_match('#^/checkins/([a-f0-9]{16})/track$#', $path, $m)) {
            $c = Checkins::load($m[1]);
            if (!$c || !Checkins::visibleTo($c, $me)) { View::json(['error' => 'Nicht gefunden'], 404); return; }
            View::json(['points' => Checkins::track($c, (int) ($_GET['since'] ?? 0), (int) ($_GET['max'] ?? 400)),
                'open' => in_array($c['status'], Logic::OPEN, true), 'keep_days' => Checkins::TRACK_KEEP_DAYS]);
            return;
        }
        // Meldungen anderer: bestätigen, kümmern, beenden (nur wer sie sehen darf)
        if ($method === 'POST' && preg_match('#^/checkins/([a-f0-9]{16})/(ack|care|close)$#', $path, $m)) {
            $c = Checkins::load($m[1]);
            if (!$c || !Checkins::visibleTo($c, $me) || $c['member_id'] === $me['id']) { View::json(['error' => 'Nicht gefunden'], 404); return; }
            match ($m[2]) {
                'ack' => Checkins::ack($c, $me),
                'care' => Checkins::takeCare($c, $me),
                'close' => in_array($c['status'], Logic::OPEN, true) ? Checkins::finish($c, $me['name']) : null,
            };
            self::state($me);
            return;
        }
        // Eigene Meldung: starten, verlängern (mit Grund), zurück, abbrechen (mit Grund), Standort
        if ($method === 'POST' && $path === '/checkins') {
            Checkins::start($me, (string) ($in['activity'] ?? 'sonstiges'), (int) ($in['minutes'] ?? 30), $loc, [
                'title' => $in['title'] ?? null, 'link' => $in['link'] ?? null, 'note' => $in['note'] ?? null,
                'starts_at' => $in['starts_at'] ?? null, 'until' => $in['until'] ?? null,
                'networks' => isset($in['networks']) && is_array($in['networks']) ? $in['networks'] : null,
                'secret' => $in['secret'] ?? null, 'secret_loc' => !empty($in['secret_loc']),
                'activity_label' => $in['activity_label'] ?? null, 'emoji' => $in['emoji'] ?? null,
                'loc_every' => $in['loc_every'] ?? 0,
                'with' => $in['with'] ?? null,
                'meter' => $in['meter'] ?? null,
            ]);
            self::state($me);
            return;
        }
        // Eigene Aktivitäten („Was?“ selbst definieren): anlegen bzw. entfernen
        if ($method === 'POST' && ($path === '/activities' || $path === '/activities/delete')) {
            if ($path === '/activities') Activities::add($me['id'], $in['label'] ?? null, $in['emoji'] ?? null);
            else Activities::forget($me['id'], (string) ($in['label'] ?? ''));
            self::state($me);
            return;
        }
        if ($method === 'POST' && $path === '/sos') {
            Checkins::sos($me, (string) ($in['reason'] ?? 'Hilfe-Knopf'), $loc, isset($in['secret']) ? (string) $in['secret'] : null);
            self::state($me);
            return;
        }
        if ($method === 'POST' && preg_match('#^/checkins/([a-f0-9]{16})/(extend|finish|cancel|location|locmode|nudge)$#', $path, $m)) {
            $c = Checkins::load($m[1]);
            // Mitreisende dürfen beenden, verlängern, abbrechen und erinnern; Standort und Standort-Modus nur die meldende Person
            $own = $c && $c['member_id'] === $me['id'];
            if (!$c || !($own || (Checkins::canControl($c, $me) && in_array($m[2], ['extend', 'finish', 'cancel', 'nudge'], true)))) {
                View::json(['error' => 'Nicht gefunden'], 404);
                return;
            }
            if ($m[2] === 'nudge') {
                $err = Checkins::nudge($c);
                if ($err !== null) { View::json(['error' => $err], 409); return; }
                self::state($me);
                return;
            }
            match ($m[2]) {
                'extend' => Checkins::extend($c, (int) ($in['minutes'] ?? 15), (string) ($in['reason'] ?? ''), $me),
                'finish' => Checkins::finish($c, $own ? null : $me['name'], isset($in['at']) ? (int) $in['at'] : null, $own ? Steps::meterIn($in['meter'] ?? null) : null),
                'locmode' => Checkins::setLocEvery($c, $in['every'] ?? 0, array_key_exists('secret', $in) ? (string) ($in['secret'] ?? '') : null),
                'cancel' => Checkins::cancel($c, (string) ($in['reason'] ?? ''), $me, $own ? Steps::meterIn($in['meter'] ?? null) : null),
                'location' => isset($in['secret'])
                    ? Checkins::location($c, [], (string) $in['secret'], is_numeric($in['loc_ts'] ?? null) ? (int) $in['loc_ts'] : null)
                    : ($loc ? Checkins::location($c, $loc, null, is_numeric($in['loc_ts'] ?? null) ? (int) $in['loc_ts'] : null) : $c),
            };
            self::state($me);
            return;
        }
        View::json(['error' => 'Unbekannt'], 404);
    }

    private static function networks(string $method, string $path, array $in, array $me): void
    {
        if ($method === 'POST' && $path === '/invites/accept') {
            // Akzeptiert den ganzen Link oder nur den Token
            $token = preg_replace('#^.*/einladung/#', '', trim((string) ($in['token'] ?? '')));
            $token = (string) preg_replace('/[^A-Za-z0-9_-]/', '', (string) $token);
            if (!RateLimit::hit('inv:' . $me['id'], 20, 900)) { View::json(['error' => 'Zu viele Versuche.'], 429); return; }
            $n = Networks::accept($token, $me);
            if (!$n) { View::json(['error' => 'Dieser Einladungs-Link gilt nicht (mehr). Bitte um einen neuen.'], 400); return; }
            View::json(['ok' => true, 'msg' => 'Willkommen in „' . $n['name'] . '“!', 'networks' => self::networkList($me)]);
            return;
        }
        if ($method === 'POST' && preg_match('#^/invites/([a-f0-9]{16})/(accept|decline)$#', $path, $m)) {
            $n = Networks::answer($m[1], $me, $m[2] === 'accept');
            if ($n === null) { View::json(['error' => 'Diese Einladung gibt es nicht mehr.'], 404); return; }
            View::json(['ok' => true, 'msg' => $n ? 'Willkommen in „' . $n['name'] . '“!' : 'Einladung abgelehnt.', 'networks' => self::networkList($me)]);
            return;
        }
        if ($method === 'GET' && $path === '/networks') { View::json(['networks' => self::networkList($me)]); return; }
        if ($method === 'POST' && $path === '/networks') {
            $name = trim((string) ($in['name'] ?? ''));
            if ($name === '') { View::json(['error' => 'Bitte einen Namen eingeben.'], 400); return; }
            Networks::create($name, $me);
            View::json(['ok' => true, 'msg' => 'Netzwerk angelegt.', 'networks' => self::networkList($me)]);
            return;
        }
        if ($method === 'POST' && preg_match('#^/networks/([a-z0-9]{16})/([a-z_]+)$#', $path, $m)) {
            $n = Networks::get($m[1]);
            if (!$n || Networks::role($n['id'], $me['id']) === null) { View::json(['error' => 'Nicht gefunden'], 404); return; }
            $r = Networks::act($n, $me, $m[2], $in);
            if (isset($r['error'])) { View::json(['error' => $r['error']], 400); return; }
            if (isset($r['token'])) $r['link'] = Config::appUrl() . '/einladung/' . $r['token'];
            unset($r['token']);
            View::json(['ok' => true] + $r + ['networks' => self::networkList($me)]);
            return;
        }
        View::json(['error' => 'Nicht gefunden'], 404);
    }

    private static function daily(string $method, string $path, array $in, array $me, ?array $loc): void
    {
        if ($method === 'POST' && $path === '/daily/answer') {
            if (!RateLimit::hit('daily:' . $me['id'], 30, 600)) { View::json(['error' => 'Zu viele Meldungen. Bitte kurz warten.'], 429); return; }
            $r = Daily::answer($me, (string) ($in['code'] ?? ''), (string) ($in['note'] ?? ''), $loc, isset($in['secret']) ? (string) $in['secret'] : null,
                null, isset($in['at']) ? (int) $in['at'] : null);
            if (isset($r['error'])) { View::json(['error' => $r['error']], 400); return; }
            self::state(Members::get($me['id']));
            return;
        }
        if ($method === 'POST' && preg_match('#^/daily/([a-f0-9]{16})/care$#', $path, $m)) {
            $err = Daily::care($me, $m[1]);
            if ($err !== null) { View::json(['error' => $err], 404); return; }
            self::state($me);
            return;
        }
        if ($me['role'] === 'mama') { View::json(['error' => 'Nicht gefunden'], 404); return; }
        if ($method === 'GET' && $path === '/daily/plans') {
            View::json(['people' => Daily::editable($me), 'repeats' => Daily::REPEATS, 'graces' => Daily::GRACES]);
            return;
        }
        if ($method === 'POST' && preg_match('#^/daily/plans/([a-f0-9]{16})$#', $path, $m)) {
            $err = Daily::save($me, $m[1], $in);
            if ($err !== null) { View::json(['error' => $err], 400); return; }
            View::json(['ok' => true, 'msg' => !empty($in['delete']) ? 'Täglicher Check-in entfernt.' : 'Gespeichert.', 'people' => Daily::editable($me)]);
            return;
        }
        View::json(['error' => 'Nicht gefunden'], 404);
    }

    private static function admin(string $method, string $path, array $in, array $me): void
    {
        $msg = null;
        if ($method === 'POST') {
            $json = (string) ($in['json'] ?? '');
            $msg = match ($path) {
                '/admin/fcm' => Fcm::saveAccount($json) ?? 'Firebase-Schlüssel gespeichert. Push ist aktiv.',
                '/admin/fcm-client' => Fcm::saveClientJson($json) ?? 'App-Werte gespeichert.',
                '/admin/fcm-discover' => Fcm::discoverClient(true) ? 'App-Werte aus Firebase geholt.' : (Kv::get('fcm_client_error') ?: 'Hat nicht geklappt.'),
                '/admin/site' => Site::save($in) ?? 'Webseite gespeichert.',
                '/admin/github' => AppRelease::saveToken((string) ($in['token'] ?? '')) ?? (trim((string) ($in['token'] ?? '')) === '' ? 'GitHub-Token entfernt.' : 'GitHub-Token gespeichert und geprüft. Tippe „Jetzt prüfen“ oder warte bis zur nächsten vollen Stunde.'),
                '/admin/app-check' => AppRelease::check(),
                '/admin/admins' => (static fn($e) => $e === null ? (!empty($in['on']) ? 'Ist jetzt Admin.' : 'Admin-Rechte entzogen.') : $e)
                    (Members::setAdmin($me, (string) ($in['id'] ?? ''), !empty($in['on']))),
                '/admin/probe' => (static fn($p) => $p['ok'] ? 'Verbindung zu ntfy ok.' : 'ntfy nicht erreichbar: ' . $p['detail'])(Notify::probe()),
                default => null,
            };
            if ($msg === null) { View::json(['error' => 'Nicht gefunden'], 404); return; }
        } elseif ($path !== '/admin') { View::json(['error' => 'Nicht gefunden'], 404); return; }
        $cc = Fcm::clientConfig();
        View::json([
            'msg' => $msg,
            'status' => array_map(static fn($s) => ['label' => $s[0], 'ok' => (bool) $s[1], 'hint' => $s[2]], Web::status()),
            'fcm_project' => Fcm::account()['project_id'] ?? null,
            'fcm_client' => $cc ? $cc['appId'] : null,
            'fcm_client_error' => Kv::get('fcm_client_error') ?: null,
            'cron_cli' => defined('MW_CRON_CLI') ? (string) MW_CRON_CLI : 'php ' . MW_ROOT . '/cron.php',
            'cron_url' => Config::get('CRON_KEY') !== '' ? Config::appUrl() . '/cron/' . Config::get('CRON_KEY') : null,
            'version' => MW_RELEASE . ' (' . MW_VERSION . ')',
            'server_url' => Config::appUrl(),
            'ops' => Stats::ops(30),
            'questions_open' => count(array_filter(Help::inbox(), static fn($q) => $q['answer'] === null)),
            'github' => AppRelease::info() + ['app' => App::apkInfo()],
            'site' => Site::settings(),
            'admins' => Members::adminList(),
            'me' => $me['id'],
            'site_fields' => array_map(static fn($k, $f) => ['key' => $k, 'label' => $f[0], 'type' => $f[1]], array_keys(Site::FIELDS), Site::FIELDS),
            'log' => array_map(static fn($l) => ['ok' => (bool) $l['ok'], 'type' => $l['type'], 'name' => $l['name'] ?? '?', 'at' => (int) $l['at'], 'detail' => $l['detail']],
                Db::all('SELECT l.*, m.name FROM {notify_log} l LEFT JOIN {members} m ON m.id = l.member_id ORDER BY l.at DESC LIMIT 30')),
        ]);
    }

    /** Netzwerke mit Mitgliedern für die App. */
    private static function networkList(array $me): array
    {
        return array_map(static function ($n) use ($me) {
            $role = $n['role'];
            return [
                'id' => $n['id'], 'name' => $n['name'], 'role' => $role, 'size' => (int) $n['size'],
                'can_manage' => in_array($role, ['founder', 'moderator'], true),
                'open_invites' => Networks::openInvites($n['id']),
                'members' => array_map(static fn($m) => [
                    'id' => $m['id'], 'name' => $m['name'], 'role' => $m['net_role'], 'kind' => $m['role'],
                    'phone' => $m['phone'], 'me' => $m['id'] === $me['id'],
                    'paired' => (int) Db::value('SELECT COUNT(*) FROM {devices} WHERE member_id = ?', [$m['id']]) > 0,
                ], Networks::members($n['id'])),
            ];
        }, Networks::of($me['id']));
    }

    private static function state(array $me): void
    {
        $family = array_values(array_map(static fn($k) => ['name' => $k['name'], 'phone' => $k['phone'], 'role' => $k['role']],
            array_filter(Networks::peers($me['id']), static fn($k) => $k['phone'] !== '')));
        $mine = Checkins::openFor($me['id']);
        $out = [
            'now' => time(),
            'me' => ['id' => $me['id'], 'name' => $me['name'], 'role' => $me['role'], 'phone' => $me['phone'], 'is_admin' => Members::isAdmin($me)],
            'firebase' => Fcm::clientConfig(),
            'family' => $family,
            'push' => Fcm::enabled(),
            'app' => App::apkInfo(),
            'server' => ['release' => MW_RELEASE, 'version' => MW_VERSION],
            'checkin' => $mine ? self::checkin($mine) : null,
            'networks' => array_map(static fn($n) => ['id' => $n['id'], 'name' => $n['name'], 'role' => $n['role'], 'size' => (int) $n['size']],
                Networks::of($me['id'])),
            'invites' => $me['role'] === 'mama' ? [] : array_map(static fn($i) => ['id' => $i['id'], 'network' => $i['network_name'],
                'by' => (string) ($i['by_name'] ?? ''), 'at' => (int) $i['created_at']], Networks::pendingFor($me)),
            'chat_unread' => $me['role'] === 'mama' ? 0 : Chat::unreadTotal($me),
            'daily' => Daily::mine($me),
            'daily_board' => $me['role'] === 'mama' ? [] : Daily::board($me),
            'low_battery' => $me['role'] === 'mama' ? [] : Battery::lowPeers($me),
            'activities' => array_map(static fn($k, $v) => ['key' => $k, 'label' => $v[0], 'emoji' => $v[1]], array_keys(Logic::ACTIVITIES), Logic::ACTIVITIES),
            'my_activities' => Activities::mine($me['id']),
            'donate' => Site::donate(),
        ];
        if ($me['role'] !== 'mama') {
            $out['open'] = array_values(array_map([self::class, 'checkin'],
                array_filter(Checkins::open($me), static fn($c) => $c['member_id'] !== $me['id'])));
            // has_track: in der Übersicht führt ein Tipp auf den Eintrag direkt zum Weg
            $out['recent'] = self::withTrackFlag(Checkins::recent(15, $me));
        }
        View::json($out);
    }

    /** Touren für die App, jeweils mit has_track (gibt es eine gespeicherte Route?) – eine Abfrage für alle. */
    private static function withTrackFlag(array $list): array
    {
        $ids = [];
        foreach ($list as $c) if ((int) ($c['loc_every'] ?? 0) >= 0) $ids[] = $c['id'];
        $tracks = Checkins::withTrack($ids);
        return array_map(static fn($c) => self::checkin($c) + ['has_track' => isset($tracks[$c['id']])], $list);
    }

    public static function checkin(array $c): array
    {
        return [
            'id' => $c['id'],
            'activity' => $c['activity'],
            'activity_label' => $c['activity_label'] ?? null,
            'emoji' => Logic::actOf($c)['emoji'],
            'traveler' => $c['traveler_name'],
            'traveler_phone' => $c['traveler_phone'],
            'status' => $c['status'],
            'started_at' => (int) $c['started_at'],
            'deadline' => (int) $c['deadline'],
            'ended_at' => $c['ended_at'] !== null ? (int) $c['ended_at'] : null,
            'extensions' => (int) $c['extensions'],
            'sos_reason' => $c['sos_reason'],
            'handled_by' => $c['handled_by_name'],
            'handled_by_id' => $c['handled_by'],
            'acks' => array_map(static fn($a) => ['id' => $a['member_id'], 'name' => $a['name']], $c['acks']),
            'map' => Logic::mapsUrl($c),
            'loc_at' => $c['loc_at'] !== null ? (int) $c['loc_at'] : null,
            'loc_every' => (int) ($c['loc_every'] ?? 0),
            'nudge_at' => Logic::nudgeAt($c, Checkins::lastNudge($c['id'])),
            'companions' => array_map(static fn($x) => ['id' => $x['id'], 'name' => $x['name']], $c['companions'] ?? []),
            'title' => Logic::label($c),
            'link' => $c['link'] ?? null,
            'secret' => $c['secret'] ?? null,
            'note' => $c['note'] ?? null,
            'mine' => false,
            'traveler_id' => $c['member_id'],
            'networks' => array_column($c['networks'] ?? [], 'name'),
            'end_kind' => $c['end_kind'] ?? null,
            'end_reason' => $c['end_reason'] ?? null,
            'escalate_at' => (int) $c['deadline'] + Logic::ESCALATE_AFTER_MIN * 60,
            // Akku und Schritte der Tour (nur Android-App; Web/iPhone: null)
            'battery_start' => isset($c['battery_start']) ? (int) $c['battery_start'] : null,
            'battery_end' => isset($c['battery_end']) ? (int) $c['battery_end'] : null,
            'battery_charged' => !empty($c['battery_charged']),
            'steps' => isset($c['steps']) ? (int) $c['steps'] : null,
        ];
    }
}
