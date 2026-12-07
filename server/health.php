<?php
declare(strict_types=1);

/**
 * Gesundheits-Check nach dem Vertrag der Weiche (wie beim SSO): Health::check(bool $full, bool $migrate).
 * Prüft PHP, Datenbank, Speicher und – neu – ob PHP nach außen verbinden darf (ntfy).
 * Schlägt etwas fehl, wird nicht umgeschaltet. Monitoring: https://…/health
 */

require_once __DIR__ . '/src/bootstrap.php';

use MomWatch\{Config, Db, Notify, Paths};

if (!class_exists('Health', false)) {
    final class Health
    {
        public static function check(bool $full = true, bool $migrate = false): array
        {
            $errors = [];
            $warnings = [];
            $schema = ['applied' => null, 'ran' => []];
            $outbound = null;

            if (PHP_VERSION_ID < 80100) $errors[] = 'PHP 8.1 oder neuer nötig (läuft: ' . PHP_VERSION . ').';
            foreach (['pdo', 'openssl', 'mbstring', 'json', 'curl'] as $ext) {
                if (!extension_loaded($ext)) $errors[] = 'PHP-Erweiterung „' . $ext . '“ fehlt.';
            }

            if (!Config::loaded()) {
                // Kein Fehler: so kann die Weiche die erste Version aktivieren, danach erscheint der Einrichtungs-Assistent.
                $warnings[] = 'Noch nicht eingerichtet (' . basename(Paths::envFile()) . ' fehlt) – beim ersten Aufruf erscheint der Einrichtungs-Assistent.';
            } else {
                try {
                    if ($migrate) {
                        $schema['ran'] = Db::migrate();
                        $schema['applied'] = 'ok';
                    } else {
                        $p = Db::pending();
                        $schema['applied'] = $p ? 'offen: ' . implode(', ', $p) : 'ok';
                        if ($full && $p) $warnings[] = 'Datenbank-Änderungen offen (' . implode(', ', $p) . ') – werden beim Aktivieren eingespielt.';
                    }
                } catch (\Throwable $e) {
                    $errors[] = 'Datenbank nicht erreichbar: ' . mb_substr(preg_replace("/'[^']*'@'[^']*'/", "'…'@'…'", $e->getMessage()) ?? '', 0, 200);
                }
                if (!str_starts_with(Config::appUrl(), 'https://')) $warnings[] = 'APP_URL ist nicht https.';
                if ($full && Config::get('CRON_KEY') === '') $warnings[] = 'CRON_KEY fehlt: kein Minuten-Timer über cron-job.org möglich (der 5-Minuten-Cron reicht als Absicherung).';
            }

            if (!Paths::ensureDataDir()) $errors[] = 'Speicher nicht beschreibbar: ' . Paths::dataDir();

            // Darf PHP nach außen verbinden? Ohne das kommen keine Meldungen an.
            $outbound = Notify::probe();
            if (!$outbound['ok']) {
                $warnings[] = 'Keine Verbindung zu ' . Config::ntfyServer() . ' (' . $outbound['detail'] . '): Meldungen an die Kinder kommen nicht an. Beim Hoster ausgehende HTTPS-Verbindungen freischalten lassen.';
            }

            return [
                'ok'       => !$errors,
                'version'  => MW_VERSION,
                'release'  => MW_RELEASE,
                'php'      => PHP_VERSION,
                'channel'  => Paths::channel(),
                'errors'   => $errors,
                'warnings' => $warnings,
                'schema'   => $schema,
                'outbound' => $outbound['ok'],
            ];
        }
    }
}

// Direkt auf der Kommandozeile: php health.php
if (PHP_SAPI === 'cli' && realpath($_SERVER['SCRIPT_FILENAME'] ?? '') === __FILE__) {
    echo json_encode(Health::check(true, in_array('--migrate', $argv, true)), JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES), "\n";
}
