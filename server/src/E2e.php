<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Ende-zu-Ende-Verschlüsselung (Chat, Tour-Link, Standort). Der Server sieht nur öffentliche Schlüssel und
 * verschlüsselte „Umschläge“; entschlüsselt wird nur auf den Geräten (App) bzw. im Browser (Web).
 *
 * Verfahren (Version 1), gleich in App (Dart), Browser (WebCrypto) und Test (PHP):
 *  - Jedes Gerät/jeder Browser hat ein X25519-Schlüsselpaar; der öffentliche Schlüssel liegt hier (e2e_keys).
 *  - Inhalt: AES-256-GCM mit zufälligem Schlüssel K und 12-Byte-Nonce n → c (Geheimtext + 16-Byte-Tag).
 *  - Für jeden Empfänger-Schlüssel P: Wegwerf-Paar E, s = X25519(e, P), W = HKDF-SHA256(s, salt = E‖P,
 *    info = "mom-watch e2e v1", 32 Byte), w = AES-256-GCM(W, Nonce, K).
 *  - Umschlag (JSON): {"v":1,"n":…,"c":…,"k":[{"p":P,"e":E,"n":…,"w":…}, …]}, alles Base64.
 */
final class E2e
{
    public const PREFIX = 'e2e:';
    private const MAX_KEYS = 300;

    public static function b64ok(mixed $v, int $len): bool
    {
        if (!is_string($v)) return false;
        $raw = base64_decode($v, true);
        return $raw !== false && strlen($raw) === $len;
    }

    /** Öffentlichen Schlüssel eines Geräts/Browsers eintragen (oder als gesehen markieren). */
    public static function saveKey(array $me, string $pub, string $kind, string $label = ''): ?string
    {
        if (!self::b64ok($pub, 32)) return 'Ungültiger Schlüssel.';
        $kind = in_array($kind, ['app', 'web'], true) ? $kind : 'app';
        $row = Db::one('SELECT member_id FROM {e2e_keys} WHERE pub = ?', [$pub]);
        if ($row && $row['member_id'] !== $me['id']) return 'Schlüssel gehört schon jemand anderem.';
        if ($row) { Db::update('e2e_keys', ['last_seen_at' => time()], 'pub = ?', [$pub]); return null; }
        Db::insert('e2e_keys', ['pub' => $pub, 'member_id' => $me['id'], 'kind' => $kind, 'label' => mb_substr($label, 0, 80),
            'created_at' => time(), 'last_seen_at' => time()]);
        // Pro Person höchstens 10 Schlüssel: die am längsten nicht gesehenen fallen weg
        $old = Db::all('SELECT pub FROM {e2e_keys} WHERE member_id = ? ORDER BY last_seen_at DESC', [$me['id']]);
        foreach (array_slice($old, 10) as $o) Db::run('DELETE FROM {e2e_keys} WHERE pub = ?', [$o['pub']]);
        return null;
    }

    /**
     * Schlüssel aller Empfänger. Zurück: ['keys' => [[pub, member]], 'missing' => [Namen ohne Schlüssel]].
     * @param array<array> $members
     */
    public static function keysFor(array $members): array
    {
        $keys = []; $missing = [];
        foreach ($members as $m) {
            if (!$m) continue;
            $rows = Db::all('SELECT pub FROM {e2e_keys} WHERE member_id = ? ORDER BY last_seen_at DESC LIMIT 10', [$m['id']]);
            if (!$rows) { $missing[] = $m['name']; continue; }
            foreach ($rows as $r) $keys[$r['pub']] = ['pub' => $r['pub'], 'member' => $m['id']];
        }
        return ['keys' => array_values($keys), 'missing' => array_values(array_unique($missing))];
    }

    /** Leute, die einen Chat lesen dürfen (inkl. mir). */
    public static function chatMembers(array $chat, array $me): array
    {
        if ($chat['kind'] === 'n') return array_values(array_filter(Networks::members($chat['id']), static fn($m) => $m['role'] !== 'mama'));
        return [$me, Members::get($chat['id'])];
    }

    /** Leute, die eine Meldung in diesen Netzwerken sehen (inkl. der Person selbst). */
    public static function networkMembers(array $me, array $networkIds): array
    {
        $all = [$me['id'] => $me];
        foreach ($networkIds as $n) {
            if (Networks::role((string) $n, $me['id']) === null) continue;
            foreach (Networks::members((string) $n) as $m) if ($m['role'] !== 'mama' || $m['id'] === $me['id']) $all[$m['id']] = $m;
        }
        return array_values($all);
    }

    /** Ist das ein gültiger Umschlag? Prüft nur die Form (entschlüsseln kann der Server nicht). */
    public static function valid(mixed $env, int $maxBytes = 65536): bool
    {
        if (!is_string($env) || strlen($env) > $maxBytes + 120 * self::MAX_KEYS) return false;
        $j = json_decode($env, true);
        if (!is_array($j) || ($j['v'] ?? null) !== 1 || !self::b64ok($j['n'] ?? null, 12) || !is_string($j['c'] ?? null)) return false;
        $c = base64_decode($j['c'], true);
        if ($c === false || strlen($c) < 16 || strlen($c) > $maxBytes) return false;
        if (!is_array($j['k'] ?? null) || !$j['k'] || count($j['k']) > self::MAX_KEYS) return false;
        foreach ($j['k'] as $k) {
            if (!is_array($k) || !self::b64ok($k['p'] ?? null, 32) || !self::b64ok($k['e'] ?? null, 32) || !self::b64ok($k['n'] ?? null, 12) || !self::b64ok($k['w'] ?? null, 48)) return false;
        }
        return true;
    }

    /** Kompakt speichern (nur die bekannten Felder). */
    public static function normalize(string $env): string
    {
        $j = json_decode($env, true);
        return json_encode(['v' => 1, 'n' => $j['n'], 'c' => $j['c'],
            'k' => array_map(static fn($k) => ['p' => $k['p'], 'e' => $k['e'], 'n' => $k['n'], 'w' => $k['w']], $j['k'])], JSON_UNESCAPED_SLASHES);
    }
}
