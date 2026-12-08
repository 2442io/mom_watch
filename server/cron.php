<?php
declare(strict_types=1);

/**
 * Timer von Mom Watch: prüft offene Check-ins (Zeit abgelaufen, Alarm an die Kinder, Erinnerungen).
 * easyname-Cronjob alle 5 Minuten:   php /pfad/zu/momwatch/cron.php
 * Genauer (jede Minute): cron-job.org ruft https://…/cron?key=CRON_KEY auf (siehe README).
 * Läuft außerdem nebenbei bei jedem Aufruf der App (höchstens einmal pro Minute).
 */
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require_once __DIR__ . '/src/bootstrap.php';
if (!\MomWatch\Config::loaded()) { fwrite(STDERR, "Mom Watch: keine Konfiguration (" . \MomWatch\Paths::envFile() . ")\n"); exit(1); }
$n = \MomWatch\Checkins::tick();
\MomWatch\Checkins::markCron('cli');
\MomWatch\Chat::sealLegacy(); // alte Nachrichten nachträglich verschlüsseln
\MomWatch\AppRelease::maybeCheck(); // höchstens stündlich: neue App von GitHub holen
echo 'Mom Watch ' . MW_RELEASE . ': ' . $n . " Check-in(s) geändert\n";
