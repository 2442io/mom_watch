<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Nachrichten wie in einem Chat: ans ganze Netzwerk (n-<id>) oder an eine Person (p-<id>).
 * Schreiben darf, wer im Netzwerk ist bzw. mit der Person ein Netzwerk teilt. Die einfache App (Mama) hat keinen Chat.
 */
final class Chat
{
    public const MAX = 2000;

    /** Prüft den Chat-Schlüssel für mich. Zurück: ['kind' => 'n'|'p', 'id' => …, 'name' => …] oder null. */
    public static function resolve(string $key, array $me): ?array
    {
        if (!preg_match('/^([np])-([a-z0-9]{16})$/', $key, $m)) return null;
        if ($m[1] === 'n') {
            $n = Networks::get($m[2]);
            return $n && Networks::role($n['id'], $me['id']) !== null ? ['kind' => 'n', 'id' => $n['id'], 'name' => $n['name'], 'key' => $key] : null;
        }
        if ($m[2] === $me['id']) return null;
        foreach (self::people($me) as $p) if ($p['id'] === $m[2]) return ['kind' => 'p', 'id' => $p['id'], 'name' => $p['name'], 'key' => $key];
        return null;
    }

    /** Personen, denen ich schreiben kann (teilen ein Netzwerk, eigene App). */
    public static function people(array $me): array
    {
        return array_values(array_filter(Networks::peers($me['id']), static fn($p) => $p['role'] !== 'mama'));
    }

    /** Übersicht: Netzwerke und Personen mit letzter Nachricht und Ungelesenen, zuletzt aktive zuerst. */
    public static function overview(array $me): array
    {
        $reads = [];
        foreach (Db::all('SELECT chat, read_at FROM {chat_reads} WHERE member_id = ?', [$me['id']]) as $r) $reads[$r['chat']] = (int) $r['read_at'];
        $out = [];
        foreach (Networks::of($me['id']) as $n) {
            $key = 'n-' . $n['id'];
            $last = Db::one('SELECT g.*, m.name AS from_name FROM {messages} g LEFT JOIN {members} m ON m.id = g.from_member
                WHERE g.network_id = ? ORDER BY g.created_at DESC, g.id DESC LIMIT 1', [$n['id']]);
            $unread = (int) Db::value('SELECT COUNT(*) FROM {messages} WHERE network_id = ? AND created_at > ? AND from_member <> ?', [$n['id'], $reads[$key] ?? 0, $me['id']]);
            $out[] = self::row($key, 'n', $n['name'], $last, $unread, $me);
        }
        foreach (self::people($me) as $p) {
            $key = 'p-' . $p['id'];
            $last = Db::one('SELECT g.*, m.name AS from_name FROM {messages} g LEFT JOIN {members} m ON m.id = g.from_member
                WHERE (g.from_member = ? AND g.to_member = ?) OR (g.from_member = ? AND g.to_member = ?) ORDER BY g.created_at DESC, g.id DESC LIMIT 1',
                [$me['id'], $p['id'], $p['id'], $me['id']]);
            $unread = (int) Db::value('SELECT COUNT(*) FROM {messages} WHERE from_member = ? AND to_member = ? AND created_at > ?', [$p['id'], $me['id'], $reads[$key] ?? 0]);
            $out[] = self::row($key, 'p', $p['name'], $last, $unread, $me);
        }
        usort($out, static fn($a, $b) => [$b['at'] ?? 0, $a['kind'] === 'n' ? 1 : 0] <=> [$a['at'] ?? 0, $b['kind'] === 'n' ? 1 : 0]);
        return $out;
    }

    private static function row(string $key, string $kind, string $name, ?array $last, int $unread, array $me): array
    {
        return ['key' => $key, 'kind' => $kind, 'name' => $name, 'unread' => $unread,
            'last' => $last ? mb_substr((string) $last['body'], 0, 120) : null,
            'last_from' => $last ? ($last['from_member'] === $me['id'] ? '' : (string) $last['from_name']) : null,
            'at' => $last ? (int) $last['created_at'] : null];
    }

    public static function unreadTotal(array $me): int
    {
        return array_sum(array_column(self::overview($me), 'unread'));
    }

    /** Nachrichten eines Chats (älteste zuerst), optional nur neuere als $after. Markiert als gelesen. */
    public static function messages(array $chat, array $me, int $after = 0, int $limit = 200): array
    {
        $rows = $chat['kind'] === 'n'
            ? Db::all('SELECT g.*, m.name AS from_name FROM {messages} g LEFT JOIN {members} m ON m.id = g.from_member
                WHERE g.network_id = ? AND g.created_at >= ? ORDER BY g.created_at DESC, g.id DESC LIMIT ' . $limit, [$chat['id'], $after])
            : Db::all('SELECT g.*, m.name AS from_name FROM {messages} g LEFT JOIN {members} m ON m.id = g.from_member
                WHERE ((g.from_member = ? AND g.to_member = ?) OR (g.from_member = ? AND g.to_member = ?)) AND g.created_at >= ?
                ORDER BY g.created_at DESC, g.id DESC LIMIT ' . $limit, [$me['id'], $chat['id'], $chat['id'], $me['id'], $after]);
        self::markRead($chat['key'], $me);
        return array_map(static fn($r) => ['id' => $r['id'], 'from' => (string) ($r['from_name'] ?? '?'), 'from_id' => $r['from_member'],
            'mine' => $r['from_member'] === $me['id'], 'text' => (string) $r['body'], 'at' => (int) $r['created_at']], array_reverse($rows));
    }

    public static function markRead(string $key, array $me): void
    {
        Db::run('DELETE FROM {chat_reads} WHERE member_id = ? AND chat = ?', [$me['id'], $key]);
        Db::insert('chat_reads', ['member_id' => $me['id'], 'chat' => $key, 'read_at' => time()]);
    }

    /** Schreibt eine Nachricht und benachrichtigt die anderen. Zurück: Fehlertext oder null. */
    public static function send(array $chat, array $me, string $text): ?string
    {
        $text = trim(str_replace("\r\n", "\n", $text));
        if ($text === '') return 'Bitte etwas schreiben.';
        if (mb_strlen($text) > self::MAX) return 'Die Nachricht ist zu lang (höchstens ' . self::MAX . ' Zeichen).';
        if (!RateLimit::hit('chat:' . $me['id'], 30, 60)) return 'Zu viele Nachrichten in kurzer Zeit.';
        Db::insert('messages', ['id' => Db::id(), 'network_id' => $chat['kind'] === 'n' ? $chat['id'] : null,
            'to_member' => $chat['kind'] === 'p' ? $chat['id'] : null, 'from_member' => $me['id'], 'body' => $text, 'created_at' => time()]);
        self::markRead($chat['key'], $me);
        $to = $chat['kind'] === 'n'
            ? array_filter(Networks::members($chat['id']), static fn($m) => $m['id'] !== $me['id'] && $m['role'] !== 'mama')
            : [Members::get($chat['id'])];
        $short = mb_strlen($text) > 140 ? mb_substr($text, 0, 139) . '…' : $text;
        foreach ($to as $m) {
            if (!$m) continue;
            $back = $chat['kind'] === 'n' ? $chat['key'] : 'p-' . $me['id'];
            try {
                Notify::send($m, ['type' => 'chat', 'priority' => 3, 'chat' => $back,
                    'title' => '💬 ' . $me['name'] . ($chat['kind'] === 'n' ? ' in „' . $chat['name'] . '“' : ''), 'body' => $short]);
            } catch (\Throwable) {
                // Nachricht ist gespeichert, Meldung ist nur Zugabe
            }
        }
        return null;
    }
}
