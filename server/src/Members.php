<?php
declare(strict_types=1);

namespace MomWatch;

final class Members
{
    public static function create(array $data): array
    {
        $row = [
            'id' => Db::id(),
            'sub' => $data['sub'] ?? null,
            'email' => $data['email'] ?? '',
            'name' => mb_substr(trim((string) $data['name']), 0, 80) ?: '?',
            'role' => ($data['role'] ?? 'kind') === 'mama' ? 'mama' : 'kind',
            'is_admin' => (int) ($data['is_admin'] ?? 0),
            'phone' => self::cleanPhone((string) ($data['phone'] ?? '')),
            'ntfy_topic' => 'mw-' . self::random(24),
            'created_at' => time(),
        ];
        Db::insert('members', $row);
        return self::get($row['id']);
    }

    public static function get(string $id): ?array
    {
        return Db::one('SELECT * FROM {members} WHERE id = ?', [$id]);
    }

    public static function all(): array
    {
        return Db::all("SELECT * FROM {members} ORDER BY role = 'mama' DESC, name");
    }

    public static function kids(): array
    {
        return Db::all("SELECT * FROM {members} WHERE role = 'kind' ORDER BY name");
    }

    public static function update(string $id, array $data): void
    {
        $set = [];
        if (isset($data['name']) && trim((string) $data['name']) !== '') $set['name'] = mb_substr(trim((string) $data['name']), 0, 80);
        if (isset($data['phone'])) $set['phone'] = self::cleanPhone((string) $data['phone']);
        if ($set) Db::update('members', $set, 'id = ?', [$id]);
    }

    /** Neues ntfy-Thema, z. B. wenn das alte weitergegeben wurde. */
    public static function newTopic(string $id): void
    {
        Db::update('members', ['ntfy_topic' => 'mw-' . self::random(24)], 'id = ?', [$id]);
    }

    public static function delete(string $id): void
    {
        Db::run('DELETE FROM {devices} WHERE member_id = ?', [$id]);
        Db::run('DELETE FROM {pair_codes} WHERE member_id = ?', [$id]);
        Db::run('DELETE FROM {acks} WHERE member_id = ?', [$id]);
        Db::run('DELETE FROM {network_members} WHERE member_id = ?', [$id]);
        Db::run('DELETE FROM {pending_invites} WHERE member_id = ?', [$id]);
        Db::run('DELETE FROM {members} WHERE id = ?', [$id]);
    }

    public static function cleanPhone(string $p): string
    {
        return mb_substr(preg_replace('/[^0-9+ ]/', '', $p) ?? '', 0, 40);
    }

    private static function random(int $n): string
    {
        $a = 'abcdefghijklmnopqrstuvwxyz0123456789';
        $s = '';
        for ($i = 0; $i < $n; $i++) $s .= $a[random_int(0, 35)];
        return $s;
    }
}
