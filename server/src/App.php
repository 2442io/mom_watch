<?php
declare(strict_types=1);

namespace MomWatch;

final class App
{
    public static function run(): void
    {
        header('X-Content-Type-Options: nosniff');
        header('Referrer-Policy: same-origin');
        header('X-MW-Version: ' . MW_RELEASE);

        $method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
        $path = self::path();

        // Webspace zeigt auf den Code-Ordner statt auf public/: Dateien aus public/ selbst ausliefern.
        if (self::servePublic($path)) return;

        try {
            if (!Config::loaded()) {
                View::page('message', ['title' => 'Noch nicht eingerichtet', 'text' =>
                    'Es gibt noch keine Konfiguration (' . basename(Paths::envFile()) . '). Siehe Anleitung im README.']);
                return;
            }
            self::autoMigrate();

            if ($path === '/health') {
                require_once MW_ROOT . '/health.php';
                $h = \Health::check(false, false);
                View::json(['ok' => $h['ok'], 'version' => $h['version'], 'outbound' => $h['outbound'] ?? null], $h['ok'] ? 200 : 503);
                return;
            }
            if ($path === '/cron') {
                $key = Config::get('CRON_KEY');
                if ($key === '' || !hash_equals($key, (string) ($_GET['key'] ?? ''))) { View::json(['error' => 'forbidden'], 403); return; }
                View::json(['ok' => true, 'changed' => Checkins::tick()]);
                return;
            }
            if (str_starts_with($path, '/api/')) {
                Api::handle($method, substr($path, 4));
                return;
            }
            if (preg_match('#^/a/([A-Za-z0-9_.-]+)$#', $path, $m)) {
                self::action($method, $m[1]);
                return;
            }

            // Ab hier: Web-App für die Kinder (Anmeldung über SSO)
            Checkins::maybeTick();
            $me = Auth::webMember();
            if ($method === 'POST' && !Auth::checkCsrf($me)) {
                View::page('message', ['title' => 'Bitte nochmal', 'text' => 'Die Seite war zu alt. Bitte neu laden.', 'me' => $me], 400);
                return;
            }
            Web::handle($method, $path, $me);
        } catch (\Throwable $e) {
            error_log('Mom Watch: ' . $e->getMessage() . ' @ ' . $e->getFile() . ':' . $e->getLine());
            if (str_starts_with($path, '/api/')) { View::json(['error' => 'server'], 500); return; }
            View::page('message', ['title' => 'Fehler', 'text' => 'Da ist etwas schiefgegangen. Bitte später nochmal versuchen.'], 500);
        }
    }

    private static function servePublic(string $path): bool
    {
        if ($path === '/sso.php') {
            require MW_ROOT . '/public/sso.php';
            return true;
        }
        if (!preg_match('#^/(assets/[a-z0-9._-]+|manifest\.webmanifest|mom-watch\.apk)$#', $path)) return false;
        $file = MW_ROOT . '/public' . $path;
        if (!is_file($file)) return false;
        $types = ['css' => 'text/css', 'js' => 'application/javascript', 'svg' => 'image/svg+xml', 'png' => 'image/png',
            'webmanifest' => 'application/manifest+json', 'apk' => 'application/vnd.android.package-archive'];
        header('Content-Type: ' . ($types[pathinfo($file, PATHINFO_EXTENSION)] ?? 'application/octet-stream'));
        header('Content-Length: ' . filesize($file));
        readfile($file);
        return true;
    }

    public static function path(): string
    {
        $uri = (string) parse_url((string) ($_SERVER['REQUEST_URI'] ?? '/'), PHP_URL_PATH);
        $base = rtrim((string) parse_url(Config::appUrl(), PHP_URL_PATH), '/');
        if ($base !== '' && str_starts_with($uri, $base)) $uri = substr($uri, strlen($base));
        $uri = '/' . trim($uri, '/');
        return $uri === '/index.php' ? '/' : $uri;
    }

    /** Ohne Weiche spielt die App ihre Datenbank-Änderungen selbst ein (merkt sich den Stand in data/). */
    private static function autoMigrate(): void
    {
        $stamp = Paths::data('schema.version');
        $want = implode(',', array_map(static fn($f) => basename($f, '.php'), Db::migrationFiles())) . '@' . Db::prefix();
        if (is_file($stamp) && trim((string) file_get_contents($stamp)) === $want) return;
        Db::migrate();
        if (Paths::ensureDataDir()) @file_put_contents($stamp, $want, LOCK_EX);
    }

    /** Knöpfe aus ntfy-Meldungen: POST führt aus, GET zeigt eine Seite mit Knopf (Link-Vorschauen lösen nichts aus). */
    private static function action(string $method, string $token): void
    {
        $a = Auth::verifyAction($token);
        $member = $a ? Members::get($a[0]) : null;
        $c = $a ? Checkins::load($a[1]) : null;
        if (!$a || !$member || !$c) {
            View::page('message', ['title' => 'Link abgelaufen', 'text' => 'Bitte die App öffnen.'], 410);
            return;
        }
        $label = $a[2] === 'care' ? 'Ich kümmere mich' : 'Gesehen';
        if ($method !== 'POST') {
            View::page('action', ['c' => $c, 'label' => $label, 'token' => $token]);
            return;
        }
        if ($a[2] === 'care') Checkins::takeCare($c, $member); else Checkins::ack($c, $member);
        if (str_contains((string) ($_SERVER['HTTP_ACCEPT'] ?? ''), 'text/html')) {
            View::page('message', ['title' => '✓ ' . $label, 'text' => 'Danke, ist eingetragen.', 'link' => Config::appUrl() . '/']);
        } else {
            View::json(['ok' => true]);
        }
    }
}
