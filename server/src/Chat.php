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
            'last' => $last ? mb_substr(self::preview($last), 0, 120) : null,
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
        $reacts = self::reactions(array_column($rows, 'id'), $me);
        return array_map(static fn($r) => ['id' => $r['id'], 'from' => (string) ($r['from_name'] ?? '?'), 'from_id' => $r['from_member'],
            'mine' => $r['from_member'] === $me['id'], 'text' => str_starts_with((string) $r['body'], E2e::PREFIX) ? '' : Vault::open((string) $r['body']), 'at' => (int) $r['created_at'],
            'e2e' => str_starts_with((string) $r['body'], E2e::PREFIX) ? substr((string) $r['body'], strlen(E2e::PREFIX)) : null,
            'file' => !empty($r['file_id']) ? ['id' => $r['id'], 'name' => Vault::open((string) $r['file_name']), 'mime' => (string) $r['file_mime'], 'size' => (int) $r['file_size'],
                'image' => in_array((string) $r['file_mime'], ['e2e/image'], true) || str_starts_with((string) $r['file_mime'], 'image/')] : null,
            'reactions' => $reacts[$r['id']] ?? []], array_reverse($rows));
    }

    public static function markRead(string $key, array $me): void
    {
        Db::run('DELETE FROM {chat_reads} WHERE member_id = ? AND chat = ?', [$me['id'], $key]);
        Db::insert('chat_reads', ['member_id' => $me['id'], 'chat' => $key, 'read_at' => time()]);
    }

    public const MAX_FILE = 10 * 1024 * 1024;
    private const IMAGES = ["\xFF\xD8\xFF" => 'image/jpeg', "\x89PNG" => 'image/png', 'GIF8' => 'image/gif'];

    /** Kurztext für Übersicht und Push: Text, sonst „📷 Foto“ bzw. „📎 Name“. */
    public static function preview(array $r): string
    {
        if (str_starts_with((string) ($r['body'] ?? ''), E2e::PREFIX)) {
            return match ((string) ($r['file_mime'] ?? '')) { 'e2e/image' => '🔒 📷 Foto', 'e2e/file' => '🔒 📎 Datei', default => '🔒 Nachricht' };
        }
        $t = Vault::open((string) ($r['body'] ?? ''));
        if ($t !== '' || empty($r['file_id'])) return $t;
        return str_starts_with((string) $r['file_mime'], 'image/') ? '📷 Foto' : '📎 ' . Vault::open((string) $r['file_name']);
    }

    /** Art der Datei aus ihrem Inhalt (nicht aus dem Namen): Bilder werden angezeigt, alles andere nur heruntergeladen. */
    public static function sniff(string $data): string
    {
        foreach (self::IMAGES as $magic => $mime) if (str_starts_with($data, $magic)) return $mime;
        if (str_starts_with($data, 'RIFF') && substr($data, 8, 4) === 'WEBP') return 'image/webp';
        if (str_starts_with($data, '%PDF-')) return 'application/pdf';
        return 'application/octet-stream';
    }

    private static function fileDir(): string { return Paths::data('chat-files'); }

    /**
     * Schreibt eine Nachricht (Text und/oder Datei) und benachrichtigt die anderen. Zurück: Fehlertext oder null.
     * @param array{name:string, data:string}|null $file
     * @param array{env:string, kind?:string, blob?:?string}|null $e2e Ende-zu-Ende: Umschlag (Text, Dateischlüssel) und verschlüsselte Datei
     */
    public static function send(array $chat, array $me, string $text, ?array $file = null, ?array $e2e = null): ?string
    {
        if ($e2e !== null) return self::sendE2e($chat, $me, $e2e);
        $text = trim(str_replace("\r\n", "\n", $text));
        if ($text === '' && $file === null) return 'Bitte etwas schreiben.';
        if (mb_strlen($text) > self::MAX) return 'Die Nachricht ist zu lang (höchstens ' . self::MAX . ' Zeichen).';
        $row = ['id' => Db::id(), 'network_id' => $chat['kind'] === 'n' ? $chat['id'] : null,
            'to_member' => $chat['kind'] === 'p' ? $chat['id'] : null, 'from_member' => $me['id'], 'body' => $text, 'created_at' => time()];
        if ($file !== null) {
            $data = (string) ($file['data'] ?? '');
            if ($data === '') return 'Die Datei ist leer.';
            if (strlen($data) > self::MAX_FILE) return 'Die Datei ist zu groß (höchstens 10 MB).';
            $name = trim(preg_replace('/[\x00-\x1F\x7F\/\\\\:*?"<>|]+/u', '_', (string) ($file['name'] ?? '')) ?? '');
            if ($name === '' || !mb_check_encoding($name, 'UTF-8')) $name = 'datei';
            $name = mb_strcut($name, max(0, strlen($name) - 100)); // verschlüsselt muss es in 200 Zeichen passen
            $mime = self::sniff($data);
            $id = bin2hex(random_bytes(8));
            $dir = self::fileDir();
            if (!is_dir($dir) && !@mkdir($dir, 0700, true)) return 'Der Server kann die Datei nicht speichern.';
            if (@file_put_contents("$dir/$id", Vault::sealBytes($data)) === false) return 'Der Server kann die Datei nicht speichern.';
            $row += ['file_id' => $id, 'file_name' => Vault::seal($name), 'file_mime' => $mime, 'file_size' => strlen($data)];
        }
        if (!RateLimit::hit('chat:' . $me['id'], 30, 60)) return 'Zu viele Nachrichten in kurzer Zeit.';
        $kind = $file === null ? 'text' : (str_starts_with($row['file_mime'], 'image/') ? 'image' : 'file');
        $row['body'] = $text === '' ? '' : Vault::seal($text);
        Db::insert('messages', $row);
        self::delivered($chat, $me, $kind);
        return null;
    }

    /** Ende-zu-Ende-Nachricht: der Server speichert nur Umschlag und Geheimtext, ohne Namen und Dateiart. */
    private static function sendE2e(array $chat, array $me, array $e2e): ?string
    {
        if (!E2e::valid($e2e['env'] ?? null, 16384)) return 'Die verschlüsselte Nachricht ist ungültig.';
        $kind = in_array($e2e['kind'] ?? 'text', ['text', 'image', 'file'], true) ? (string) ($e2e['kind'] ?? 'text') : 'text';
        $blob = $e2e['blob'] ?? null;
        if ($kind !== 'text' && !is_string($blob)) return 'Die Datei fehlt.';
        $row = ['id' => Db::id(), 'network_id' => $chat['kind'] === 'n' ? $chat['id'] : null,
            'to_member' => $chat['kind'] === 'p' ? $chat['id'] : null, 'from_member' => $me['id'],
            'body' => E2e::PREFIX . E2e::normalize((string) $e2e['env']), 'created_at' => time()];
        if ($kind !== 'text') {
            if (strlen($blob) < 17) return 'Die Datei ist leer.';
            if (strlen($blob) > self::MAX_FILE + 16) return 'Die Datei ist zu groß (höchstens 10 MB).';
            $id = bin2hex(random_bytes(8));
            $dir = self::fileDir();
            if (!is_dir($dir) && !@mkdir($dir, 0700, true)) return 'Der Server kann die Datei nicht speichern.';
            if (@file_put_contents("$dir/$id", $blob) === false) return 'Der Server kann die Datei nicht speichern.';
            $row += ['file_id' => $id, 'file_name' => '', 'file_mime' => 'e2e/' . $kind, 'file_size' => strlen($blob) - 16];
        }
        if (!RateLimit::hit('chat:' . $me['id'], 30, 60)) return 'Zu viele Nachrichten in kurzer Zeit.';
        Db::insert('messages', $row);
        self::delivered($chat, $me, $kind);
        return null;
    }

    private static function delivered(array $chat, array $me, string $kind): void
    {
        self::markRead($chat['key'], $me);
        $to = $chat['kind'] === 'n'
            ? array_filter(Networks::members($chat['id']), static fn($m) => $m['id'] !== $me['id'] && $m['role'] !== 'mama')
            : [Members::get($chat['id'])];
        // Kein Inhalt in der Meldung: die läuft über Google (FCM) bzw. ntfy.sh. Lesen nur in der App.
        $short = ['text' => 'Neue Nachricht', 'image' => 'Neues Foto', 'file' => 'Neue Datei'][$kind];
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
    }

    /** Ältere, noch unverschlüsselte Nachrichten nachträglich verschlüsseln (vom Timer, in kleinen Portionen). */
    public static function sealLegacy(int $max = 200): int
    {
        $rows = Db::all("SELECT id, body, file_id, file_name FROM {messages} WHERE (body <> '' AND body NOT LIKE 'v1:%' AND body NOT LIKE 'e2e:%') OR (file_name IS NOT NULL AND file_name <> '' AND file_name NOT LIKE 'v1:%') LIMIT " . $max);
        foreach ($rows as $r) {
            $set = ['body' => $r['body'] === '' ? '' : Vault::seal(Vault::open((string) $r['body']))];
            if ($r['file_name'] !== null) {
                $set['file_name'] = Vault::seal(Vault::open((string) $r['file_name']));
                $p = self::fileDir() . '/' . $r['file_id'];
                if (is_file($p) && ($d = (string) file_get_contents($p)) !== '' && !str_starts_with($d, 'MWV1')) file_put_contents($p, Vault::sealBytes($d));
            }
            Db::run('UPDATE {messages} SET body = ?' . (isset($set['file_name']) ? ', file_name = ?' : '') . ' WHERE id = ?', [...array_values($set), $r['id']]);
        }
        return count($rows);
    }

    /** Datei einer Nachricht in diesem Chat (nur wer den Chat sehen darf, kommt bis hierher). */
    public static function file(array $chat, array $me, string $msgId): ?array
    {
        $r = Db::one('SELECT * FROM {messages} WHERE id = ? AND file_id IS NOT NULL', [$msgId]);
        if (!$r) return null;
        $ok = $chat['kind'] === 'n'
            ? $r['network_id'] === $chat['id']
            : ($r['from_member'] === $me['id'] && $r['to_member'] === $chat['id']) || ($r['from_member'] === $chat['id'] && $r['to_member'] === $me['id']);
        $path = self::fileDir() . '/' . $r['file_id'];
        return $ok && preg_match('/^[a-f0-9]{16}$/', (string) $r['file_id']) && is_file($path) ? $r + ['path' => $path] : null;
    }

    /** Datei ausliefern: Bilder zum Anzeigen, alles andere nur als Download (nie als Webseite). */
    public static function serveFile(array $r): void
    {
        $raw = (string) file_get_contents($r['path']);
        $e2e = str_starts_with((string) $r['file_mime'], 'e2e/');
        $data = $e2e ? $raw : Vault::openBytes($raw); // Ende-zu-Ende: Geheimtext, den nur die Geräte öffnen können
        if ($data === null) { http_response_code(500); return; }
        $img = !$e2e && str_starts_with((string) $r['file_mime'], 'image/');
        while (ob_get_level() > 0) @ob_end_clean();
        header('Content-Type: ' . ($img ? $r['file_mime'] : 'application/octet-stream'));
        header('X-Content-Type-Options: nosniff');
        header("Content-Security-Policy: default-src 'none'; sandbox");
        header('Cache-Control: private, max-age=604800, immutable');
        header('Content-Disposition: ' . ($img ? 'inline' : 'attachment') . "; filename*=UTF-8''" . rawurlencode($e2e ? 'verschluesselt.bin' : Vault::open((string) $r['file_name'])));
        header('Content-Length: ' . strlen($data));
        echo $data;
    }

    // ─────────────── Reaktionen ───────────────

    /** Angebotene Smileys (die App zeigt sie in dieser Reihenfolge; jeder andere einzelne Smiley geht auch). */
    public const REACTIONS = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

    /** Reaktion setzen, ändern oder (gleicher Smiley noch einmal / leer) entfernen. Fehlertext oder null. */
    public static function react(array $chat, array $me, string $msgId, string $emoji): ?string
    {
        $msg = Db::one('SELECT id, network_id, to_member, from_member FROM {messages} WHERE id = ?', [$msgId]);
        if (!$msg || !self::inChat($msg, $chat, $me)) return 'Diese Nachricht gibt es nicht.';
        $emoji = trim($emoji);
        $old = Db::one('SELECT emoji FROM {message_reactions} WHERE message_id = ? AND member_id = ?', [$msgId, $me['id']]);
        Db::run('DELETE FROM {message_reactions} WHERE message_id = ? AND member_id = ?', [$msgId, $me['id']]);
        if ($emoji === '' || ($old && $old['emoji'] === $emoji)) return null;
        if (strlen($emoji) > 16 || mb_strlen($emoji) > 8 || preg_match('/[\p{L}\p{N}<>&"\'\s]/u', $emoji)
            || !preg_match('/\p{Extended_Pictographic}/u', $emoji)) return 'Bitte einen Smiley wählen.';
        Db::insert('message_reactions', ['message_id' => $msgId, 'member_id' => $me['id'], 'emoji' => $emoji, 'created_at' => time()]);
        return null;
    }

    private static function inChat(array $msg, array $chat, array $me): bool
    {
        if ($chat['kind'] === 'n') return $msg['network_id'] === $chat['id'];
        return ($msg['from_member'] === $me['id'] && $msg['to_member'] === $chat['id'])
            || ($msg['from_member'] === $chat['id'] && $msg['to_member'] === $me['id']);
    }

    /**
     * Reaktionen zu Nachrichten, gruppiert: [msgId => [[emoji, count, mine, names], …]].
     * @param list<string> $ids
     */
    public static function reactions(array $ids, array $me): array
    {
        if (!$ids) return [];
        $rows = Db::all('SELECT r.message_id, r.member_id, r.emoji, m.name FROM {message_reactions} r LEFT JOIN {members} m ON m.id = r.member_id
            WHERE r.message_id IN (' . implode(',', array_fill(0, count($ids), '?')) . ') ORDER BY r.created_at, r.member_id', $ids);
        $out = [];
        foreach ($rows as $r) {
            $g = &$out[$r['message_id']][$r['emoji']];
            $g ??= ['emoji' => $r['emoji'], 'count' => 0, 'mine' => false, 'names' => []];
            $g['count']++;
            if ($r['member_id'] === $me['id']) $g['mine'] = true;
            $g['names'][] = (string) ($r['name'] ?? '?');
            unset($g);
        }
        return array_map('array_values', $out);
    }

    /** IDs der letzten Nachrichten eines Chats (für Reaktionen beim Nachladen). */
    public static function recentIds(array $chat, array $me, int $limit = 200): array
    {
        $rows = $chat['kind'] === 'n'
            ? Db::all('SELECT id FROM {messages} WHERE network_id = ? ORDER BY created_at DESC, id DESC LIMIT ' . $limit, [$chat['id']])
            : Db::all('SELECT id FROM {messages} WHERE (from_member = ? AND to_member = ?) OR (from_member = ? AND to_member = ?)
                ORDER BY created_at DESC, id DESC LIMIT ' . $limit, [$me['id'], $chat['id'], $chat['id'], $me['id']]);
        return array_column($rows, 'id');
    }
}
