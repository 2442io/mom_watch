<?php
declare(strict_types=1);

namespace MomWatch;

/** Kleine Merkzettel in der Tabelle kv (z. B. „Test-Meldung ist angekommen“). */
final class Kv
{
    public static function get(string $k): ?string
    {
        $v = Db::value('SELECT v FROM {kv} WHERE k = ?', [$k]);
        return $v === null ? null : (string) $v;
    }

    public static function set(string $k, string $v): void
    {
        if (self::get($k) === null) Db::insert('kv', ['k' => $k, 'v' => $v]);
        else Db::update('kv', ['v' => $v], 'k = ?', [$k]);
    }
}
