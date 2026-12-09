<?php
// Migration 015_companions – gemeinsame Tour: wer ist mit dabei (z. B. Wandergruppe). Jede/r davon kann beenden und verlängern.
return <<<'SQL'
CREATE TABLE {checkin_companions} (
    checkin_id    VARCHAR(16)  NOT NULL,
    member_id     VARCHAR(16)  NOT NULL,
    PRIMARY KEY (checkin_id, member_id)
)
SQL;
