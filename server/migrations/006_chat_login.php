<?php
// Migration 006_chat_login – Nachrichten (ans Netzwerk oder an eine Person) und Anmelden direkt aus der App.
return <<<'SQL'
CREATE TABLE {messages} (
    id            VARCHAR(16)  NOT NULL PRIMARY KEY,
    network_id    VARCHAR(16)  NULL,
    to_member     VARCHAR(16)  NULL,
    from_member   VARCHAR(16)  NOT NULL,
    body          TEXT         NOT NULL,
    created_at    BIGINT       NOT NULL
);
CREATE INDEX {messages_network} ON {messages} (network_id, created_at);
CREATE INDEX {messages_to} ON {messages} (to_member, created_at);
CREATE INDEX {messages_from} ON {messages} (from_member, created_at);

-- Bis wann jemand einen Chat gelesen hat (chat = n-<Netzwerk> oder p-<Person>)
CREATE TABLE {chat_reads} (
    member_id     VARCHAR(16)  NOT NULL,
    chat          VARCHAR(20)  NOT NULL,
    read_at       BIGINT       NOT NULL,
    PRIMARY KEY (member_id, chat)
);

-- Anmelden aus der App: die App öffnet /app-login/<Geheimnis> im Browser und fragt danach hier ab
CREATE TABLE {app_logins} (
    nonce_hash    VARCHAR(64)  NOT NULL PRIMARY KEY,
    member_id     VARCHAR(16)  NULL,
    expires_at    BIGINT       NOT NULL
);
SQL;
