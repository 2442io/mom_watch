<?php
declare(strict_types=1);

/**
 * Mom Watch – öffentliche Webseite. Eigenes Paket, läuft in der Weiche als eigener Bereich (T/Q/Prod) neben dem Server.
 * Kein Datenbank-Zugriff: Texte, Impressum und App-Link kommen vom Server (GET /api/site) und werden kurz zwischengespeichert.
 */

if (!defined('MWW_ROOT')) define('MWW_ROOT', dirname(__DIR__));
const MWW_RELEASE = '0.20.0';
// Versionsnummer für die Weiche (= Ordnername versions/vNN), setzt der Build: define('MWW_VERSION', 'vNN')
if (!defined('MWW_VERSION')) define('MWW_VERSION', 'v0');

date_default_timezone_set('Europe/Vienna');

spl_autoload_register(static function (string $class): void {
    if (!str_starts_with($class, 'MomWatchWeb\\')) return;
    $file = MWW_ROOT . '/src/' . str_replace('\\', '/', substr($class, 12)) . '.php';
    if (is_file($file)) require $file;
});
