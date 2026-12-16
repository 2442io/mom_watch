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
            'admin_by' => (int) ($data['is_admin'] ?? 0) ? (string) ($data['admin_by'] ?? 'manual') : '',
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

    // ───────────── Verwalter (System-Bereich) ─────────────

    /** Darf den System-Bereich sehen und ändern: nur Verwalter mit eigenem Konto, nie ein Mama-Handy. */
    public static function isAdmin(?array $m): bool
    {
        return $m !== null && ($m['role'] ?? '') === 'kind' && (int) ($m['is_admin'] ?? 0) === 1;
    }

    /** @return list<array> Alle Verwalter */
    public static function admins(): array
    {
        return Db::all("SELECT * FROM {members} WHERE role = 'kind' AND is_admin = 1 ORDER BY name");
    }

    /** Hat die Verwaltung über die SSO-Rolle „admin“ (dann nur im SSO zu entziehen). */
    public static function adminViaSso(string $id): bool
    {
        return (string) Db::value('SELECT admin_by FROM {members} WHERE id = ? AND is_admin = 1', [$id]) === 'sso';
    }

    /**
     * Beim Anmelden über das SSO abgleichen: Rolle „admin“ im SSO → Verwalter. Ohne die Rolle bleibt nur, wer die erste Person
     * war oder in System › Verwalter ernannt wurde. Der letzte Verwalter bleibt immer.
     */
    public static function syncSsoAdmin(array $m, bool $ssoAdmin): array
    {
        if ($m['role'] !== 'kind') return $m;
        $by = (string) ($m['admin_by'] ?? '');
        if ($ssoAdmin) {
            if (!(int) $m['is_admin'] || $by === '') {
                $by = in_array($by, ['setup', 'manual'], true) ? $by : 'sso';
                Db::update('members', ['is_admin' => 1, 'admin_by' => $by], 'id = ?', [$m['id']]);
                $m['is_admin'] = 1;
                $m['admin_by'] = $by;
            }
            return $m;
        }
        if ((int) $m['is_admin'] && !in_array($by, ['setup', 'manual'], true) && count(self::admins()) > 1) {
            Db::update('members', ['is_admin' => 0, 'admin_by' => ''], 'id = ?', [$m['id']]);
            $m['is_admin'] = 0;
            $m['admin_by'] = '';
        }
        return $m;
    }

    /** Für System › Verwalter: alle Personen mit Konto, Verwalter zuerst. */
    public static function adminList(): array
    {
        return array_map(static fn($m) => ['id' => $m['id'], 'name' => $m['name'], 'email' => (string) $m['email'],
            'admin' => (int) $m['is_admin'] === 1, 'sso' => self::adminViaSso($m['id'])],
            Db::all("SELECT * FROM {members} WHERE role = 'kind' ORDER BY is_admin DESC, name"));
    }

    /** Verwaltungsrechte geben oder entziehen. Fehlertext oder null. */
    public static function setAdmin(array $by, string $id, bool $on): ?string
    {
        if (!self::isAdmin($by)) return 'Nur für Verwalter.';
        $m = self::get($id);
        if (!$m || $m['role'] !== 'kind') return 'Diese Person gibt es nicht (oder sie hat kein eigenes Konto).';
        if ($on) {
            Db::update('members', ['is_admin' => 1, 'admin_by' => 'manual'], 'id = ?', [$id]);
            return null;
        }
        if (!(int) $m['is_admin']) return null;
        if (self::adminViaSso($id)) return $m['name'] . ' ist im SSO als „admin“ eingetragen. Bitte dort die Rolle entfernen.';
        if (count(self::admins()) <= 1) return 'Es muss mindestens ein Verwalter bleiben.';
        Db::update('members', ['is_admin' => 0, 'admin_by' => ''], 'id = ?', [$id]);
        return null;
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
        Db::run('DELETE FROM {steps_daily} WHERE member_id = ?', [$id]);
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
