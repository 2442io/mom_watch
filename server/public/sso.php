<?php
// Endpunkt für das SSO (Rücksprung nach dem Login, Abmelden, Kopplung). Leitet an das SSO-Kit weiter – genau wie
// /sso.php der Weiche: auch ohne ?sso=… (dann Status- bzw. Kopplungsseite mit Prüfcode).
// Die Zugangsdaten der Kopplung liegen in data/sso/ und überleben so jedes Update.
require_once dirname(__DIR__) . '/src/bootstrap.php';
\MomWatch\Auth::loadSso();
\Sso::endpoint();
