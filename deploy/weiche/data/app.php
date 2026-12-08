<?php
/**
 * App-Profil der Weiche für Mom Watch (mom.2442.io). Liegt in data/app.php und bleibt beim Ersetzen von weiche/ erhalten.
 */
return [
    'name'          => 'momwatch',
    'label'         => 'Server',                // Name im Bereichs-Umschalter der Verwaltung (ab Weiche 1.5.0)
    'domain'        => 'mom.2442.io',
    'prefix'        => 'MW',                    // Konstanten MW_CHANNEL, MW_STORAGE, MW_ENV_FILE … und Cookies mw_*
    'health_path'   => '/health',
    'assets_dir'    => 'public/assets',
    'path_style'    => 'plain',                 // Kanäle auch über Pfade: mom.2442.io/t/, mom.2442.io/q/

    // Versionsnummer aus dem Code: define('MW_VERSION', 'v12') → Ordner versions/v12
    'version_file'  => 'src/bootstrap.php',
    'version_regex' => "/define\\('MW_VERSION',\\s*'v(\\d+)'\\)/",
    'zip_example'   => 'momwatch-v12.zip',

    // Gesundheits-Check vor jedem Umschalten (spielt dabei auch Datenbank-Änderungen ein)
    'health_file'   => 'health.php',
    'health_boot'   => 'health.php',
    'migrations'    => 'migrations/[0-9][0-9][0-9]_*.php',

    // Nie aus einer ZIP übernehmen: Konfiguration, Schlüssel, Daten
    'zip_skip'      => '#^(\.env$|config/\.env$|data/|\.sso/|tests/|storage/.+)#',

    // Abnahme: Proben gegen den laufenden Kanal, wie ein fremder Besucher
    'live_max_ms' => 1500,
    'live_home'   => '/app',                    // "/" leitet zur Anmeldung weiter – geprüft wird die öffentliche App-Seite
    'live_probes' => [
        ['name' => 'Handy-Schnittstelle ohne Kopplung abgelehnt', 'path' => '/api/state', 'status' => [401], 'json' => true, 'deny' => true],
        ['name' => 'Check-in ohne Kopplung abgelehnt', 'method' => 'POST', 'path' => '/api/checkins', 'status' => [401], 'json' => true, 'deny' => true],
        ['name' => 'Timer ohne Schlüssel abgelehnt', 'path' => '/cron', 'status' => [403], 'json' => true, 'deny' => true],
        ['name' => 'Familien-Bereich nur nach Anmeldung', 'path' => '/settings', 'status' => [302, 303, 503], 'deny' => true],
    ],

    'maintenance_de' => 'Mom Watch wird gerade aktualisiert. Bitte in ein paar Minuten noch einmal versuchen. Im Notfall: 144 (Rettung), 133 (Polizei), 112.',
    'maintenance_en' => 'Mom Watch is being updated. Please try again in a few minutes. Emergency: 112.',
];
