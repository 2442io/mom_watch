<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Einrichtungs-Assistent: erscheint nur, solange es keine Konfiguration gibt.
 * Fragt Adresse, Datenbank und SSO ab, prüft alles, schreibt die .env, legt die Tabellen an.
 * Schutz gegen „jemand anderes richtet zuerst ein“ (wie beim SSO): nur Datenbanken beim eigenen Hoster.
 */
final class Setup
{
    /** Formular-Feldnamen ohne Ähnlichkeit zu Konfigurations-Schlüsseln (die Abnahme der Weiche sucht „DB_PASS“ in Seiten). */
    public static function field(string $key): string
    {
        return $key === 'DB_PASS' ? 'dbpw' : strtolower(str_replace('_', '', $key));
    }

    /** Nicht eingerichtet: Assistent nur auf der Startseite, alles andere meldet 503 (nichts sieht nach Funktion aus). */
    public static function handlePath(string $method, string $path): void
    {
        if ($path === '/' || $path === '/setup') { self::handle($method); return; }
        if (str_starts_with($path, '/api/') || str_starts_with($path, '/cron')) { View::json(['error' => 'not_configured'], 503); return; }
        View::page('message', ['title' => 'Noch nicht eingerichtet', 'text' => 'Mom Watch ist hier noch nicht eingerichtet. Die Startseite führt durch die Einrichtung.', 'link' => Config::appUrl() . '/'], 503);
    }

    public static function handle(string $method): void
    {
        $vals = [
            'APP_URL' => self::detectedUrl(),
            'DB_HOST' => 'localhost', 'DB_PORT' => '3306', 'DB_NAME' => '', 'DB_USER' => '', 'DB_PASS' => '', 'DB_PREFIX' => 'mw_',
            'SSO_URL' => 'https://sso.2442.io', 'NTFY_SERVER' => 'https://ntfy.sh',
        ];
        $errors = [];
        $done = null;

        if ($method === 'POST') {
            if (!RateLimit::fileHit('setup', 30, 900)) {
                $errors[] = 'Zu viele Versuche. Bitte in 15 Minuten nochmal.';
            } else {
                foreach ($vals as $k => $_) $vals[$k] = trim((string) ($_POST[self::field($k)] ?? ''));
                $vals['APP_URL'] = rtrim($vals['APP_URL'], '/');
                $vals['SSO_URL'] = rtrim($vals['SSO_URL'], '/');
                $errors = self::validate($vals);
                if (!$errors) {
                    $done = self::install($vals, $errors);
                }
            }
        }
        View::page('setup', ['vals' => $vals, 'errors' => $errors, 'done' => $done, 'checks' => self::checks(),
            'envFile' => Paths::envFile(), 'title' => 'Mom Watch einrichten']);
    }

    public static function detectedUrl(): string
    {
        // Hinter der Weiche: Adresse von Prod vorschlagen (die Datei gilt für alle Kanäle, T/Q kennen ihre Adresse selbst)
        if (($w = Paths::weicheUrl()) !== null) {
            $ch = (string) Paths::channel();
            return $ch !== 'prod' && str_ends_with($w, '/' . $ch) ? substr($w, 0, -strlen($ch) - 1) : $w;
        }
        $host = strtolower((string) ($_SERVER['HTTP_HOST'] ?? 'localhost'));
        if (!preg_match('/^[a-z0-9.\-]+(:\d+)?$/', $host)) $host = 'localhost';
        $https = ($_SERVER['HTTPS'] ?? '') === 'on' || ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https';
        $path = rtrim(str_replace('\\', '/', dirname((string) ($_SERVER['SCRIPT_NAME'] ?? '/'))), '/');
        if (str_ends_with($path, '/public')) $path = substr($path, 0, -7);
        return ($https ? 'https://' : 'http://') . $host . $path;
    }

    /** Server-Voraussetzungen (für die Anzeige oben). */
    public static function checks(): array
    {
        $out = [];
        $out[] = ['PHP ' . PHP_VERSION, PHP_VERSION_ID >= 80100, 'PHP 8.1 oder neuer einstellen'];
        foreach (['pdo_mysql', 'curl', 'openssl', 'mbstring'] as $e) $out[] = ['PHP-Erweiterung ' . $e, extension_loaded($e), 'beim Hoster aktivieren'];
        $out[] = ['Speicherordner beschreibbar', Paths::ensureDataDir(), Paths::dataDir() . ' anlegen und beschreibbar machen'];
        $probe = Notify::probe();
        $out[] = ['Verbindung nach außen (ntfy.sh)', $probe['ok'], 'beim Hoster ausgehende HTTPS-Verbindungen freischalten (' . $probe['detail'] . ')'];
        return $out;
    }

