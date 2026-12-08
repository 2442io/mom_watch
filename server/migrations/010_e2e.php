<?php
// Migration 010_e2e – Ende-zu-Ende: öffentliche Schlüssel je Gerät/Browser, verschlüsselte Check-in-Details (Link, Standort).
return <<<'SQL'
CREATE TABLE {e2e_keys} (
    pub           VARCHAR(64)  NOT NULL PRIMARY KEY,
    member_id     VARCHAR(16)  NOT NULL,
    kind          VARCHAR(8)   NOT NULL,
    label         VARCHAR(80)  NULL,
    created_at    BIGINT       NOT NULL,
    last_seen_at  BIGINT       NOT NULL
);
CREATE INDEX {e2e_keys_member} ON {e2e_keys} (member_id);
ALTER TABLE {checkins} ADD COLUMN secret TEXT NULL
SQL;
