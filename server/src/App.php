<?php
declare(strict_types=1);

namespace MomWatch;

final class App
{
    public static function run(): void
    {
        self::securityHeaders();

        $method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
        $path = self::path();
        if (Paths::weiche() && PHP_SAPI !== 'cli' && ($w = Paths::weicheUrl()) !== null) Paths::rememberUrl($w);

        // Webspace zeigt auf den Code-Ordner statt auf public/: Dateien aus public/ selbst ausliefern.
        if (self::servePublic($path)) return;

        try {
            // Für Monitoring und die Weiche: auch vor der Einrichtung erreichbar (meldet dann nur eine Warnung)
            if ($path === '/health') {
                require_once MW_ROOT . '/health.php';
                $h = \Health::check(false, false);
                // Von außen (Monitoring, Live-Test): ohne Konfiguration nicht „ok“. Die Weiche selbst ruft Health::check direkt auf.
                if (!Config::loaded()) { $h['ok'] = false; $h['errors'][] = 'Noch nicht eingerichtet: ' . basename(Paths::envFile()) . ' fehlt.'; }
                View::json((Config::loaded() ? [] : ['errors' => $h['errors']]) + ['ok' => $h['ok'], 'version' => $h['version'], 'configured' => Config::loaded(), 'outbound' => $h['outbound'] ?? null], $h['ok'] ? 200 : 503);
                return;
            }
            if (!Config::loaded()) {
                Setup::handlePath($method, $path);
                return;
            }
            self::autoMigrate();

            // Für die Webseite (eigenes Paket): Texte, App-Link, Version
            if ($path === '/api/site' && $method === 'GET') {
                header('Cache-Control: public, max-age=60');
                View::json(Site::publicJson());
                return;
            }
            // Einstieg von der Webseite: anmelden und zur Übersicht
            if ($path === '/anmelden') {
                Auth::webMember();
                header('Location: ' . Config::appUrl() . '/', true, 303);
                return;
            }

            // /start gehört der Webseite (Weiche-Bereich „Webseite“). Kommt die Anfrage trotzdem hier an (ältere Weiche
            // oder älteres Profil), zur Webseite unter ihrem eigenen Pfad (/web, bei T/Q /web/t) – sonst zur Übersicht.
            if ($path === '/start') {
                header('Location: ' . (self::websiteUrl() ?? Config::appUrl() . '/'), true, 302);
                return;
            }
            // Suchmaschinen: nur die öffentlichen Seiten (Webseite an der Wurzel und unter /web), nicht die App.
            // Neuere Weiche-Profile geben /robots.txt und /sitemap.xml direkt der Webseite; das hier ist der Rückfall.
            if ($path === '/robots.txt' || $path === '/sitemap.xml') {
                $web = self::websiteUrl();
                if ($path === '/sitemap.xml') {
                    if (!$web) { http_response_code(404); return; }
                    header('Location: ' . $web . 'sitemap.xml', true, 301);
                    return;
                }
                $b = rtrim((string) parse_url(Config::appUrl(), PHP_URL_PATH), '/');
                header('Content-Type: text/plain; charset=utf-8');
                echo "User-agent: *\n"
                    . ($web ? "Allow: $b/$\nAllow: $b/start\nAllow: $b/impressum\nAllow: $b/datenschutz\nAllow: " . (string) parse_url($web, PHP_URL_PATH) . "\n" : '')
                    . "Disallow: $b/\n"
                    . ($web ? "\nSitemap: " . $web . "sitemap.xml\n" : '');
                return;
            }
            if ($path === '/app') {
                View::page('app', ['title' => 'Mom Watch', 'apk' => self::apkFile() !== null]);
                return;
            }
            // Web-Timer: /cron?key=… oder /cron/… (der zweite läuft hinter der Weiche auch im Wartungsmodus und auf T/Q)
            if ($path === '/cron' || str_starts_with($path, '/cron/')) {
                $key = Config::get('CRON_KEY');
                $given = $path === '/cron' ? (string) ($_GET['key'] ?? '') : substr($path, 6);
                if ($key === '' || !hash_equals($key, $given)) { View::json(['error' => 'forbidden'], 403); return; }
                $n = Checkins::tick();
                Checkins::markCron('web');
                Chat::sealLegacy();
                AppRelease::maybeCheck();
                View::json(['ok' => true, 'changed' => $n]);
                return;
            }
            // Fokus Mode im Browser: große Knöpfe, verbunden per Kopplungs-Code (ohne SSO)
            if (($path === '/einfach' || str_starts_with($path, '/einfach/')) && $path !== '/einfach/konto') {
                Simple::handle($method, $path);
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
            // Anmelden aus der App: nach dem SSO ist die App verbunden, auch ohne Netzwerk. Optional mit Einladungs-Link.
            if (preg_match('#^/app-login/([a-f0-9]{32,64})$#', $path, $m)) {
                Auth::approveAppLogin($m[1], $me);
                $inv = (string) preg_replace('/[^A-Za-z0-9_-]/', '', (string) ($_GET['invite'] ?? ''));
                if ($inv !== '' && ($i = Networks::inviteInfo($inv))) Networks::remember($i, $me);
                View::page('message', ['title' => 'Angemeldet', 'me' => $me,
                    'text' => 'Angemeldet als ' . $me['name'] . '. Du kannst dieses Fenster schließen und zur Mom-Watch-App zurückgehen, sie ist jetzt verbunden.']);
                return;
            }
            if ($path === '/einfach/konto') {
                Simple::linkAccount($me);
                return;
            }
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

    private static function securityHeaders(): void
    {
        header('X-Content-Type-Options: nosniff');
        header('Referrer-Policy: same-origin');
        header('X-Frame-Options: DENY');
        header("Content-Security-Policy: frame-ancestors 'none'; base-uri 'self'; form-action 'self' https:; object-src 'none'");
        header('Cross-Origin-Opener-Policy: same-origin');
        $https = ($_SERVER['HTTPS'] ?? '') === 'on' || ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https';
        if ($https) header('Strict-Transport-Security: max-age=31536000');
        header_remove('X-Powered-By');
    }

    /**
     * Die Android-App, die der Server anbietet: die neueste von GitHub geholte (AppRelease) oder die im Server-Paket
     * mitgelieferte (public/mom-watch.apk + mom-watch.json von CI), je nachdem welche den höheren Build hat.
     * @return array{file:string, build:int, release:string, sha256:?string}|null
     */
    public static function apk(): ?array
    {
        $best = null;
        $f = MW_ROOT . '/public/mom-watch.apk';
        $j = is_file($f) ? json_decode((string) @file_get_contents(MW_ROOT . '/public/mom-watch.json'), true) : null;
        if (is_file($f)) $best = ['file' => $f, 'build' => is_array($j) ? (int) ($j['build'] ?? 0) : 0, 'release' => is_array($j) ? (string) ($j['release'] ?? '') : '', 'sha256' => is_array($j) ? (string) ($j['sha256'] ?? '') : ''];
        $gh = AppRelease::latest();
        if ($gh && (!$best || $gh['build'] > $best['build'])) $best = $gh;
        if (!$best) return null;
        $best['release'] = preg_replace('/[^0-9A-Za-z.+-]/', '', $best['release']);
        $best['sha256'] = preg_match('/^[a-f0-9]{64}$/', (string) $best['sha256']) ? $best['sha256'] : null;
        return $best;
    }

    /** Infos zur angebotenen APK: build, sha256. Für das Update aus der App. */
    public static function apkInfo(): ?array
    {
        $a = self::apk();
        if (!$a || $a['build'] <= 0) return null;
        return ['build' => $a['build'], 'release' => $a['release'], 'sha256' => $a['sha256'], 'size' => (int) filesize($a['file']),
            'url' => self::staticApkUrl($a) ?? Config::appUrl() . '/mom-watch.apk'];
    }

    /**
     * Die APK zusätzlich als echte Datei neben der Weiche (Ordner dl/), damit der Webserver sie direkt ausliefert –
     * ohne PHP. Über PHP brach der ~40-MB-Download auf langsamen Handys beim Hoster ab („Connection reset by peer“),
     * und ältere Apps (vor 0.13.1) können einen Download nicht fortsetzen. Nur wenn ein Probe-Abruf von außen klappt,
     * sonst bleibt es beim Weg über PHP.
     */
    private static function staticApkUrl(array $a): ?string
    {
        if (PHP_SAPI === 'cli' || !class_exists('Weiche', false) || empty($a['sha256'])) return null;
        $sso = Paths::weicheConst('SSO_URL');
        $ctl = Paths::weicheConst('CONTROL_URL');
        if (!$sso || !$ctl || !preg_match('#^(https?://[^/]+)#', $sso, $o) || ($i = strpos($ctl, '/control')) === false) return null;
        $root = str_starts_with($ctl, 'http') ? substr($ctl, 0, $i) : $o[1] . substr($ctl, 0, $i);
        $name = 'mom-watch-' . (int) $a['build'] . '-' . substr((string) $a['sha256'], 0, 12) . '.apk';
        $url = $root . '/dl/' . $name;
        $dir = \Weiche::base() . '/dl';
        $state = Paths::data('apk-static.json');
        $st = json_decode((string) @file_get_contents($state), true);
        if (is_array($st) && ($st['name'] ?? '') === $name && ($st['url'] ?? '') === $url) {
            if (!empty($st['ok']) && is_file($dir . '/' . $name)) return $url;
            if (empty($st['ok']) && time() - (int) ($st['at'] ?? 0) < 3600) return null;   // höchstens stündlich neu probieren
        }
        $ok = self::placeStaticApk($a['file'], $dir, $name) && self::probeApk($url, (int) filesize($a['file']));
        if (Paths::ensureDataDir()) @file_put_contents($state, json_encode(['name' => $name, 'url' => $url, 'ok' => $ok, 'at' => time()]), LOCK_EX);
        return $ok ? $url : null;
    }

    private static function placeStaticApk(string $src, string $dir, string $name): bool
    {
        if (!is_dir($dir) && !@mkdir($dir, 0755, true)) return false;
        $ht = "# Mom Watch: App zum Herunterladen, vom Webserver direkt ausgeliefert (ohne PHP)\n"
            . "Options -Indexes\n"
            . "AddType application/vnd.android.package-archive .apk\n"
            . "<FilesMatch \"\\.(?!apk$)[^.]*$\">\n  Require all denied\n</FilesMatch>\n"
            . "<IfModule mod_headers.c>\n  Header set Content-Disposition \"attachment; filename=mom-watch.apk\"\n  Header set Cache-Control \"public, max-age=31536000, immutable\"\n</IfModule>\n"
            . "<IfModule mod_deflate.c>\n  SetEnv no-gzip 1\n</IfModule>\n";
        if (@file_get_contents($dir . '/.htaccess') !== $ht) @file_put_contents($dir . '/.htaccess', $ht);
        $dst = $dir . '/' . $name;
        if (!is_file($dst) || filesize($dst) !== filesize($src)) {
            $tmp = $dst . '.part';
            if (!@copy($src, $tmp) || !@rename($tmp, $dst)) { @unlink($tmp); return false; }
            @chmod($dst, 0644);
        }
        // Ältere Fassungen aufräumen (die letzten 3 bleiben: T, Q und Prod können verschiedene anbieten)
        $all = glob($dir . '/mom-watch-*.apk') ?: [];
        usort($all, static fn($x, $y) => filemtime($y) <=> filemtime($x));
        foreach (array_slice($all, 3) as $old) if ($old !== $dst) @unlink($old);
        return true;
    }

    /** Liefert der Webserver die Datei wirklich aus (richtige Größe, ZIP-Anfang „PK“)? */
    private static function probeApk(string $url, int $size): bool
    {
        if (!function_exists('curl_init')) return false;
        $ch = curl_init($url);
        curl_setopt_array($ch, [CURLOPT_RETURNTRANSFER => true, CURLOPT_HEADER => true, CURLOPT_RANGE => '0-1', CURLOPT_TIMEOUT => 8,
            CURLOPT_CONNECTTIMEOUT => 4, CURLOPT_FOLLOWLOCATION => false, CURLOPT_USERAGENT => 'MomWatch-Server']);
        $r = (string) curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
        $hs = (int) curl_getinfo($ch, CURLINFO_HEADER_SIZE);
        curl_close($ch);
        $body = substr($r, $hs);
        if ($code === 206) return str_starts_with($body, 'PK') && preg_match('#content-range:\s*bytes 0-1/' . $size . '\b#i', $r) === 1;
        return $code === 200 && str_starts_with($body, 'PK');
    }

    public static function apkFile(): ?string
    {
        return self::apk()['file'] ?? null;
    }

    /** Adresse der Webseite in derselben Weiche (Bereich „web“), oder null. */
    public static function websiteUrl(): ?string
    {
        if (!class_exists('Weiche', false) || !in_array('web', \Weiche::areaNames(), true)) return null;
        $mount = \Weiche::areaMount('web');
        $u = Config::appUrl();
        return (preg_match('#^(.*?)(/_?(?:prod|q|t))$#', $u, $m) ? $m[1] . $mount . $m[2] : $u . $mount) . '/';
    }

    private static function servePublic(string $path): bool
    {
        if ($path === '/sso.php') {
            require MW_ROOT . '/public/sso.php';
            return true;
        }
        if (!preg_match('#^/(assets/(leaflet/(images/)?)?[a-z0-9_-][a-z0-9._-]*|manifest\.webmanifest|sw\.js|mom-watch\.apk)$#', $path) || str_contains($path, '..')) return false;
        $file = $path === '/mom-watch.apk' ? (string) self::apkFile() : MW_ROOT . '/public' . $path;
        if (!is_file($file)) return false;
        $types = ['css' => 'text/css; charset=utf-8', 'js' => 'application/javascript; charset=utf-8', 'js' => 'application/javascript', 'svg' => 'image/svg+xml', 'png' => 'image/png',
            'webmanifest' => 'application/manifest+json', 'apk' => 'application/vnd.android.package-archive'];
        if ($path === '/mom-watch.apk') { self::sendLarge($file, $types['apk']); return true; }
        // Service Worker der Web-App: immer frisch holen, sonst hängt ein iPhone tagelang an einer alten Fassung
        if ($path === '/sw.js') header('Cache-Control: no-cache');
        header('Content-Type: ' . ($types[pathinfo($file, PATHINFO_EXTENSION)] ?? 'application/octet-stream'));
        header('Content-Length: ' . filesize($file));
        readfile($file);
        return true;
    }

    /**
     * Große Datei (die APK, ~40 MB) robust ausliefern: ohne Zeitlimit, ohne Puffer und Komprimierung (sonst bricht
     * der Download am Handy mit „Connection reset“ ab) und mit Range, damit ein abgebrochener Download weiterlaufen kann.
     */
    private static function sendLarge(string $file, string $type): void
    {
        @set_time_limit(0);
        @ignore_user_abort(false);
        @ini_set('zlib.output_compression', 'Off');
        if (function_exists('apache_setenv')) @apache_setenv('no-gzip', '1');
        while (ob_get_level() > 0) @ob_end_clean();
        $size = (int) filesize($file);
        $from = 0; $to = $size - 1;
        header('Accept-Ranges: bytes');
        header('Content-Type: ' . $type);
        header('Content-Encoding: identity');
        header('Cache-Control: no-transform, max-age=300');
        header('Content-Disposition: attachment; filename="mom-watch.apk"');
        header('ETag: "' . md5($size . '-' . filemtime($file)) . '"');
        if (preg_match('/^bytes=(\d*)-(\d*)$/', (string) ($_SERVER['HTTP_RANGE'] ?? ''), $m) && ($m[1] !== '' || $m[2] !== '')) {
            if ($m[1] === '') { $from = max(0, $size - (int) $m[2]); }
            else { $from = (int) $m[1]; if ($m[2] !== '') $to = min($to, (int) $m[2]); }
            if ($from > $to || $from >= $size) { http_response_code(416); header("Content-Range: bytes */$size"); return; }
            http_response_code(206);
            header("Content-Range: bytes $from-$to/$size");
        }
        header('Content-Length: ' . ($to - $from + 1));
        if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'HEAD') return;
        $fh = fopen($file, 'rb');
        if (!$fh) return;
        fseek($fh, $from);
        $left = $to - $from + 1;
        while ($left > 0 && !feof($fh) && !connection_aborted()) {
            $chunk = fread($fh, (int) min(262144, $left));
            if ($chunk === false || $chunk === '') break;
            echo $chunk;
            $left -= strlen($chunk);
            flush();
        }
        fclose($fh);
    }

    public static function path(): string
    {
        $uri = (string) parse_url((string) ($_SERVER['REQUEST_URI'] ?? '/'), PHP_URL_PATH);
        $base = Paths::base() ?? (string) parse_url(Config::appUrl(), PHP_URL_PATH);
        $base = rtrim($base, '/');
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
        // Täglicher Check-in: „Ich kümmere mich“ (Termin statt Unterwegs-Meldung)
        if ($a && $member && $a[2] === 'dcare') {
            $slot = Db::one('SELECT s.*, m.name FROM {daily_slots} s JOIN {members} m ON m.id = s.member_id WHERE s.id = ?', [$a[1]]);
            if (!$slot) { View::page('message', ['title' => 'Link abgelaufen', 'text' => 'Bitte die App öffnen.'], 410); return; }
            if ($method !== 'POST') {
                View::page('message', ['title' => 'Ich kümmere mich', 'text' => 'Um ' . $slot['name'] . '? Bitte in der App oder auf der Seite „Täglicher Check-in“ bestätigen.', 'link' => Config::appUrl() . '/taeglich']);
                return;
            }
            $err = Daily::care($member, $slot['id']);
            if (str_contains((string) ($_SERVER['HTTP_ACCEPT'] ?? ''), 'text/html')) {
                View::page('message', ['title' => $err ? 'Hat nicht geklappt' : '✓ Ich kümmere mich', 'text' => $err ?? 'Danke, die anderen wissen Bescheid.', 'link' => Config::appUrl() . '/taeglich']);
            } else {
                View::json(['ok' => $err === null]);
            }
            return;
        }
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
