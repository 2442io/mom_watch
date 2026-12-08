<?php
// Migration 008_battery – Akkustand der Android-Handys (für die Warnung bei 15 %).
return <<<'SQL'
ALTER TABLE {members} ADD COLUMN battery INT NULL;
ALTER TABLE {members} ADD COLUMN battery_charging INT NOT NULL DEFAULT 0;
ALTER TABLE {members} ADD COLUMN battery_at BIGINT NULL;
ALTER TABLE {members} ADD COLUMN battery_warned INT NOT NULL DEFAULT 0
SQL;
