<?php
// Migration 018_admin_by – woher die Verwaltungsrechte kommen: 'setup' (erste Person), 'manual' (in System › Verwalter ernannt),
// 'sso' (SSO-Rolle „admin“, gilt nur solange sie besteht). Bis 0.35.0 blieben Rechte für immer, auch wenn die SSO-Rolle weg war.
// Aufräumen: Die zuerst angelegte Verwalterin/der zuerst angelegte Verwalter bleibt ('setup'), über das SSO erkannte bleiben ('sso'),
// alle anderen verlieren die Rechte. Wer im SSO die Rolle „admin“ hat, bekommt sie beim nächsten Öffnen im Browser zurück.
return <<<'SQL'
ALTER TABLE {members} ADD COLUMN admin_by VARCHAR(8) NOT NULL DEFAULT '';
UPDATE {members} SET admin_by = 'setup' WHERE admin_by = '' AND id = (SELECT id FROM (SELECT id FROM {members} WHERE is_admin = 1 AND role = 'kind' ORDER BY created_at, id LIMIT 1) first_admin);
UPDATE {members} SET admin_by = 'sso' WHERE is_admin = 1 AND role = 'kind' AND admin_by = '' AND id IN (SELECT SUBSTR(k, 11) FROM {kv} WHERE k LIKE 'sso_admin_%');
UPDATE {members} SET is_admin = 0 WHERE admin_by = '';
DELETE FROM {kv} WHERE k LIKE 'sso_admin_%'
SQL;
