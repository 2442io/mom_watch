<?php
// Migration 003_networks – jeder kann sich unterwegs melden; Netzwerke (Gruppen) statt einer festen Familie.
// Die bisherige Familie wird das Netzwerk „Familie“ (Verwalter = Gründer).
return <<<'SQL'
CREATE TABLE {networks} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    name          VARCHAR(80)  NOT NULL,
    created_by    VARCHAR(16)  NULL,
    created_at    BIGINT       NOT NULL
);

-- role: founder | moderator | member
CREATE TABLE {network_members} (
    network_id    VARCHAR(16)  NOT NULL,
    member_id     VARCHAR(16)  NOT NULL,
    role          VARCHAR(12)  NOT NULL DEFAULT 'member',
    joined_at     BIGINT       NOT NULL,
    PRIMARY KEY (network_id, member_id)
);
CREATE INDEX {network_members_member} ON {network_members} (member_id);

-- Einladungs-Links (mehrfach nutzbar bis zum Ablauf; gespeichert wird nur der Hash)
CREATE TABLE {invites} (
    token_hash    VARCHAR(64)  NOT NULL PRIMARY KEY,
    network_id    VARCHAR(16)  NOT NULL,
    created_by    VARCHAR(16)  NOT NULL,
    created_at    BIGINT       NOT NULL,
    expires_at    BIGINT       NOT NULL,
    uses          INT          NOT NULL DEFAULT 0
);

-- An welche Netzwerke ging eine Unterwegs-Meldung?
CREATE TABLE {checkin_networks} (
    checkin_id    VARCHAR(16)  NOT NULL,
    network_id    VARCHAR(16)  NOT NULL,
    PRIMARY KEY (checkin_id, network_id)
);

-- Verlauf einer Meldung: verlängert (mit Grund), abgebrochen (mit Grund) …
CREATE TABLE {checkin_events} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    checkin_id    VARCHAR(16)  NOT NULL,
    member_id     VARCHAR(16)  NULL,
    type          VARCHAR(16)  NOT NULL,
    minutes       INT          NULL,
    reason        VARCHAR(200) NULL,
    at            BIGINT       NOT NULL
);
CREATE INDEX {checkin_events_checkin} ON {checkin_events} (checkin_id);

ALTER TABLE {checkins} ADD COLUMN title VARCHAR(80) NULL;
ALTER TABLE {checkins} ADD COLUMN link VARCHAR(500) NULL;
ALTER TABLE {checkins} ADD COLUMN note VARCHAR(300) NULL;
ALTER TABLE {checkins} ADD COLUMN created_at BIGINT NULL;
ALTER TABLE {checkins} ADD COLUMN soon_sent INT NOT NULL DEFAULT 0;
ALTER TABLE {checkins} ADD COLUMN end_kind VARCHAR(10) NULL;
ALTER TABLE {checkins} ADD COLUMN end_reason VARCHAR(200) NULL;

INSERT INTO {network_members} (network_id, member_id, role, joined_at)
    SELECT 'familie000000000', id, CASE WHEN is_admin = 1 THEN 'founder' ELSE 'member' END, created_at FROM {members};
INSERT INTO {networks} (id, name, created_by, created_at)
    SELECT 'familie000000000', 'Familie', (SELECT MIN(id) FROM {members} WHERE is_admin = 1), MIN(created_at) FROM {members} HAVING COUNT(*) > 0;
INSERT INTO {checkin_networks} (checkin_id, network_id)
    SELECT id, 'familie000000000' FROM {checkins} WHERE EXISTS (SELECT 1 FROM {networks} WHERE id = 'familie000000000')
SQL;
