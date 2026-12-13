<?php
declare(strict_types=1);

namespace MomWatchWeb;

/** Die ganze Webseite: Adressen, Inhalte vom Server, Seiten, Sicherheits-Header. */
final class Site
{
    private const DEFAULTS = [
        'badge' => 'Für Familie und Freunde · kostenlos',
        'title1' => 'Kurz Bescheid sagen.',
        'title2' => 'Wir passen auf dich auf.',
        'lead' => 'Mom Watch ist die einfache Check-in-App für unterwegs. Du sagst, wohin du gehst und bis wann du zurück bist. Meldest du dich nicht, bekommt dein Netzwerk einen Alarm.',
        'contact' => '', 'impressum' => '', 'privacy' => '',
        'badge_en' => '', 'title1_en' => '', 'title2_en' => '', 'lead_en' => '', 'privacy_en' => '',
        'donate_url' => '', 'donate_text' => '',
    ];
    private const CACHE_SECONDS = 300;

    public static function run(): void
    {
        self::headers();
        header('Vary: Accept-Language, Cookie');
        $path = self::path();
        $method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
        if (self::serveAsset($path)) return;
        if ($path === '/health') {
            require_once MWW_ROOT . '/health.php';
            $h = \Health::check(false, false);
            self::json(['ok' => $h['ok'], 'version' => $h['version'], 'release' => $h['release'], 'backend' => $h['backend']], $h['ok'] ? 200 : 503);
            return;
        }
        if ($method !== 'GET' && $method !== 'HEAD') { self::json(['error' => 'Nur Lesen'], 405); return; }
        $d = self::content();
        $s = $d['site'];
        switch ($path) {
            case '/':
            case '/start':
                self::page('home', ['d' => $d, 's' => $s, 'title' => self::t('Mom Watch – kostenlose Check-in- und Sicherheits-App für Familie und Freunde')]);
                return;
            case '/impressum':
                self::page('legal', ['d' => $d, 's' => $s, 'title' => self::t('Impressum') . ' · Mom Watch', 'body' => $s['impressum'] !== '' ? $s['impressum'] : null], $s['impressum'] !== '' ? 200 : 404);
                return;
            case '/datenschutz':
                self::page('privacy', ['d' => $d, 's' => $s, 'title' => self::t('Datenschutz') . ' · Mom Watch']);
                return;
            case '/robots.txt':
                header('Content-Type: text/plain; charset=utf-8');
                echo "User-agent: *\nAllow: /\n\nSitemap: " . self::abs('/sitemap.xml') . "\n";
                return;
            case '/sitemap.xml':
                // Für Google & Co.: die öffentlichen Seiten, je mit deutscher und englischer Fassung
                header('Content-Type: application/xml; charset=utf-8');
                header('Cache-Control: public, max-age=3600');
                echo self::sitemap($s);
                return;
            case '/anmelden':
                header('Location: ' . $d['backend'] . '/anmelden', true, 302);
                return;
        }
        self::page('legal', ['d' => $d, 's' => $s, 'title' => self::t('Nicht gefunden') . ' · Mom Watch', 'body' => null, 'missing' => true], 404);
    }

    // ───────────── Sprache ─────────────

    private static ?string $lang = null;

    /** 'de' oder 'en': ?lang= (merkt sich ein Cookie), sonst Cookie, sonst Browser-Sprache. Standard Deutsch. */
    public static function lang(): string
    {
        if (self::$lang !== null) return self::$lang;
        $q = (string) ($_GET['lang'] ?? '');
        if ($q === 'de' || $q === 'en') {
            if (!headers_sent()) setcookie('mww_lang', $q, ['expires' => time() + 31536000, 'path' => '/', 'secure' => str_starts_with(self::origin(), 'https://'), 'httponly' => true, 'samesite' => 'Lax']);
            return self::$lang = $q;
        }
        $c = (string) ($_COOKIE['mww_lang'] ?? '');
        if ($c === 'de' || $c === 'en') return self::$lang = $c;
        $al = strtolower((string) ($_SERVER['HTTP_ACCEPT_LANGUAGE'] ?? ''));
        return self::$lang = preg_match('/^\s*en\b/', $al) ? 'en' : 'de';
    }

    /** Deutscher Text → Text in der gewählten Sprache. */
    public static function t(string $de): string
    {
        static $en = null;
        if (self::lang() === 'de') return $de;
        $en ??= require MWW_ROOT . '/lang/en.php';
        return $en[$de] ?? $de;
    }

