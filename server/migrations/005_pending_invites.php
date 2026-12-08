<?php
// Migration 005_pending_invites – persönliche Einladungen, die direkt in der App erscheinen:
// per E-Mail (auch für Personen, die sich erst noch registrieren) oder gemerkt, wenn jemand angemeldet einen Link öffnet.
return <<<'SQL'
CREATE TABLE {pending_invites} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    network_id    VARCHAR(16)  NOT NULL,
    created_by    VARCHAR(16)  NOT NULL,
    email         VARCHAR(254) NOT NULL DEFAULT '',
    member_id     VARCHAR(16)  NULL,
    created_at    BIGINT       NOT NULL,
    expires_at    BIGINT       NOT NULL
);
CREATE INDEX {pending_invites_email} ON {pending_invites} (email);
CREATE INDEX {pending_invites_member} ON {pending_invites} (member_id);
SQL;
