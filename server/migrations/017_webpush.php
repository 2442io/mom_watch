<?php
// Migration 017_webpush – Web-Push für die Web-App (PWA): ein Eintrag pro Browser bzw. installierter Web-App (iPhone ab iOS 16.4).
// id = Anfang des SHA-256 der Endpoint-Adresse, damit ein erneutes Abonnieren denselben Eintrag trifft.
return <<<'SQL'
CREATE TABLE {webpush} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    member_id     VARCHAR(16)  NOT NULL,
    endpoint      TEXT         NOT NULL,
    p256dh        VARCHAR(120) NOT NULL,
    auth          VARCHAR(40)  NOT NULL,
    label         VARCHAR(80)  NOT NULL DEFAULT '',
    created_at    BIGINT       NOT NULL,
    last_ok_at    BIGINT       NULL,
    fails         INT          NOT NULL DEFAULT 0
);
CREATE INDEX {webpush_member} ON {webpush} (member_id)
SQL;
