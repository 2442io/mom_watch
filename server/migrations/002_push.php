<?php
// Migration 002_push – Push über Firebase Cloud Messaging für die Android-App (Mama und Android-Kinder).
return <<<'SQL'
ALTER TABLE {devices} ADD COLUMN fcm_token VARCHAR(255) NULL;
ALTER TABLE {devices} ADD COLUMN platform VARCHAR(20) NOT NULL DEFAULT 'android'
SQL;
