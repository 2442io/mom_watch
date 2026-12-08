<?php
// Migration 007_chat_files – Bilder und Dateien im Chat (Datei liegt im Datenordner unter chat-files/<id>).
return <<<'SQL'
ALTER TABLE {messages} ADD COLUMN file_id VARCHAR(16) NULL;
ALTER TABLE {messages} ADD COLUMN file_name VARCHAR(200) NULL;
ALTER TABLE {messages} ADD COLUMN file_mime VARCHAR(100) NULL;
ALTER TABLE {messages} ADD COLUMN file_size INT NULL
SQL;
