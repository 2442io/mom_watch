<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Netzwerke: Gruppen von Menschen, die gegenseitig auf sich aufpassen. Jede Person kann in mehreren sein.
 * Gründer (founder) und Moderatoren (moderator) laden ein und verwalten; alle anderen sind Mitglied.
 */
final class Networks
{
    public const ROLES = ['founder' => 'Gründer', 'moderator' => 'Moderator', 'member' => 'Mitglied'];

    public static function create(string $name, array $founder): array
    {
        $id = Db::id();
        Db::insert('networks', ['id' => $id, 'name' => self::cleanName($name), 'created_by' => $founder['id'], 'created_at' => time()]);
        self::join($id, $founder['id'], 'founder');
        return self::get($id);
    }

    public static function get(string $id): ?array
    {
        return Db::one('SELECT * FROM {networks} WHERE id = ?', [$id]);
    }

    public static function rename(string $id, string $name): void
    {
        Db::update('networks', ['name' => self::cleanName($name)], 'id = ?', [$id]);
    }

    public static function delete(string $id): void
    {
        foreach (['network_members', 'invites', 'checkin_networks'] as $t) Db::run("DELETE FROM {{$t}} WHERE network_id = ?", [$id]);
        Db::run('DELETE FROM {networks} WHERE id = ?', [$id]);
    }

    /** Netzwerke einer Person, mit ihrer Rolle und der Mitgliederzahl. */
    public static function of(string $memberId): array
    {
        return Db::all('SELECT n.*, nm.role, (SELECT COUNT(*) FROM {network_members} x WHERE x.network_id = n.id) AS size
            FROM {networks} n JOIN {network_members} nm ON nm.network_id = n.id WHERE nm.member_id = ? ORDER BY n.created_at, n.name', [$memberId]);
    }

    public static function ids(string $memberId): array
    {
        return array_column(Db::all('SELECT network_id FROM {network_members} WHERE member_id = ?', [$memberId]), 'network_id');
    }

    public static function members(string $networkId): array
    {
        return Db::all("SELECT m.*, nm.role AS net_role, nm.joined_at FROM {members} m JOIN {network_members} nm ON nm.member_id = m.id
            WHERE nm.network_id = ? ORDER BY CASE nm.role WHEN 'founder' THEN 0 WHEN 'moderator' THEN 1 ELSE 2 END, m.role = 'mama' DESC, m.name", [$networkId]);
    }

    public static function role(string $networkId, string $memberId): ?string
    {
        $r = Db::value('SELECT role FROM {network_members} WHERE network_id = ? AND member_id = ?', [$networkId, $memberId]);
        return $r === null ? null : (string) $r;
    }

    /** Darf einladen, Mitglieder verwalten, Mama anlegen? (Gründer und Moderatoren) */
    public static function canManage(string $networkId, array $me): bool
    {
        return in_array(self::role($networkId, $me['id']), ['founder', 'moderator'], true);
    }

    public static function join(string $networkId, string $memberId, string $role = 'member'): void
    {
        if (self::role($networkId, $memberId) !== null) return;
        Db::insert('network_members', ['network_id' => $networkId, 'member_id' => $memberId,
            'role' => isset(self::ROLES[$role]) ? $role : 'member', 'joined_at' => time()]);
    }

    public static function setRole(string $networkId, string $memberId, string $role): void
    {
        if (!in_array($role, ['moderator', 'member'], true) || self::role($networkId, $memberId) === 'founder') return;
        Db::update('network_members', ['role' => $role], 'network_id = ? AND member_id = ?', [$networkId, $memberId]);
    }

    public static function remove(string $networkId, string $memberId): void
    {
        if (self::role($networkId, $memberId) === 'founder') return;
        Db::run('DELETE FROM {network_members} WHERE network_id = ? AND member_id = ?', [$networkId, $memberId]);
    }

    /** Alle Menschen, die eine Person in irgendeinem gemeinsamen Netzwerk hat (ohne sie selbst). */
    public static function peers(string $memberId): array
    {
        return Db::all('SELECT DISTINCT m.* FROM {members} m JOIN {network_members} a ON a.member_id = m.id
            JOIN {network_members} b ON b.network_id = a.network_id WHERE b.member_id = ? AND m.id <> ? ORDER BY m.name', [$memberId, $memberId]);
    }

    // ───────────── Einladungen ─────────────

    /** Neuer Einladungs-Link (7 Tage, mehrfach nutzbar). Zurück kommt der Klartext-Token für den Link. */
    public static function invite(string $networkId, array $by, int $days = 7): string
    {
        $token = rtrim(strtr(base64_encode(random_bytes(18)), '+/', '-_'), '=');
        Db::run('DELETE FROM {invites} WHERE expires_at < ?', [time()]);
        Db::insert('invites', ['token_hash' => hash('sha256', $token), 'network_id' => $networkId, 'created_by' => $by['id'],
            'created_at' => time(), 'expires_at' => time() + $days * 86400]);
        return $token;
    }

    public static function inviteInfo(string $token): ?array
    {
        if (!preg_match('/^[A-Za-z0-9_-]{20,40}$/', $token)) return null;
        $i = Db::one('SELECT i.*, n.name AS network_name, m.name AS by_name FROM {invites} i JOIN {networks} n ON n.id = i.network_id
            LEFT JOIN {members} m ON m.id = i.created_by WHERE i.token_hash = ?', [hash('sha256', $token)]);
        return $i && (int) $i['expires_at'] >= time() ? $i : null;
    }

    public static function accept(string $token, array $me): ?array
    {
        $i = self::inviteInfo($token);
        if (!$i) return null;
        self::join($i['network_id'], $me['id']);
        Db::run('UPDATE {invites} SET uses = uses + 1 WHERE token_hash = ?', [$i['token_hash']]);
        return self::get($i['network_id']);
    }

    public static function revokeInvites(string $networkId): void
    {
        Db::run('DELETE FROM {invites} WHERE network_id = ?', [$networkId]);
    }

    public static function openInvites(string $networkId): int
    {
        return (int) Db::value('SELECT COUNT(*) FROM {invites} WHERE network_id = ? AND expires_at >= ?', [$networkId, time()]);
    }

    private static function cleanName(string $name): string
    {
        return mb_substr(trim(preg_replace('/\s+/', ' ', $name) ?? ''), 0, 80) ?: 'Netzwerk';
    }
}
