<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Pensionistenmodus im Browser (/einfach): dieselben großen Knöpfe wie die einfache App, ohne App und ohne SSO.
 * Verbunden wird einmal mit dem Kopplungs-Code (wie das Mama-Handy) oder mit dem eigenen Konto. Der Browser bekommt
 * dafür ein eigenes Gerät (Tabelle devices, unter „Handy“ sichtbar und entfernbar) und merkt sich dessen Token in einem
 * HttpOnly-Cookie, das nur für /einfach gilt.
 */
final class Simple
{
    public const COOKIE = 'mw_simple';
    public const LABEL = 'Browser (einfach)';

    /** Wie seniorActivityKeys in der App (lib/services/models.dart): nichts mit Sport oder Arbeit. */
    public const ACTIVITIES = ['garten', 'einkaufen', 'spazieren', 'gassi', 'arzt', 'apotheke', 'friseur', 'besuch',
        'kirche', 'friedhof', 'post', 'wandern', 'reise', 'sonstiges'];
    public const DURATIONS = [30 => '½ Stunde', 60 => '1 Stunde', 120 => '2 Stunden', 180 => '3 Stunden'];

    private const OK = [
        'gekoppelt' => 'Verbunden. Ab jetzt reicht diese Seite.',
        'weg' => 'Gute Zeit! Deine Familie weiß Bescheid.',
        'zurueck' => 'Schön, dass du da bist. Deine Familie weiß Bescheid.',
        'laenger' => 'Verlängert um eine halbe Stunde.',
        'gut' => 'Danke! Deine Familie sieht: alles gut.',
        'gelb' => 'Gemeldet. Jemand aus deiner Familie meldet sich.',
        'sos' => 'Notruf gesendet. Deine Familie wird alarmiert.',
    ];

    public static function handle(string $method, string $path): void
    {
        Checkins::maybeTick();
        $dev = self::device();
        $me = $dev ? Members::get($dev['member_id']) : null;

        if ($path === '/einfach/koppeln' && $method === 'POST') {
            self::pair();
            return;
        }
        if (!$me) {
            if ($dev === null && isset($_COOKIE[self::COOKIE])) self::setCookie('', -1);   // Gerät wurde entfernt
            View::page('simple_pair', ['title' => 'Einfach', 'simple' => true, 'error' => null]);
            return;
        }
        if ($method === 'POST' && $path === '/einfach/tun') {
            if (!hash_equals(self::csrf($dev), (string) ($_POST['csrf'] ?? ''))) { self::back(); return; }
            self::act($me, $dev, (string) ($_POST['do'] ?? ''));
            return;
        }
        if ($path !== '/einfach') { self::back(); return; }

        $step = (string) ($_GET['s'] ?? '');
        $c = Checkins::openFor($me['id']);
        if ($c && $step === 'weg') $step = '';
        $act = (string) ($_GET['a'] ?? '');
        if ($step === 'dauer' && !in_array($act, self::ACTIVITIES, true)) $step = 'weg';
        $peers = array_values(array_filter(Networks::peers($me['id']), static fn($k) => $k['phone'] !== '' && $k['role'] !== 'mama'));
        View::page('simple', [
            'title' => 'Einfach', 'simple' => true, 'refresh' => $step === '' ? 60 : 0,
            'who' => $me, 'csrf' => self::csrf($dev), 'step' => $step, 'act' => $act,
            'trip' => $c, 'daily' => Daily::mine($me), 'peers' => $peers,
            'ok' => self::OK[(string) ($_GET['ok'] ?? '')] ?? null,
        ]);
    }

    /** /einfach/konto (nach der SSO-Anmeldung): diesen Browser mit dem eigenen Konto verbinden. */
    public static function linkAccount(array $me): void
    {
        $d = Auth::deviceFor($me['id'], self::LABEL);
        self::setCookie($d['token'], 365 * 86400);
        self::back('gekoppelt');
    }

