<?php
// Bewusst einfach gehalten: zeigt auch auf zu alten PHP-Versionen lesbar, was fehlt.
$mw_missing = array();
if (version_compare(PHP_VERSION, '8.1.0', '<')) $mw_missing[] = 'PHP 8.1 oder neuer (aktiv: PHP ' . PHP_VERSION . ')';
foreach (array('pdo', 'openssl', 'mbstring', 'json', 'curl') as $mw_ext) {
    if (!extension_loaded($mw_ext)) $mw_missing[] = 'PHP-Erweiterung „' . $mw_ext . '“ ist nicht aktiv';
}
if ($mw_missing) {
    http_response_code(500);
    header('Content-Type: text/html; charset=utf-8');
    echo '<!doctype html><meta charset="utf-8"><title>Mom Watch: Voraussetzungen</title><ul>';
    foreach ($mw_missing as $m) echo '<li>' . htmlspecialchars($m, ENT_QUOTES, 'UTF-8') . '</li>';
    echo '</ul>';
    exit;
}
require dirname(__DIR__) . '/src/bootstrap.php';
\MomWatch\App::run();
