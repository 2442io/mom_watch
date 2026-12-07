<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Web-App der Kinder. Alle Formulare sind POST mit CSRF-Token (geprüft in App::run).
 *
 * Seiten (unten als Reiter):  /  Übersicht  ·  /handy  Mein Handy  ·  /familie  Familie  ·  /system  System (Verwalter)
 * Dazu /einrichtung: der geführte Weg vom ersten Login bis zum ersten Probealarm.
 */
final class Web
{
    /** Seiten, die Einstellungs-Formulare annehmen (POST → Aktion → zurück auf dieselbe Seite). */
    private const PAGES = ['/handy', '/familie', '/system', '/einrichtung', '/settings'];

    public static function handle(string $method, string $path, array $me): void
    {
        $me = Members::get($me['id']) ?? $me;
        if ($method === 'GET' && $path === '/') {
            View::page('home', ['me' => $me, 'tab' => 'home', 'title' => 'Übersicht', 'open' => Checkins::open(),
                'recent' => Checkins::recent(10), 'journey' => self::journey($me), 'refresh' => 30]);
            return;
        }
        if ($method === 'POST' && preg_match('#^/c/([a-f0-9]{16})/(ack|care|close)$#', $path, $m)) {
            $c = Checkins::load($m[1]);
            if ($c) {
                match ($m[2]) {
                    'ack' => Checkins::ack($c, $me),
                    'care' => Checkins::takeCare($c, $me),
                    'close' => in_array($c['status'], Logic::OPEN, true) ? Checkins::finish($c, $me['name']) : null,
                };
            }
            self::back('/');
        }
        if (in_array($path, self::PAGES, true)) {
            if ($method === 'POST') {
                $page = $path === '/settings' ? '/handy' : $path;
                $flash = self::action((string) ($_POST['do'] ?? ''), $me, $page);
                self::back($page . ($flash ? '?ok=' . rawurlencode($flash) : ''));
            }
            if ($path === '/settings') self::back('/handy');
            if ($path === '/system' && !$me['is_admin']) self::back('/');
            self::render($path, $me);
            return;
        }
        View::page('message', ['title' => 'Nicht gefunden', 'text' => 'Diese Seite gibt es nicht.', 'me' => $me, 'link' => Config::appUrl() . '/'], 404);
    }

    private static function render(string $path, array $me): void
    {
        $common = ['me' => $me, 'ok' => isset($_GET['ok']) ? (string) $_GET['ok'] : null];
        $myDevices = Db::all('SELECT * FROM {devices} WHERE member_id = ? ORDER BY created_at', [$me['id']]);
        switch ($path) {
            case '/einrichtung':
                View::page('journey', $common + ['tab' => 'home', 'title' => 'Einrichtung', 'journey' => self::journey($me),
                    'mama' => self::mama()]);
                return;
            case '/handy':
                View::page('phone', $common + ['tab' => 'phone', 'title' => 'Mein Handy', 'devices' => $myDevices,
                    'notifyOk' => Kv::get('notify_ok_' . $me['id']) !== null,
                    'testSent' => isset($_GET['test']),
                    'pairCode' => isset($_GET['pair'], $_GET['self']) ? (string) $_GET['pair'] : null]);
                return;
            case '/familie':
                View::page('family', $common + ['tab' => 'family', 'title' => 'Familie', 'members' => self::membersWithDevices(),
                    'pairCode' => isset($_GET['pair']) && $me['is_admin'] && !isset($_GET['self']) ? (string) $_GET['pair'] : null,
                    'pairFor' => isset($_GET['for']) ? Members::get((string) $_GET['for']) : null]);
                return;
            case '/system':
                View::page('system', $common + ['tab' => 'system', 'title' => 'System', 'status' => self::status(),
                    'fcm' => Fcm::account()['project_id'] ?? null,
                    'outbound' => isset($_GET['probe']) ? Notify::probe() : null,
                    'log' => Db::all('SELECT l.*, m.name FROM {notify_log} l LEFT JOIN {members} m ON m.id = l.member_id ORDER BY l.at DESC LIMIT 20')]);
                return;
        }
    }

    private static function mama(): ?array
    {
        return Db::one("SELECT * FROM {members} WHERE role = 'mama' ORDER BY created_at LIMIT 1");
    }

    private static function membersWithDevices(): array
    {
        $out = [];
        foreach (Members::all() as $m) {
            $m['devices'] = Db::all('SELECT * FROM {devices} WHERE member_id = ? ORDER BY created_at', [$m['id']]);
            $out[] = $m;
        }
        return $out;
    }