    private static function pair(): void
    {
        $ip = (string) ($_SERVER['REMOTE_ADDR'] ?? '');
        $code = (string) ($_POST['code'] ?? '');
        $error = null;
        if (!RateLimit::hit('pair:' . $ip, 10, 900)) {
            $error = 'Zu viele Versuche. Bitte in einer Viertelstunde nochmal.';
        } elseif (!($p = Auth::pair($code, self::LABEL))) {
            $error = 'Dieser Code passt nicht oder ist abgelaufen. Bitte einen neuen Code geben lassen.';
        } else {
            self::setCookie($p['token'], 365 * 86400);
            self::back('gekoppelt');
            return;
        }
        View::page('simple_pair', ['title' => 'Einfach', 'simple' => true, 'error' => $error, 'code' => mb_substr($code, 0, 12)], 400);
    }

    private static function act(array $me, array $dev, string $do): void
    {
        $c = Checkins::openFor($me['id']);
        switch ($do) {
            case 'weg':
                $a = (string) ($_POST['activity'] ?? '');
                $min = (int) ($_POST['minutes'] ?? 60);
                if (!in_array($a, self::ACTIVITIES, true) || !isset(self::DURATIONS[$min])) { self::back(); return; }
                if (!$c || $c['status'] === 'active') Checkins::start($me, $a, $min);
                self::back('weg');
                return;
            case 'zurueck':
                if ($c) Checkins::finish($c);
                self::back('zurueck');
                return;
            case 'laenger':
                if ($c && $c['status'] !== 'sos') Checkins::extend($c, 30, '', $me);
                self::back('laenger');
                return;
            case 'gut':
            case 'gelb':
                if (!RateLimit::hit('daily:' . $me['id'], 30, 600)) { self::back(); return; }
                $note = $do === 'gelb' && in_array($_POST['note'] ?? '', Daily::PROBLEMS, true) ? (string) $_POST['note'] : '';
                Daily::answer($me, $do === 'gut' ? 'ok' : 'problem', $note);
                self::back($do);
                return;
            case 'sos':
                // Rot im täglichen Check-in wird ein Notruf (wie in der App); sonst der Hilfe-Knopf
                $d = Daily::mine($me);
                if (!empty($d['open'])) Daily::answer($me, 'alarm', 'Notruf im Browser');
                else Checkins::sos($me, 'Hilfe-Knopf (Browser)');
                self::back('sos');
                return;
            case 'abmelden':
                Db::run('DELETE FROM {devices} WHERE id = ?', [$dev['id']]);
                self::setCookie('', -1);
                self::back();
                return;
        }
        self::back();
    }

    /** Gerät aus dem Cookie (null: kein oder ungültiges Cookie). */
    private static function device(): ?array
    {
        $t = (string) ($_COOKIE[self::COOKIE] ?? '');
        if (!preg_match('/^[a-f0-9]{64}$/', $t)) return null;
        $dev = Db::one('SELECT * FROM {devices} WHERE token_hash = ?', [hash('sha256', $t)]);
        if (!$dev) return null;
        if ((int) $dev['last_seen_at'] < time() - 300) {
            Db::update('devices', ['last_seen_at' => time()], 'id = ?', [$dev['id']]);
            Db::update('members', ['last_seen_at' => time()], 'id = ?', [$dev['member_id']]);
        }
        return $dev;
    }

    public static function csrf(array $dev): string
    {
        return rtrim(strtr(base64_encode(hash_hmac('sha256', 'simple:' . $dev['id'], Config::secret(), true)), '+/', '-_'), '=');
    }

    private static function setCookie(string $value, int $ttl): void
    {
        if (PHP_SAPI === 'cli') return;
        $https = ($_SERVER['HTTPS'] ?? '') === 'on' || ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https'
            || str_starts_with(Config::appUrl(), 'https://');
        setcookie(self::COOKIE, $value, [
            'expires' => $ttl > 0 ? time() + $ttl : 1,
            'path' => rtrim((string) parse_url(Config::appUrl(), PHP_URL_PATH), '/') . '/einfach',
            'secure' => $https, 'httponly' => true, 'samesite' => 'Lax',
        ]);
    }

    private static function back(string $ok = ''): void
    {
        header('Location: ' . Config::appUrl() . '/einfach' . ($ok !== '' ? '?ok=' . $ok : ''), true, 303);
    }
}
