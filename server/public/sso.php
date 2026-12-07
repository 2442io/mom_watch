<?php
// Endpunkt für das SSO (Rücksprung nach dem Login, Abmelden, Kopplung). Leitet an lib/sso-client.php weiter;
// die Zugangsdaten der Kopplung liegen dabei in data/sso/ und überleben so jedes Update.
require dirname(__DIR__) . '/src/bootstrap.php';
\MomWatch\Auth::loadSso();
if (isset($_GET['sso'])) {
    \Sso::endpoint();
    exit;
}
\Sso::guard();
header('Location: ' . \MomWatch\Config::appUrl() . '/', true, 302);
