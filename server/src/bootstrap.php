<?php
declare(strict_types=1);

/**
 * Mom Watch – Server. Läuft wie das SSO auf PHP 8.1+ mit MySQL (oder SQLite) auf normalem Shared Hosting.
 */

if (!defined('MW_ROOT')) define('MW_ROOT', dirname(__DIR__));
const MW_RELEASE = '0.2.0';

date_default_timezone_set('Europe/Vienna');

spl_autoload_register(static function (string $class): void {
    if (!str_starts_with($class, 'MomWatch\\')) return;
    $file = MW_ROOT . '/src/' . str_replace('\\', '/', substr($class, 9)) . '.php';
    if (is_file($file)) require $file;
});

\MomWatch\Config::load(\MomWatch\Paths::envFile());
