<?php
// Migration 013_reactions – Reaktionen (Smileys) auf Chat-Nachrichten: eine pro Person und Nachricht.
return <<<'SQL'
CREATE TABLE {message_reactions} (
    message_id    VARCHAR(16)  NOT NULL,
    member_id     VARCHAR(16)  NOT NULL,
    emoji         VARCHAR(16)  NOT NULL,
    created_at    BIGINT       NOT NULL,
    PRIMARY KEY (message_id, member_id)
);
CREATE INDEX {message_reactions_msg} ON {message_reactions} (message_id)
SQL;
