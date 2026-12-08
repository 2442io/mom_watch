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
        if ($me['role'] !== 'mama' && (str_starts_with($path, '/networks') || $path === '/invites/accept')) {
            self::networks($method, $path, $in, $me);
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
            ]);
            self::state($me);
            return;
        }
        if ($method === 'POST' && $path === '/sos') {
            Checkins::sos($me, (string) ($in['reason'] ?? 'Hilfe-Knopf'), $loc);
            self::state($me);
            return;
        }
        if ($method === 'POST' && preg_match('#^/checkins/([a-f0-9]{16})/(extend|finish|cancel|location)$#', $path, $m)) {
            $c = Checkins::load($m[1]);
            if (!$c || $c['member_id'] !== $me['id']) { View::json(['error' => 'Nicht gefunden'], 404); return; }
            match ($m[2]) {
                'extend' => Checkins::extend($c, (int) ($in['minutes'] ?? 15), (string) ($in['reason'] ?? ''), $me),
                'finish' => Checkins::finish($c),
                'cancel' => Checkins::cancel($c, (string) ($in['reason'] ?? ''), $me),
                'location' => $loc ? Checkins::location($c, $loc) : $c,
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
            'me' => ['id' => $me['id'], 'name' => $me['name'], 'role' => $me['role']],
            'family' => $family,
            'push' => Fcm::enabled(),
            'app' => App::apkInfo(),
            'server' => ['release' => MW_RELEASE, 'version' => MW_VERSION],
            'checkin' => $mine ? self::checkin($mine) : null,
            'networks' => array_map(static fn($n) => ['id' => $n['id'], 'name' => $n['name'], 'role' => $n['role'], 'size' => (int) $n['size']],
                Networks::of($me['id'])),
            'activities' => array_map(static fn($k, $v) => ['key' => $k, 'label' => $v[0], 'emoji' => $v[1]], array_keys(Logic::ACTIVITIES), Logic::ACTIVITIES),
        ];
        if ($me['role'] !== 'mama') {
            $out['open'] = array_values(array_map([self::class, 'checkin'],
                array_filter(Checkins::open($me), static fn($c) => $c['member_id'] !== $me['id'])));
            $out['recent'] = array_map([self::class, 'checkin'], Checkins::recent(15, $me));
        }
        View::json($out);
    }

    public static function checkin(array $c): array
    {
        return [
            'id' => $c['id'],
            'activity' => $c['activity'],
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
            'title' => Logic::label($c),
            'link' => $c['link'] ?? null,
            'note' => $c['note'] ?? null,
            'mine' => false,
            'traveler_id' => $c['member_id'],
            'networks' => array_column($c['networks'] ?? [], 'name'),
            'end_kind' => $c['end_kind'] ?? null,
            'end_reason' => $c['end_reason'] ?? null,
            'escalate_at' => (int) $c['deadline'] + Logic::ESCALATE_AFTER_MIN * 60,
        ];
    }
}
