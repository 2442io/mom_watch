<?php
// Migration 012_custom_activity – eigene Aktivitäten („Was?“ selbst definieren, z. B. Ruhe, Auszeit, Schlafen).
return <<<'SQL'
ALTER TABLE {checkins} ADD COLUMN activity_label VARCHAR(40) NULL;
ALTER TABLE {checkins} ADD COLUMN emoji VARCHAR(16) NULL;
CREATE TABLE {custom_activities} (
    member_id     VARCHAR(16)  NOT NULL,
    label         VARCHAR(40)  NOT NULL,
    emoji         VARCHAR(16)  NOT NULL,
    used_at       BIGINT       NOT NULL,
    PRIMARY KEY (member_id, label)
)
SQL;