    /** Text aus den Einstellungen des Servers: englische Fassung (<key>_en), sonst Übersetzung des Standardtexts. */
    public static function setting(array $s, string $key): string
    {
        if (self::lang() === 'en') {
            $v = trim((string) ($s[$key . '_en'] ?? ''));
            if ($v !== '') return $v;
            if (($s[$key] ?? '') === (self::DEFAULTS[$key] ?? null)) return self::t(self::DEFAULTS[$key]);
        }
        return (string) ($s[$key] ?? '');
    }

    // ───────────── Adressen ─────────────

    /** Pfad der Webseite auf dieser Domain: hinter der Weiche z. B. /web oder /web/t, sonst der Ordner der index.php. */
    public static function base(): string
    {
        if (defined('MWW_BASE')) return rtrim((string) MWW_BASE, '/');
        return rtrim(str_replace('\\', '/', dirname((string) ($_SERVER['SCRIPT_NAME'] ?? '/index.php'))), '/.');
    }

    public static function path(): string
    {
        $uri = (string) parse_url((string) ($_SERVER['REQUEST_URI'] ?? '/'), PHP_URL_PATH);
        $b = self::base();
        if ($b !== '' && str_starts_with($uri, $b)) $uri = substr($uri, strlen($b));
        $uri = '/' . trim($uri, '/');
        return $uri === '/index.php' ? '/' : $uri;
    }

