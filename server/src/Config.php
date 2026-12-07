<?php
declare(strict_types=1);

namespace MomWatch;

/** Liest die .env (KEY=VALUE, # Kommentare). Echte Umgebungsvariablen haben Vorrang. */
final class Config
{
    private static array $v = [];
    private static bool $loaded = false;

    public static function load(string $file): void
    {
        self::$v = [];
        self::$loaded = is_file($file);
        if (!self::$loaded) return;
        foreach (file($file, FILE_IGNORE_NEW_LINES) ?: [] as $line) {
            $line = trim($line);
            if ($line === '' || $line[0] === '#' || !str_contains($line, '=')) continue;
            [$k, $val] = explode('=', $line, 2);
            $val = trim($val);
            if (strlen($val) >= 2 && ($val[0] === '"' || $val[0] === "'") && $val[-1] === $val[0]) $val = substr($val, 1, -1);
            self::$v[trim($k)] = $val;
        }
    }

    public static function loaded(): bool { return self::$loaded || getenv('DB_DRIVER') !== false || getenv('DB_NAME') !== false; }

    public static function set(string $key, string $value): void { self::$v[$key] = $value; }

    public static function get(string $key, string $default = ''): string
    {
        $env = getenv($key);
        if ($env !== false && $env !== '') return $env;
        return self::$v[$key] ?? $default;
    }

    public static function int(string $key, int $default): int
    {
        $v = self::get($key);
        return $v === '' ? $default : (int) $v;
    }

    public static function appUrl(): string
    {
        // Hinter der Weiche kennt die Weiche die echte Adresse des Kanals (z. B. …/t); auf der Kommandozeile die gemerkte.
        if (Paths::weiche()) {
            $u = PHP_SAPI === 'cli' ? Paths::rememberedUrl() : Paths::weicheUrl();
            if ($u !== null) return rtrim($u, '/');
        }
        $u = self::get('APP_URL');
        // Noch nicht eingerichtet: Adresse aus der Anfrage (z. B. für die SSO-Kopplung vor dem Assistenten)
        if ($u === '') $u = PHP_SAPI === 'cli' ? 'http://localhost:8080' : Setup::detectedUrl();
        return rtrim($u, '/');
    }

    public static function ntfyServer(): string { return rtrim(self::get('NTFY_SERVER', 'https://ntfy.sh'), '/'); }

    /** Geheimnis für Signaturen (Aktions-Links, CSRF). Aus .env oder einmalig erzeugt in data/secret.key. */
    public static function secret(): string
    {
        $s = self::get('APP_SECRET');
        if (strlen($s) >= 32) return $s;
        $f = Paths::data('secret.key');
        if (is_file($f)) return trim((string) file_get_contents($f));
        Paths::ensureDataDir();
        $s = bin2hex(random_bytes(32));
        @file_put_contents($f, $s, LOCK_EX);
        @chmod($f, 0600);
        return $s;
    }
}