    /**
     * Der geführte Weg. Verwalter: Mama anlegen → Mamas Handy → eigenes Handy → Geschwister.
     * Alle anderen Kinder: nur das eigene Handy (und die Telefonnummer für Mamas Notruf-Kacheln).
     * @return array{steps: list<array{key:string,title:string,text:string,done:bool,href:string,cta:string}>, done:int, total:int, next:?array}
     */
    public static function journey(array $me): array
    {
        $mama = self::mama();
        $mamaPaired = $mama && (int) Db::value('SELECT COUNT(*) FROM {devices} WHERE member_id = ?', [$mama['id']]) > 0;
        $myPush = (int) Db::value('SELECT COUNT(*) FROM {devices} WHERE member_id = ? AND fcm_token IS NOT NULL', [$me['id']]) > 0;
        $notifyOk = $myPush || Kv::get('notify_ok_' . $me['id']) !== null;
        $kids = count(Members::kids());
        $steps = [];
        if ($me['is_admin']) {
            $steps[] = ['key' => 'mama', 'title' => 'Mama anlegen', 'done' => $mama !== null,
                'text' => 'Name und Telefonnummer. Daraus entsteht ein Code für ihr Handy.', 'href' => '/familie#mama-neu', 'cta' => 'Mama anlegen'];
            $steps[] = ['key' => 'mama_phone', 'title' => 'App auf Mamas Handy', 'done' => $mamaPaired,
                'text' => 'App installieren und den 6-stelligen Code eingeben. Danach braucht Mama nichts mehr einzustellen.',
                'href' => $mama ? '/familie#mama' : '/familie#mama-neu', 'cta' => 'Code für Mamas Handy'];
        }
        $steps[] = ['key' => 'me', 'title' => 'Dein Handy einrichten', 'done' => $notifyOk,
            'text' => 'Damit dich ein Alarm sicher erreicht, auch nachts und bei „Nicht stören“.', 'href' => '/handy', 'cta' => 'Benachrichtigungen einrichten'];
        $steps[] = ['key' => 'phone', 'title' => 'Deine Telefonnummer', 'done' => $me['phone'] !== '',
            'text' => 'Erscheint auf Mamas Notruf-Kacheln, damit sie dich mit einem Tipp anrufen kann.', 'href' => '/handy#nummer', 'cta' => 'Nummer eintragen'];
        if ($me['is_admin']) {
            $steps[] = ['key' => 'family', 'title' => 'Geschwister einladen', 'done' => $kids > 1,
                'text' => 'Schick ihnen den Link. Sie melden sich mit dem SSO an und richten ihr Handy selbst ein.', 'href' => '/familie#einladen', 'cta' => 'Link teilen'];
        }
        $done = count(array_filter($steps, static fn($s) => $s['done']));
        $next = null;
        foreach ($steps as $s) if (!$s['done']) { $next = $s; break; }
        return ['steps' => $steps, 'done' => $done, 'total' => count($steps), 'next' => $next];
    }

    /** Technischer Zustand für Verwalter: was läuft, was fehlt noch? */
    private static function status(): array
    {
        $cli = (int) (Kv::get('cron_cli') ?? 0);
        $web = (int) (Kv::get('cron_web') ?? 0);
        $cmd = defined('MW_CRON_CLI') ? (string) MW_CRON_CLI : 'php ' . MW_ROOT . '/cron.php';
        return [
            ['Server und Datenbank', true, 'läuft'],
            ['Anmeldung über das SSO', true, 'verbunden'],
            ['Cron alle 5 Minuten', $cli > time() - 900, $cli ? 'zuletzt ' . View::ago($cli) : 'Noch nie gelaufen. Beim Hoster als Cronjob eintragen: ' . $cmd],
            ['Minuten-Timer (optional)', $web > time() - 300, $web ? 'zuletzt ' . View::ago($web) : 'Für genauere Zeiten: cron-job.org jede Minute auf die Adresse unten'],
            ['Push an die Android-App', Fcm::enabled(), Fcm::enabled() ? 'Firebase aktiv' : 'Firebase-Schlüssel unten hochladen – bis dahin kommt alles über ntfy'],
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
                return 'Konnte nicht verschickt werden. Details unter System › Protokoll.';
            case 'notify_ok':
                Kv::set('notify_ok_' . $me['id'], (string) time());
                return 'Super, dein Handy ist eingerichtet.';
            case 'pair_me':
                self::back('/handy?pair=' . Auth::createPairCode($me['id']) . '&self=1#code');
        }
        if ($do === 'fcm' && $me['is_admin']) {
            $err = Fcm::saveAccount((string) ($_POST['json'] ?? ''));
            return $err ?? 'Firebase-Schlüssel gespeichert. Push an die Android-App ist aktiv.';
        }
        $id = (string) ($_POST['id'] ?? '');
        if ($do === 'unpair') {
            $owner = Db::value('SELECT member_id FROM {devices} WHERE id = ?', [$id]);
            if ($owner !== null && ($me['is_admin'] || $owner === $me['id'])) Db::run('DELETE FROM {devices} WHERE id = ?', [$id]);
            return 'Handy entkoppelt.';
        }
        if (!$me['is_admin']) return null;
        switch ($do) {
            case 'add_mama':
                $m = Members::create(['name' => $_POST['name'] ?? 'Mama', 'phone' => $_POST['phone'] ?? '', 'role' => 'mama']);
                self::back('/familie?pair=' . Auth::createPairCode($m['id']) . '&for=' . $m['id'] . '#code');
            case 'pair':
                if (Members::get($id)) self::back('/familie?pair=' . Auth::createPairCode($id) . '&for=' . $id . '#code');
                return null;
            case 'edit':
                Members::update($id, ['phone' => $_POST['phone'] ?? '', 'name' => $_POST['name'] ?? '']);
                return 'Gespeichert.';
            case 'admin':
                if ($id !== $me['id']) Db::run('UPDATE {members} SET is_admin = 1 - is_admin WHERE id = ?', [$id]);
                return 'Geändert.';
            case 'delete':
                if ($id !== $me['id']) Members::delete($id);
                return 'Entfernt.';
        }
        return null;
    }

    private static function back(string $to): never
    {
        header('Location: ' . Config::appUrl() . $to, true, 303);
        exit;
    }
}
