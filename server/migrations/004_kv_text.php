<?php
// Migration 004_kv_text – längere Werte im Merkzettel (Texte der Webseite, Impressum).
// SQLite prüft Längen nicht, dort ist nichts zu tun.
return \MomWatch\Db::driver() === 'mysql' ? 'ALTER TABLE {kv} MODIFY v MEDIUMTEXT NOT NULL' : '';