    public static function origin(): string
    {
        $https = (!empty($_SERVER['HTTPS']) && strtolower((string) $_SERVER['HTTPS']) !== 'off') || strtolower((string) ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '')) === 'https';
        $host = strtolower((string) ($_SERVER['HTTP_HOST'] ?? 'localhost'));
        if (!preg_match('/^[a-z0-9.\-]+(:\d+)?$/', $host)) $host = 'localhost';
        return ($https ? 'https' : 'http') . '://' . $host;
    }

    public static function url(string $p): string { return self::e(self::base() . $p); }

    /**
     * Volle Adresse einer Seite, so wie Suchmaschinen sie sehen sollen (kanonisch): läuft die Webseite auch an der
     * Wurzel der Server-Domain, ohne /web; Startseite immer „/“ (nicht /start). Nicht escaped.
     */
    public static function abs(string $p): string
    {
        $root = defined('MWW_ASSET_BASE') && rtrim((string) MWW_ASSET_BASE, '/') !== self::base();
        $p = $p === '/start' ? '/' : $p;
        return self::origin() . ($root ? '' : self::base()) . $p;
    }

    /** Aktuelle Seite (kanonisch) – ohne ?lang=. */
    public static function canonical(): string
    {
        return self::abs(self::path());
    }

    private static function sitemap(array $s): string
    {
        $pages = ['/' => '1.0', '/datenschutz' => '0.3'];
        if (trim((string) ($s['impressum'] ?? '')) !== '') $pages['/impressum'] = '0.3';
        $x = '<?xml version="1.0" encoding="UTF-8"?>' . "\n"
            . '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">' . "\n";
        foreach ($pages as $p => $prio) {
            $u = self::abs($p);
            foreach (['' => $u, '?lang=en' => $u . '?lang=en'] as $loc) {
                $x .= '  <url><loc>' . self::e($loc) . '</loc><priority>' . $prio . '</priority>'
                    . '<xhtml:link rel="alternate" hreflang="de" href="' . self::e($u) . '"/>'
                    . '<xhtml:link rel="alternate" hreflang="en" href="' . self::e($u . '?lang=en') . '"/>'
                    . '<xhtml:link rel="alternate" hreflang="x-default" href="' . self::e($u) . '"/></url>' . "\n";
            }
        }
        return $x . '</urlset>' . "\n";
    }

    /** Link zur Startseite. Läuft die Seite an der Wurzel des Servers, zeigt '/' Angemeldeten den Server – dann /start. */
    public static function home(string $anchor = ''): string
    {
        $atRoot = defined('MWW_ASSET_BASE') && rtrim((string) MWW_ASSET_BASE, '/') !== self::base();
        return self::url(($atRoot ? '/start' : '/') . $anchor);
    }

    /** Dateien (CSS, Bilder): hinter der Weiche ggf. unter /web, auch wenn die Seite selbst an der Wurzel läuft. */
    public static function asset(string $p): string
    {
        $b = defined('MWW_ASSET_BASE') ? rtrim((string) MWW_ASSET_BASE, '/') : self::base();
        return self::e($b . '/assets' . $p);
    }

    public static function channel(): string { return defined('MWW_CHANNEL') ? (string) MWW_CHANNEL : 'prod'; }

    /**
     * Adresse des Servers: BACKEND_URL aus der Konfiguration (env/<kanal>.env, sonst env/prod.env des Bereichs) –
     * ohne Eintrag derselbe Webspace: Wurzel der Weiche, auf T/Q mit /t bzw. /q.
     */
    public static function backend(): string
    {
        $u = self::env('BACKEND_URL');
        if ($u !== '' && preg_match('#^https?://[^\s"<>]+$#', $u)) return rtrim($u, '/');
        $root = '';
        if (defined('MWW_CONTROL_URL')) $root = (string) preg_replace('#/control(/.*)?$#', '', (string) MWW_CONTROL_URL);
        return self::origin() . $root . (self::channel() !== 'prod' ? '/' . self::channel() : '');
    }

    public static function env(string $key): string
    {
        $files = [];
        if (defined('MWW_ENV_FILE')) { $files[] = (string) MWW_ENV_FILE; $files[] = dirname((string) MWW_ENV_FILE) . '/prod.env'; }
        $files[] = MWW_ROOT . '/.env';
        foreach ($files as $f) {
            if (!is_file($f)) continue;
            foreach (file($f, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) ?: [] as $line) {
                if (!preg_match('/^\s*' . preg_quote($key, '/') . '\s*=\s*(.*)$/', $line, $m)) continue;
                $v = trim($m[1]);
                if (strlen($v) >= 2 && ($v[0] === '"' || $v[0] === "'") && $v[-1] === $v[0]) $v = substr($v, 1, -1);
                return $v;
            }
        }
        return '';
    }

    // ───────────── Inhalte vom Server ─────────────

    public static function storage(): string
    {
        $d = defined('MWW_STORAGE') ? (string) MWW_STORAGE : MWW_ROOT . '/data';
        if (!is_dir($d)) @mkdir($d, 0775, true);
        return $d;
    }

    /** @return array{site: array, backend: string, apk: ?array, server: ?array, live: bool} */
    public static function content(bool $fresh = false): array
    {
        $backend = self::backend();
        $f = self::storage() . '/site-cache.json';
        $c = is_file($f) ? json_decode((string) file_get_contents($f), true) : null;
        $valid = is_array($c) && ($c['from'] ?? '') === $backend;
        if (!$fresh && $valid && ($c['at'] ?? 0) > time() - self::CACHE_SECONDS) return self::shape($c['data'], $backend, true);
        $data = self::fetch($backend . '/api/site');
        if ($data !== null) {
            @file_put_contents($f, json_encode(['at' => time(), 'from' => $backend, 'data' => $data], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES), LOCK_EX);
            return self::shape($data, $backend, true);
        }
        // Server nicht erreichbar: letzter Stand, sonst Standardtexte
        if ($valid) { @touch($f, time() - self::CACHE_SECONDS + 60); return self::shape($c['data'], $backend, true); }
        return self::shape([], $backend, false);
    }

    private static function shape(array $data, string $backend, bool $live): array
    {
        $site = self::DEFAULTS;
        foreach ((array) ($data['site'] ?? []) as $k => $v) if (array_key_exists($k, $site) && is_string($v)) $site[$k] = $v;
        $apk = is_array($data['apk'] ?? null) && preg_match('#^https?://#', (string) ($data['apk']['url'] ?? '')) ? $data['apk'] : null;
        return ['site' => $site, 'backend' => $backend, 'apk' => $apk, 'server' => is_array($data['server'] ?? null) ? $data['server'] : null, 'live' => $live];
    }

    private static function fetch(string $url): ?array
    {
        if (PHP_SAPI === 'cli-server' && getenv('MWW_FAKE_BACKEND')) return json_decode((string) getenv('MWW_FAKE_BACKEND'), true) ?: null;
        if (!function_exists('curl_init')) return null;
        $ch = curl_init($url);
        curl_setopt_array($ch, [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 3, CURLOPT_CONNECTTIMEOUT => 2, CURLOPT_FOLLOWLOCATION => false,
            CURLOPT_HTTPHEADER => ['Accept: application/json'], CURLOPT_USERAGENT => 'MomWatch-Webseite/' . MWW_RELEASE]);
        $body = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
        curl_close($ch);
        if (!is_string($body) || $code !== 200) return null;
        $j = json_decode($body, true);
        return is_array($j) && isset($j['site']) ? $j : null;
    }

    // ───────────── Ausgabe ─────────────

    private static function headers(): void
    {
        header('X-Content-Type-Options: nosniff');
        header('Referrer-Policy: strict-origin-when-cross-origin');
        header('X-Frame-Options: DENY');
        header("Content-Security-Policy: default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; frame-ancestors 'none'; base-uri 'self'; form-action 'self'; object-src 'none'");
        header('Cross-Origin-Opener-Policy: same-origin');
        header('Permissions-Policy: geolocation=(), camera=(), microphone=()');
        if (str_starts_with(self::origin(), 'https://')) header('Strict-Transport-Security: max-age=31536000');
        header_remove('X-Powered-By');
    }

    /** Ohne Weiche: Dateien aus public/assets selbst ausliefern (hinter der Weiche macht das die Weiche). */
    private static function serveAsset(string $path): bool
    {
        if (!preg_match('#^/assets/([a-z0-9._-]+)$#', $path, $m)) return false;
        $f = MWW_ROOT . '/public/assets/' . $m[1];
        if (!is_file($f)) { http_response_code(404); return true; }
        $types = ['css' => 'text/css; charset=utf-8', 'js' => 'application/javascript; charset=utf-8', 'svg' => 'image/svg+xml', 'png' => 'image/png', 'webp' => 'image/webp', 'woff2' => 'font/woff2', 'txt' => 'text/plain; charset=utf-8'];
        header('Content-Type: ' . ($types[pathinfo($f, PATHINFO_EXTENSION)] ?? 'application/octet-stream'));
        header('Cache-Control: public, max-age=86400');
        readfile($f);
        return true;
    }

    public static function page(string $template, array $vars, int $status = 200): void
    {
        http_response_code($status);
        header('Content-Type: text/html; charset=utf-8');
        header('Cache-Control: no-cache');
        extract($vars, EXTR_SKIP);
        ob_start();
        require MWW_ROOT . '/templates/' . $template . '.php';
        $content = ob_get_clean();
        require MWW_ROOT . '/templates/layout.php';
    }

    public static function json(array $d, int $status = 200): void
    {
        http_response_code($status);
        header('Content-Type: application/json; charset=utf-8');
        header('Cache-Control: no-store');
        echo json_encode($d, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    }

    public static function e(?string $s): string { return htmlspecialchars((string) $s, ENT_QUOTES, 'UTF-8'); }

    /** Text mit Leerzeilen als Absätze, einzelne Umbrüche als <br>, Adressen und Links klickbar. */
    public static function paras(string $text): string
    {
        $out = '';
        foreach (preg_split("/\n{2,}/", trim($text)) ?: [] as $p) {
            $h = nl2br(self::e($p), false);
            $h = preg_replace('#\bhttps://[^\s<]+#', '<a href="$0" rel="nofollow">$0</a>', $h) ?? $h;
            $h = preg_replace('/\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b/', '<a href="mailto:$0">$0</a>', $h) ?? $h;
            $out .= '<p>' . $h . '</p>';
        }
        return $out;
    }

    private const ICONS = [
        'home' => '<path d="M3 10.5 12 3l9 7.5"/><path d="M5 9.5V20h14V9.5"/><path d="M10 20v-6h4v6"/>',
        'phone' => '<path d="M22 16.9v3a2 2 0 0 1-2.2 2 19.8 19.8 0 0 1-8.6-3.1 19.5 19.5 0 0 1-6-6A19.8 19.8 0 0 1 2.1 4.2 2 2 0 0 1 4.1 2h3a2 2 0 0 1 2 1.7c.1 1 .4 1.9.7 2.8a2 2 0 0 1-.5 2.1L8 9.9a16 16 0 0 0 6 6l1.3-1.3a2 2 0 0 1 2.1-.4c.9.3 1.8.6 2.8.7a2 2 0 0 1 1.7 2z"/>',
        'smartphone' => '<rect x="6" y="2" width="12" height="20" rx="2.5"/><path d="M11 18h2"/>',
        'users' => '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.9"/><path d="M16 3.1a4 4 0 0 1 0 7.8"/>',
        'sliders' => '<path d="M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3M1 14h6M9 8h6M17 16h6"/>',
        'bell' => '<path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"/><path d="M10.3 21a1.9 1.9 0 0 0 3.4 0"/>',
        'map' => '<path d="M20 10c0 6-8 12-8 12S4 16 4 10a8 8 0 0 1 16 0z"/><circle cx="12" cy="10" r="3"/>',
        'check' => '<path d="M20 6 9 17l-5-5"/>',
        'check-circle' => '<circle cx="12" cy="12" r="10"/><path d="m8 12 3 3 5-6"/>',
        'alert' => '<path d="M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/><path d="M12 9v4M12 17h.01"/>',
        'clock' => '<circle cx="12" cy="12" r="10"/><path d="M12 6v6l4 2"/>',
        'chevron' => '<path d="m9 18 6-6-6-6"/>',
        'download' => '<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><path d="m7 10 5 5 5-5M12 15V3"/>',
        'copy' => '<rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/>',
        'shield' => '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="m9 12 2 2 4-4"/>',
        'heart' => '<path d="M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7z"/>',
        'run' => '<circle cx="13" cy="4" r="2"/><path d="m4 22 4-8 3 3v5"/><path d="M7 11l2-4 4 1 3 3 3 1"/>',
        'plus' => '<path d="M12 5v14M5 12h14"/>',
        'send' => '<path d="m22 2-7 20-4-9-9-4z"/><path d="M22 2 11 13"/>',
        'x' => '<path d="M18 6 6 18M6 6l12 12"/>',
        'share' => '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="m8.6 13.5 6.8 4M15.4 6.5l-6.8 4"/>',
        'apple' => '<path d="M12 7c-1-1.5-2.5-2-4-2-3 0-5 2.5-5 6 0 4.5 3 10 6 10 1 0 2-.6 3-.6s2 .6 3 .6c3 0 6-5.5 6-10 0-3.5-2-6-5-6-1.5 0-3 .5-4 2z"/><path d="M12 7c0-2 1-4 3-5"/>',
        'plus-circle' => '<circle cx="12" cy="12" r="10"/><path d="M12 8v8M8 12h8"/>',
        'link' => '<path d="M10 13a5 5 0 0 0 7.5.5l3-3a5 5 0 0 0-7-7l-1.7 1.7"/><path d="M14 11a5 5 0 0 0-7.5-.5l-3 3a5 5 0 0 0 7 7l1.7-1.7"/>',
        'chart' => '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
        'flag' => '<path d="M4 22V4a1 1 0 0 1 1-1h11l-2 4 2 4H5"/>',
        'stop' => '<circle cx="12" cy="12" r="10"/><path d="m15 9-6 6M9 9l6 6"/>',
        'lock' => '<rect x="4" y="10.5" width="16" height="10.5" rx="2.5"/><path d="M8 10.5V7a4 4 0 0 1 8 0v3.5"/><path d="M12 15v2"/>',
        'server' => '<rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><path d="M7 7.5h.01M7 16.5h.01"/>',
        'eye-off' => '<path d="M3 3l18 18"/><path d="M10.6 5.1A10 10 0 0 1 12 5c6 0 10 7 10 7a17 17 0 0 1-3.2 3.9M6.6 6.6C3.8 8.4 2 12 2 12s4 7 10 7c1.8 0 3.4-.5 4.8-1.3"/><path d="M9.9 9.9a3 3 0 0 0 4.2 4.2"/>',
        'globe' => '<circle cx="12" cy="12" r="10"/><path d="M2 12h20M12 2a15 15 0 0 1 0 20M12 2a15 15 0 0 0 0 20"/>',
        'arrow-right' => '<path d="M5 12h14M13 6l6 6-6 6"/>',
        'sun' => '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
        'chat' => '<path d="M21 12a8 8 0 0 1-11.6 7.1L4 20l1-4.6A8 8 0 1 1 21 12z"/>',
        'pin' => '<path d="M12 22s7-6.2 7-12a7 7 0 0 0-14 0c0 5.8 7 12 7 12z"/><circle cx="12" cy="10" r="2.5"/>',
        'android' => '<path d="M5 16V10a7 7 0 0 1 14 0v6a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2z"/><path d="M8 3l1.5 2.5M16 3l-1.5 2.5M9 10h.01M15 10h.01"/>',
    ];

    public static function icon(string $name, int $size = 20): string
    {
        $p = self::ICONS[$name] ?? self::ICONS['alert'];
        return '<svg class="ic" width="' . $size . '" height="' . $size . '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' . $p . '</svg>';
    }
}
