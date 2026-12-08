<?php
// Migration 011_daily – täglicher Check-in: zu festen Zeiten Grün/Gelb/Rot melden.
return <<<'SQL'
CREATE TABLE {daily_plans} (
    member_id     VARCHAR(16)  NOT NULL PRIMARY KEY,
    times         VARCHAR(200) NOT NULL,
    days          VARCHAR(7)   NOT NULL DEFAULT '1234567',
    repeat_min    INT          NOT NULL DEFAULT 3,
    grace_min     INT          NOT NULL DEFAULT 30,
    ok_push       INT          NOT NULL DEFAULT 0,
    active        INT          NOT NULL DEFAULT 1,
    paused_until  BIGINT       NULL,
    networks      TEXT         NULL,
    created_by    VARCHAR(16)  NULL,
    created_at    BIGINT       NOT NULL,
    updated_at    BIGINT       NOT NULL
);
CREATE TABLE {daily_slots} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    member_id     VARCHAR(16)  NOT NULL,
    due_at        BIGINT       NOT NULL,
    planned       INT          NOT NULL DEFAULT 1,
    status        VARCHAR(10)  NOT NULL DEFAULT 'open',
    note          VARCHAR(250) NULL,
    answered_at   BIGINT       NULL,
    reminded_at   BIGINT       NULL,
    missed_sent   INT          NOT NULL DEFAULT 0,
    checkin_id    VARCHAR(16)  NULL,
    handled_by    VARCHAR(16)  NULL,
    handled_at    BIGINT       NULL,
    created_at    BIGINT       NOT NULL
);
CREATE UNIQUE INDEX {daily_slot_due} ON {daily_slots} (member_id, due_at);
CREATE INDEX {daily_slot_status} ON {daily_slots} (status, due_at)
SQL;
