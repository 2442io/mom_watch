<?php
declare(strict_types=1);

namespace MomWatch;

/** Einfache Bremse über die kv-Tabelle (z. B. gegen Raten von Kopplungs-Codes). */
final class RateLimit
{
    public static function hit(string $key, int $max, int $window): bool
    {
        $k = 'rl:' . substr(hash('sha256', $key), 0, 30);
        $now = time();
        $row = Db::one('SELECT v FROM {kv} WHERE k = ?', [$k]);
        [$start, $count] = $row ? array_map('intval', explode(':', $row['v']) + [1 => 0]) : [$now, 0];
        if ($now - $start > $window) [$start, $count] = [$now, 0];
        $count++;
        if ($row) Db::update('kv', ['v' => "$start:$count"], 'k = ?', [$k]);
        else Db::insert('kv', ['k' => $k, 'v' => "$start:$count"]);
        return $count <= $max;
    }

    /** Ohne Datenbank (Einrichtung): Zähler in einer Datei im Speicherordner. */
    public static function fileHit(string $key, int $max, int $window): bool
    {
        if (!Paths::ensureDataDir()) return true;
        $f = Paths::data('rl-' . substr(hash('sha256', $key . ($_SERVER['REMOTE_ADDR'] ?? '')), 0, 16) . '.txt');
        $now = time();
        [$start, $count] = is_file($f) ? array_map('intval', explode(':', (string) file_get_contents($f)) + [1 => 0]) : [$now, 0];
        if ($now - $start > $window) [$start, $count] = [$now, 0];
        $count++;
        @file_put_contents($f, "$start:$count", LOCK_EX);
        return $count <= $max;
    }
}
