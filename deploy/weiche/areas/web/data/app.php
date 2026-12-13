<?php
/**
 * Bereich „Webseite“ der Weiche (ab 1.5.0): die öffentliche Mom-Watch-Webseite, eigenes Paket mit eigenem T/Q/Prod.
 * Liegt in areas/web/data/app.php und bleibt beim Ersetzen von weiche/ erhalten.
 *
 * Erreichbar:
 *  - über eine eigene Domain: in /control › Webseite › Domains eintragen (z. B. momwatch.at → prod, q.momwatch.at → q)
 *  - auf der Domain des Servers an der Wurzel: Startseite, Impressum und Datenschutz (siehe root_paths);
 *    die Startseite nur für Besucher, wer beim Server angemeldet ist, sieht dort seine Übersicht;
 *    /start zeigt die Webseite immer, auch angemeldet
 *  - und immer unter /web/ (T: /web/t/, Q: /web/q/)
 */
return [
    'name'          => 'momwatch-web',
    'label'         => 'Webseite',
    'domain'        => 'mom.2442.io',
    'prefix'        => 'MWW',                   // Konstanten MWW_CHANNEL, MWW_BASE, MWW_ENV_FILE …
    'mount'         => '/web',
    'root_paths'    => ['/', '/start', '/impressum', '/datenschutz', '/robots.txt', '/sitemap.xml'],   // /start: Webseite auch für Angemeldete (ab 0.11.0); robots/sitemap für Google (ab 0.22.1)
    'root_visitors_only' => true,
    'health_path'   => '/health',
    'assets_dir'    => 'public/assets',
    'path_style'    => 'plain',

    'version_file'  => 'src/bootstrap.php',
    'version_regex' => "/define\\('MWW_VERSION',\\s*'v(\\d+)'\\)/",
    'zip_example'   => 'momwatch-website-0.9.0-v40.zip',

    // Von GitHub holen (ab Weiche 1.7.0); Repo und Token wie beim Server (Hauptbereich)
    'github'        => ['asset' => 'momwatch-website.zip'],

    'health_file'   => 'health.php',
    'health_boot'   => 'health.php',
    'migrations'    => 'migrations/[0-9][0-9][0-9]_*.php',   // die Webseite hat keine

    'zip_skip'      => '#^(\.env$|data/|tests/|storage/.+)#',

    'live_max_ms' => 2500,
    'live_home'   => '/',
    'live_probes' => [
        ['name' => 'Startseite (auch angemeldet)', 'path' => '/start', 'status' => [200], 'contains' => 'Mom Watch'],
        ['name' => 'Datenschutz-Seite', 'path' => '/datenschutz', 'status' => [200], 'contains' => 'Datenschutz'],
        ['name' => 'Anmelden führt zum Server', 'path' => '/anmelden', 'status' => [302]],
        ['name' => 'Nur Lesen (POST abgelehnt)', 'method' => 'POST', 'path' => '/', 'status' => [405], 'json' => true, 'deny' => true],
    ],

    'maintenance_de' => 'Die Mom-Watch-Webseite wird gerade aktualisiert. Die App funktioniert weiter. Im Notfall: 144 (Rettung), 133 (Polizei), 112.',
    'maintenance_en' => 'The Mom Watch website is being updated. The app keeps working. Emergency: 112.',
];
