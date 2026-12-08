<?php
// Migration 009_help – Fragen aus dem Hilfebereich der App an die Verwalter.
return <<<'SQL'
CREATE TABLE {help_questions} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    member_id     VARCHAR(16)  NOT NULL,
    question      TEXT         NOT NULL,
    answer        TEXT         NULL,
    answered_by   VARCHAR(16)  NULL,
    created_at    BIGINT       NOT NULL,
    answered_at   BIGINT       NULL
);
CREATE INDEX {help_member} ON {help_questions} (member_id, created_at)
SQL;
