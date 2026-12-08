<?php
declare(strict_types=1);
// Einstieg der Webseite (die Weiche bindet versions/vNN/index.php ein; ohne Weiche zeigt der Webspace hierher).
require_once __DIR__ . '/src/bootstrap.php';
\MomWatchWeb\Site::run();