    private static function validate(array $v): array
    {
        $e = [];
        $local = in_array(parse_url($v['APP_URL'], PHP_URL_HOST), ['localhost', '127.0.0.1'], true);
        if (!filter_var($v['APP_URL'], FILTER_VALIDATE_URL) || (!str_starts_with($v['APP_URL'], 'https://') && !$local)) {
            $e[] = 'Adresse muss mit https:// beginnen (SSL-Zertifikat für die Subdomain aktivieren).';
        }
        if ($v['SSO_URL'] !== '' && !str_starts_with($v['SSO_URL'], 'https://')) $e[] = 'SSO-Adresse muss mit https:// beginnen.';
        if (!preg_match('/^[a-z0-9_]{0,20}$/', $v['DB_PREFIX'])) $e[] = 'Tabellen-Präfix: nur a–z, 0–9 und _.';
        if ($v['DB_NAME'] === '' || $v['DB_USER'] === '') $e[] = 'Datenbank-Name und Benutzer fehlen.';
        if (!self::dbHostAllowed($v['DB_HOST'])) $e[] = 'Nur Datenbanken beim eigenen Hoster sind erlaubt (z. B. localhost oder mysqlXX.local).';
        return $e;
    }

    public static function dbHostAllowed(string $host): bool
    {
        $host = strtolower(trim($host));
        if ($host === '') return false;
        if (in_array($host, ['localhost', '127.0.0.1', '::1'], true) || str_ends_with($host, '.local') || !str_contains($host, '.')) return true;
        $ips = filter_var($host, FILTER_VALIDATE_IP) ? [$host] : (@gethostbynamel($host) ?: []);
        if (!$ips) return false;
        foreach ($ips as $ip) {
            if (filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_NO_PRIV_RANGE | FILTER_FLAG_NO_RES_RANGE) !== false) return false;
        }
        return true;
    }

    /** @return array{env: string, written: bool}|null */
    private static function install(array $v, array &$errors): ?array
    {
        foreach (['DB_HOST', 'DB_PORT', 'DB_NAME', 'DB_USER', 'DB_PASS', 'DB_PREFIX'] as $k) Config::set($k, $v[$k]);
        Config::set('DB_DRIVER', 'mysql');
        Db::reset();
        try {
            Db::pdo()->query('SELECT 1');
        } catch (\Throwable $e) {
            $errors[] = 'Datenbank-Verbindung fehlgeschlagen: ' . mb_substr(preg_replace("/'[^']*'@'[^']*'/", "'…'@'…'", $e->getMessage()) ?? '', 0, 200);
            return null;
        }
        try {
            // Gibt es die Tabellen schon (z. B. .env verloren), werden sie einfach weiterverwendet.
            Db::migrate();
        } catch (\Throwable $e) {
            $errors[] = 'Tabellen konnten nicht angelegt werden: ' . mb_substr($e->getMessage(), 0, 200);
            return null;
        }

        $env = [
            '# Mom Watch – erzeugt vom Einrichtungs-Assistenten am ' . date('d.m.Y H:i'),
            '# Nicht weitergeben. Neu einrichten: diese Datei löschen und die Seite neu laden.',
            '',
            'APP_URL=' . self::q($v['APP_URL']),
            '',
            'DB_HOST=' . self::q($v['DB_HOST']),
            'DB_PORT=' . self::q($v['DB_PORT'] ?: '3306'),
            'DB_NAME=' . self::q($v['DB_NAME']),
            'DB_USER=' . self::q($v['DB_USER']),
            'DB_PASS=' . self::q($v['DB_PASS']),
            'DB_PREFIX=' . self::q($v['DB_PREFIX']),
            '',
            '# SSO: Kopplung per Klick auf der Startseite (Zugangsdaten landen in data/sso/)',
            'SSO_URL=' . self::q($v['SSO_URL']),
            '',
            'NTFY_SERVER=' . self::q($v['NTFY_SERVER'] ?: 'https://ntfy.sh'),
            '',
            '# Für den Minuten-Timer über cron-job.org: ' . $v['APP_URL'] . '/cron/<CRON_KEY>',
            'CRON_KEY=' . self::q(bin2hex(random_bytes(16))),
            'APP_SECRET=' . self::q(bin2hex(random_bytes(32))),
            '',
        ];
        $content = implode("\n", $env);
        $file = Paths::envFile();
        $dir = dirname($file);
        if (!is_dir($dir)) @mkdir($dir, 0700, true);
        $written = is_dir($dir) && is_writable($dir) && @file_put_contents($file, $content, LOCK_EX) !== false;
        if ($written) {
            @chmod($file, 0600);
            Paths::ensureDataDir();
        }
        return ['env' => $content, 'written' => $written];
    }

    private static function q(string $s): string
    {
        return '"' . str_replace(["\r", "\n", '"'], ['', '', ''], $s) . '"';
    }
}
