<?php
// Migration 014_loc_every – Standort pro Tour: 0 = live, N = alle N Minuten, -1 = nicht teilen.
return <<<'SQL'
ALTER TABLE {checkins} ADD COLUMN loc_every INT NOT NULL DEFAULT 0
SQL;
