<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Wo liegen Konfiguration (.env) und Daten (SSO-Kopplung, Schlüssel, Logs)?
 *
 *  - Hinter der Weiche: Kanal-Konstanten (siehe weicheConst), Daten gehören dem Kanal, nicht der Version.
 *  - Versionsordner (…/momwatch/v3/): gemeinsamer Ordner …/momwatch/data/ für alle Versionen.
 *  - Einzelner Ordner: data/ in diesem Ordner.
 * Updates überschreiben data/ nie (die ZIP enthält kein data/).
 */
final class Paths
{
    /** Konstanten, die eine Weiche setzen kann (erste vollständige Gruppe gewinnt). */
    private const WEICHE_PREFIXES = ['MW_', 'APP_', 'WEICHE_', 'SSO_'];

    private static function weicheConst(string $name): ?string
    {
        foreach (self::WEICHE_PREFIXES as $p) {
            if (defined($p . 'CHANNEL') && defined($p . 'STORAGE') && defined($p . 'ENV_FILE')) {
                return defined($p . $name) ? (string) constant($p . $name) : null;
            }
        }
        return null;
    }

    public static function weiche(): bool { return self::weicheConst('CHANNEL') !== null; }

    /** 'prod', 'q', 't' hinter der Weiche, sonst null. */
    public static function channel(): ?string { return self::weicheConst('CHANNEL'); }

    public static function versioned(): bool
    {
        return !self::weiche() && preg_match('/^v\d+$/', basename(MW_ROOT)) === 1 && !is_file(MW_ROOT . '/data/.env');
    }

    public static function dataDir(): string
    {
        $override = getenv('MW_DATA_DIR');
        if ($override) return rtrim($override, '/');
        if (self::weiche()) return rtrim((string) self::weicheConst('STORAGE'), '/');
        if (self::versioned()) return dirname(MW_ROOT) . '/data';
        return MW_ROOT . '/data';
    }

    public static function envFile(): string
    {
        $override = getenv('MW_ENV_FILE');
        if ($override) return $override;
        if (self::weiche()) {
            // Wie beim SSO: T und Q ohne eigene Datei nutzen env/prod.env mit (eigene Tabellen t_mw_/q_mw_ kommen automatisch).
            // Der Einrichtungs-Assistent schreibt deshalb env/prod.env – auch wenn er zuerst auf T läuft.
            $own = (string) self::weicheConst('ENV_FILE');
            $prod = dirname($own) . '/prod.env';
            return is_file($own) ? $own : $prod;
        }
        return self::dataDir() . '/.env';
    }

    /** Pfad-Anteil des Kanals hinter der Weiche ('' oder z. B. '/t'). */
    public static function base(): ?string
    {
        return self::weicheConst('BASE');
    }

    /** Adresse der App, wie die Weiche sie für diese Anfrage kennt (ohne / am Ende). */
    public static function weicheUrl(): ?string
    {
        $sso = self::weicheConst('SSO_URL');
        return $sso !== null && str_ends_with($sso, '/sso.php') ? substr($sso, 0, -8) : null;
    }

    /** Merkt sich die echte Adresse des Kanals (für den Cron auf der Kommandozeile, der sie nicht kennt). */
    public static function rememberUrl(string $url): void
    {
        $f = self::data('app-url.txt');
        if (@file_get_contents($f) !== $url && self::ensureDataDir()) @file_put_contents($f, $url);
    }

    public static function rememberedUrl(): ?string
    {
        $u = trim((string) @file_get_contents(self::data('app-url.txt')));
        return preg_match('#^https?://#', $u) ? $u : null;
    }

    public static function data(string $sub = ''): string
    {
        return self::dataDir() . ($sub !== '' ? '/' . $sub : '');
    }

    /** data/ anlegen und für den Browser sperren. */
    public static function ensureDataDir(): bool
    {
        $d = self::dataDir();
        if (!is_dir($d) && !@mkdir($d, 0700, true)) return false;
        if (!is_file($d . '/.htaccess')) {
            @file_put_contents($d . '/.htaccess', "<IfModule mod_authz_core.c>\n    Require all denied\n</IfModule>\n<IfModule !mod_authz_core.c>\n    Order deny,allow\n    Deny from all\n</IfModule>\n");
        }
        return is_writable($d);
    }
}
