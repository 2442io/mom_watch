<?php
declare(strict_types=1);

/**
 * Gesundheits-Check nach dem Vertrag der Weiche: Health::check(bool $full, bool $migrate).
 * Die Webseite hat keine Datenbank. Geprüft werden PHP, Speicher und ob der Server erreichbar ist
 * (sonst zeigt die Seite Standardtexte und keinen App-Download – das ist eine Warnung, kein Fehler).
 */

require_once __DIR__ . '/src/bootstrap.php';

use MomWatchWeb\Site;

if (!class_exists('Health', false)) {
    final class Health
    {
        public static function check(bool $full = true, bool $migrate = false): array
        {
            $errors = [];
            $warnings = [];
            if (PHP_VERSION_ID < 80100) $errors[] = 'PHP 8.1 oder neuer nötig (läuft: ' . PHP_VERSION . ').';
            foreach (['json', 'mbstring'] as $ext) if (!extension_loaded($ext)) $errors[] = 'PHP-Erweiterung „' . $ext . '“ fehlt.';
            if (!extension_loaded('curl')) $warnings[] = 'PHP-Erweiterung „curl“ fehlt: Texte und App-Download kommen dann nicht vom Server.';
            $dir = Site::storage();
            if (!is_dir($dir) || !is_writable($dir)) $errors[] = 'Speicher nicht beschreibbar: ' . $dir;
            $backend = Site::backend();
            $live = null;
            if ($full || PHP_SAPI !== 'cli') {
                $live = Site::content(true)['live'];
                if (!$live) $warnings[] = 'Server ' . $backend . ' nicht erreichbar oder zu alt (GET /api/site): Startseite zeigt Standardtexte ohne App-Download. BACKEND_URL in env/prod.env des Bereichs prüfen.';
            }
            return [
                'ok' => !$errors,
                'version' => MWW_VERSION,
                'release' => MWW_RELEASE,
                'php' => PHP_VERSION,
                'channel' => Site::channel(),
                'backend' => $backend,
                'backend_ok' => $live,
                'errors' => $errors,
                'warnings' => $warnings,
            ];
        }
    }
}

if (PHP_SAPI === 'cli' && realpath($_SERVER['SCRIPT_FILENAME'] ?? '') === __FILE__) {
    echo json_encode(Health::check(true), JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES), "\n";
}
