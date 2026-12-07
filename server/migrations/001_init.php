<?php
// Migration 001_init – reines SQL (MySQL und SQLite), Tabellennamen in {…} bekommen den Präfix.
// Zeiten sind Unix-Sekunden. Nie ändern: Neues = neue Datei 002_*.php
return <<<'SQL'
-- Familienmitglieder. role: mama (unterwegs, eigene App) | kind (Web-App + ntfy)
CREATE TABLE {members} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    sub           VARCHAR(64)  NULL UNIQUE,
    email         VARCHAR(254) NOT NULL DEFAULT '',
    name          VARCHAR(80)  NOT NULL,
    role          VARCHAR(10)  NOT NULL,
    is_admin      INT          NOT NULL DEFAULT 0,
    phone         VARCHAR(40)  NOT NULL DEFAULT '',
    ntfy_topic    VARCHAR(64)  NOT NULL,
    created_at    BIGINT       NOT NULL,
    last_seen_at  BIGINT       NULL
);

-- Gekoppelte Geräte (Mamas Handy). Gespeichert wird nur der Hash des Tokens.
CREATE TABLE {devices} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    member_id     VARCHAR(16)  NOT NULL,
    token_hash    CHAR(64)     NOT NULL UNIQUE,
    label         VARCHAR(80)  NOT NULL DEFAULT '',
    created_at    BIGINT       NOT NULL,
    last_seen_at  BIGINT       NULL
);

-- Kopplungs-Codes (einmalig, 30 Minuten gültig)
CREATE TABLE {pair_codes} (
    code          VARCHAR(12)  NOT NULL PRIMARY KEY,
    member_id     VARCHAR(16)  NOT NULL,
    expires_at    BIGINT       NOT NULL
);

-- status: active | due | escalated | sos | done
CREATE TABLE {checkins} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    member_id     VARCHAR(16)  NOT NULL,
    activity      VARCHAR(20)  NOT NULL,
    duration_min  INT          NOT NULL DEFAULT 0,
    status        VARCHAR(10)  NOT NULL,
    started_at    BIGINT       NOT NULL,
    deadline      BIGINT       NOT NULL,
    due_at        BIGINT       NULL,
    escalated_at  BIGINT       NULL,
    sos_at        BIGINT       NULL,
    sos_reason    VARCHAR(80)  NULL,
    ended_at      BIGINT       NULL,
    closed_by     VARCHAR(80)  NULL,
    handled_by    VARCHAR(16)  NULL,
    handled_at    BIGINT       NULL,
    lat           DOUBLE       NULL,
    lng           DOUBLE       NULL,
    acc           DOUBLE       NULL,
    loc_at        BIGINT       NULL,
    extensions    INT          NOT NULL DEFAULT 0,
    reminder_sent INT          NOT NULL DEFAULT 0,
    reescalated   INT          NOT NULL DEFAULT 0,
    updated_at    BIGINT       NOT NULL
);
CREATE INDEX {checkins_status} ON {checkins} (status);
CREATE INDEX {checkins_started} ON {checkins} (started_at);

CREATE TABLE {acks} (
    checkin_id    VARCHAR(16)  NOT NULL,
    member_id     VARCHAR(16)  NOT NULL,
    at            BIGINT       NOT NULL,
    PRIMARY KEY (checkin_id, member_id)
);

-- Protokoll der verschickten Benachrichtigungen (zur Fehlersuche)
CREATE TABLE {notify_log} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    at            BIGINT       NOT NULL,
    member_id     VARCHAR(16)  NULL,
    checkin_id    VARCHAR(16)  NULL,
    type          VARCHAR(20)  NOT NULL,
    ok            INT          NOT NULL,
    detail        VARCHAR(255) NOT NULL DEFAULT ''
);

-- Kleiner Speicher für Laufzeitwerte (z. B. wann der Timer zuletzt lief)
CREATE TABLE {kv} (
    k             VARCHAR(40)  NOT NULL PRIMARY KEY,
    v             VARCHAR(255) NOT NULL
)
SQL;
