<?php
// Migration 019_meters – Akku und Schritte pro Unterwegs-Tour (Android-App) und Schritte pro Tag für die Statistik.
// checkins: Akku zu Beginn/zuletzt, ob zwischendurch geladen; Schritte-Gesamtsumme der App zu Beginn und Schritte der Tour.
// members: zuletzt gemeldete Schritte-Gesamtsumme (für Touren, die ohne frische Werte starten oder von Mitreisenden beendet werden).
return <<<'SQL'
ALTER TABLE {checkins} ADD COLUMN battery_start INT NULL;
ALTER TABLE {checkins} ADD COLUMN battery_end INT NULL;
ALTER TABLE {checkins} ADD COLUMN battery_charged INT NOT NULL DEFAULT 0;
ALTER TABLE {checkins} ADD COLUMN steps_start BIGINT NULL;
ALTER TABLE {checkins} ADD COLUMN steps INT NULL;
ALTER TABLE {members} ADD COLUMN steps_life BIGINT NULL;
ALTER TABLE {members} ADD COLUMN steps_at BIGINT NULL;
CREATE TABLE {steps_daily} (
    member_id     VARCHAR(16)  NOT NULL,
    day           VARCHAR(10)  NOT NULL,
    steps         INT          NOT NULL DEFAULT 0,
    updated_at    BIGINT       NOT NULL,
    PRIMARY KEY (member_id, day)
)
SQL;
