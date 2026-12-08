<?php
declare(strict_types=1);

namespace MomWatch;

use PDO;
use PDOStatement;

/**
 * Datenbankzugriff. Tabellennamen werden in geschweiften Klammern geschrieben ({checkins}) und bekommen den Präfix.
 * Präfix: DB_PREFIX (Standard "mw_"), auf T/Q hinter der Weiche zusätzlich "t_"/"q_" – so kann die App auch in der
 * Datenbank des SSO liegen, ohne etwas zu berühren.
 * DB_DRIVER=mysql (Standard) oder sqlite (DB_PATH, z. B. für Tests).
 */
final class Db
{
    private static ?PDO $pdo = null;

    public static function reset(): void { self::$pdo = null; }

    public static function driver(): string { return Config::get('DB_DRIVER', 'mysql') === 'sqlite' ? 'sqlite' : 'mysql'; }

    public static function prefix(): string
    {
        $p = Config::get('DB_PREFIX', 'mw_');
        if (!preg_match('/^[a-z0-9_]{0,20}$/', $p)) $p = 'mw_';
        $ch = Paths::channel();
        if ($ch !== null && $ch !== 'prod') $p = $ch . '_' . $p;
        return $p;
    }

    public static function pdo(): PDO
    {
        if (self::$pdo) return self::$pdo;
        $opts = [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ];
        if (self::driver() === 'sqlite') {
            $path = Config::get('DB_PATH', Paths::data('momwatch.sqlite'));
            self::$pdo = new PDO('sqlite:' . $path, null, null, $opts);
            self::$pdo->exec('PRAGMA foreign_keys = ON');
            self::$pdo->exec('PRAGMA busy_timeout = 5000');
        } else {
            $dsn = sprintf('mysql:host=%s;port=%d;dbname=%s;charset=utf8mb4',
                Config::get('DB_HOST', 'localhost'), Config::int('DB_PORT', 3306), Config::get('DB_NAME'));
            self::$pdo = new PDO($dsn, Config::get('DB_USER'), Config::get('DB_PASS'), $opts);
        }
        return self::$pdo;
    }

    public static function t(string $sql): string
    {
        $px = self::prefix();
        return (string) preg_replace_callback('/\{([a-z][a-z0-9_]*)\}/', static fn($m) => '`' . $px . $m[1] . '`', $sql);
    }

    public static function run(string $sql, array $params = []): PDOStatement
    {
        $st = self::pdo()->prepare(self::t($sql));
        $st->execute(array_values($params));
        return $st;
    }

    public static function one(string $sql, array $params = []): ?array
    {
        $r = self::run($sql, $params)->fetch();
        return $r === false ? null : $r;
    }

    public static function all(string $sql, array $params = []): array
    {
        return self::run($sql, $params)->fetchAll();
    }

    public static function value(string $sql, array $params = []): mixed
    {
        $v = self::run($sql, $params)->fetchColumn();
        return $v === false ? null : $v;
    }

    public static function insert(string $table, array $row): void
    {
        $cols = array_keys($row);
        $sql = 'INSERT INTO {' . $table . '} (' . implode(',', array_map(static fn($c) => "`$c`", $cols)) . ') VALUES ('
            . implode(',', array_fill(0, count($cols), '?')) . ')';
        self::run($sql, array_values($row));
    }

    public static function update(string $table, array $set, string $where, array $params = []): int
    {
        $sql = 'UPDATE {' . $table . '} SET ' . implode(',', array_map(static fn($c) => "`$c` = ?", array_keys($set))) . ' WHERE ' . $where;
        return self::run($sql, [...array_values($set), ...$params])->rowCount();
    }

    public static function id(): string { return bin2hex(random_bytes(8)); }

    // ─────────────── Migrationen (gleiches Muster wie das SSO: migrations/NNN_name.php, reines SQL) ───────────────

    public static function migrationFiles(): array
    {
        $files = glob(MW_ROOT . '/migrations/[0-9][0-9][0-9]_*.php') ?: [];
        sort($files);
        return $files;
    }

    public static function pending(): array
    {
        try {
            $done = array_column(self::all('SELECT version FROM {schema_migrations}'), 'version');
        } catch (\Throwable) {
            $done = [];
        }
        return array_values(array_diff(array_map(static fn($f) => basename($f, '.php'), self::migrationFiles()), $done));
    }

    public static function migrate(): array
    {
        $pdo = self::pdo();
        $pdo->exec(self::t('CREATE TABLE IF NOT EXISTS {schema_migrations} (version VARCHAR(80) PRIMARY KEY, applied_at BIGINT NOT NULL)'));
        $done = array_column(self::all('SELECT version FROM {schema_migrations}'), 'version');
        $ran = [];
        foreach (self::migrationFiles() as $f) {
            $v = basename($f, '.php');
            if (in_array($v, $done, true)) continue;
            $sql = preg_replace('/^\s*--.*$/m', '', (string) (require $f));
            foreach (array_filter(array_map('trim', explode(';', $sql))) as $stmt) {
                if (self::driver() === 'mysql' && str_starts_with(strtoupper($stmt), 'CREATE TABLE')) {
                    $stmt .= ' ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci';
                }
                $pdo->exec(self::t($stmt));
            }
            self::insert('schema_migrations', ['version' => $v, 'applied_at' => time()]);
            $ran[] = $v;
        }
        return $ran;
    }
}
