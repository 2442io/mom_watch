<?php
declare(strict_types=1);

namespace MomWatch;

/** Web-App der Kinder. Alle Formulare sind POST mit CSRF-Token (geprüft in App::run). */
final class Web
{
    public static function handle(string $method, string $path, array $me): void
    {
        if ($method === 'GET' && $path === '/') {
            View::page('home', ['me' => $me, 'open' => Checkins::open(), 'recent' => Checkins::recent(15)]);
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
        if ($path === '/settings') {
            if ($method === 'POST') {
                $do = (string) ($_POST['do'] ?? '');
                $flash = self::settingsAction($do, $me);
                self::back('/settings' . ($flash ? '?ok=' . rawurlencode($flash) : ''));
            }
            $me = Members::get($me['id']);
            View::page('settings', [
                'me' => $me,
                'members' => Members::all(),
                'devices' => Db::all('SELECT d.*, m.name FROM {devices} d JOIN {members} m ON m.id = d.member_id ORDER BY d.created_at'),
                'pairCode' => isset($_GET['pair']) && ($me['is_admin'] || isset($_GET['self'])) ? (string) $_GET['pair'] : null,
                'pairSelf' => isset($_GET['self']),
                'fcm' => Fcm::account()['project_id'] ?? null,
                'ok' => isset($_GET['ok']) ? (string) $_GET['ok'] : null,
                'outbound' => $me['is_admin'] && isset($_GET['probe']) ? Notify::probe() : null,
                'setupStatus' => $me['is_admin'] ? self::status() : [],
                'log' => $me['is_admin'] ? Db::all('SELECT l.*, m.name FROM {notify_log} l LEFT JOIN {members} m ON m.id = l.member_id ORDER BY l.at DESC LIMIT 15') : [],
            ]);
            return;
        }
        View::page('message', ['title' => 'Nicht gefunden', 'text' => '', 'me' => $me], 404);
    }

    /** Einrichtungs-Übersicht für Verwalter: was ist erledigt, was fehlt noch? */
    private static function status(): array
    {
        $cli = (int) (Db::value("SELECT v FROM {kv} WHERE k = 'cron_cli'") ?? 0);
        $web = (int) (Db::value("SELECT v FROM {kv} WHERE k = 'cron_web'") ?? 0);
        $mama = Db::one("SELECT m.id, COUNT(d.id) AS n FROM {members} m LEFT JOIN {devices} d ON d.member_id = m.id WHERE m.role = 'mama' GROUP BY m.id");
        $since = static fn(int $t) => $t ? 'zuletzt ' . View::day($t) : 'noch nie';
        return [
            ['Server und Datenbank', true, ''],
            ['Anmeldung über das SSO', true, ''],
            ['Cron alle 5 Minuten (easyname)', $cli > time() - 900, $since($cli) . ' – Befehl: ' . (defined('MW_CRON_CLI') ? (string) MW_CRON_CLI : 'php ' . MW_ROOT . '/cron.php')],
            ['Minuten-Timer über cron-job.org (optional)', $web > time() - 300, $since($web)],
            ['Push an die Android-App (Firebase-Schlüssel)', Fcm::enabled(), 'unten unter „Push an die Android-App“ hochladen'],
            ['Mama angelegt und Handy gekoppelt', $mama !== null && (int) $mama['n'] > 0, $mama ? 'Code erzeugen und in Mamas App eingeben' : 'unten „Mama hinzufügen“'],
            ['App zum Herunterladen', App::apkFile() !== null, 'APK fehlt in public/ – Server-ZIP aus dem Release verwenden'],
        ];
    }

    private static function settingsAction(string $do, array $me): ?string
    {
        switch ($do) {
            case 'profile':
                Members::update($me['id'], ['phone' => $_POST['phone'] ?? '', 'name' => $_POST['name'] ?? '']);
                return 'Gespeichert.';
            case 'topic':
                Members::newTopic($me['id']);
                return 'Neues ntfy-Thema erstellt. Bitte in der ntfy-App das alte entfernen und das neue abonnieren.';
            case 'test':
                $ok = Notify::send(Members::get($me['id']), ['type' => 'test', 'priority' => 4, 'title' => '🔔 Test von Mom Watch',
                    'body' => 'Wenn du das liest, kommen die Meldungen an.']);
                return $ok ? 'Test-Meldung verschickt.' : 'Test-Meldung konnte nicht verschickt werden (siehe Protokoll).';
            case 'test_alarm':
                $ok = Notify::send(Members::get($me['id']), ['type' => 'test', 'priority' => 5, 'title' => '🚨 Test-ALARM von Mom Watch',
                    'body' => 'So sieht ein Alarm aus. Alles ok, das ist nur ein Test.']);
                return $ok ? 'Test-Alarm verschickt.' : 'Test-Alarm konnte nicht verschickt werden.';
        }
        if ($do === 'pair_me') self::back('/settings?pair=' . Auth::createPairCode($me['id']) . '&self=1');
        if ($do === 'fcm' && $me['is_admin']) {
            $err = Fcm::saveAccount((string) ($_POST['json'] ?? ''));
            return $err ?? 'Firebase-Schlüssel gespeichert. Push an die Android-App ist aktiv.';
        }
        if (!$me['is_admin']) return null;
        $id = (string) ($_POST['id'] ?? '');
        switch ($do) {
            case 'add_mama':
                $m = Members::create(['name' => $_POST['name'] ?? 'Mama', 'phone' => $_POST['phone'] ?? '', 'role' => 'mama']);
                self::back('/settings?pair=' . Auth::createPairCode($m['id']));
            case 'pair':
                if (Members::get($id)) self::back('/settings?pair=' . Auth::createPairCode($id));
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
            case 'unpair':
                Db::run('DELETE FROM {devices} WHERE id = ?', [$id]);
                return 'Gerät entkoppelt.';
        }
        return null;
    }

    private static function back(string $to): never
    {
        header('Location: ' . Config::appUrl() . $to, true, 303);
        exit;
    }
}
