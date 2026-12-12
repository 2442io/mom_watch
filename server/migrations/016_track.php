<?php
// Migration 016_track – Route einer Unterwegs-Meldung: jeder geteilte Standort als Punkt (bei Ende-zu-Ende verschlüsselt).
// Wird nach dem Ende der Tour gelöscht (Checkins::purgeTracks), bei „Standort nicht teilen“ sofort.
return <<<'SQL'
CREATE TABLE {track} (
    checkin_id    VARCHAR(16)  NOT NULL,
    at            BIGINT       NOT NULL,
    lat           DOUBLE       NULL,
    lng           DOUBLE       NULL,
    acc           DOUBLE       NULL,
    secret        TEXT         NULL,
    PRIMARY KEY (checkin_id, at)
)
SQL;
