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
        foreach (['network_members', 'invites', 'pending_invites', 'checkin_networks'] as $t) Db::run("DELETE FROM {{$t}} WHERE network_id = ?", [$id]);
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
        // Offene persönliche Einladungen in dieses Netzwerk sind damit erledigt
        $email = strtolower((string) (Members::get($memberId)['email'] ?? ''));
        Db::run("DELETE FROM {pending_invites} WHERE network_id = ? AND (member_id = ? OR (email <> '' AND email = ?))", [$networkId, $memberId, $email]);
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

    /**
     * Eine Verwaltungs-Aktion (Web und App nutzen dieselben Regeln).
     * Zurück: ['msg' => Text] und je nach Aktion 'token' (Einladung), 'code'+'for' (Kopplung), 'gone' (Netzwerk verlassen/gelöscht).
     * Gründer: alles. Moderator: einladen, Mama anlegen/koppeln, einfache Mitglieder entfernen. Mitglied: nur verlassen.
     */
    public static function act(array $n, array $me, string $do, array $p): array
    {
        $id = (string) ($p['id'] ?? $p['member'] ?? '');
        $role = self::role($n['id'], $me['id']);
        if ($role === null) return ['error' => 'Kein Mitglied'];
        if ($do === 'leave') {
            if ($role === 'founder') return ['error' => 'Als Gründer kannst du nicht austreten, nur das Netzwerk löschen.'];
            self::remove($n['id'], $me['id']);
            return ['msg' => 'Du hast „' . $n['name'] . '“ verlassen.', 'gone' => true];
        }
        if (!self::canManage($n['id'], $me)) return ['error' => 'Das dürfen nur Gründer und Moderatoren.'];
        $isFounder = $role === 'founder';
        $mamaHere = static function () use ($id, $n): ?array {
            $t = Members::get($id);
            return $t && $t['role'] === 'mama' && self::role($n['id'], $id) !== null ? $t : null;
        };
        switch ($do) {
            case 'invite':
                return ['msg' => 'Einladungs-Link erstellt.', 'token' => self::invite($n['id'], $me)];
            case 'invite_email':
                return self::inviteEmail($n, $me, (string) ($p['email'] ?? ''));
            case 'revoke':
                self::revokeInvites($n['id']);
                return ['msg' => 'Alle Einladungs-Links sind ungültig.'];
            case 'rename':
                if (!$isFounder) return ['error' => 'Nur der Gründer kann umbenennen.'];
                self::rename($n['id'], (string) ($p['name'] ?? ''));
                return ['msg' => 'Gespeichert.'];
            case 'role':
                if (!$isFounder) return ['error' => 'Nur der Gründer vergibt Rollen.'];
                self::setRole($n['id'], $id, (string) ($p['role'] ?? 'member'));
                return ['msg' => 'Rolle geändert.'];
            case 'remove':
                $r = self::role($n['id'], $id);
                if ($r === null || $r === 'founder' || $id === $me['id'] || (!$isFounder && $r !== 'member')) return ['error' => 'Das geht nicht.'];
                self::remove($n['id'], $id);
                return ['msg' => 'Entfernt.'];
            case 'add_mama':
                $m = Members::create(['name' => $p['name'] ?? 'Mama', 'phone' => $p['phone'] ?? '', 'role' => 'mama']);
                self::join($n['id'], $m['id']);
                return ['msg' => 'Angelegt.', 'code' => Auth::createPairCode($m['id']), 'for' => $m['id']];
            case 'pair':
                if (!$mamaHere()) return ['error' => 'Nicht gefunden.'];
                return ['msg' => 'Code erstellt.', 'code' => Auth::createPairCode($id), 'for' => $id];
            case 'edit':
                if (!$mamaHere()) return ['error' => 'Nicht gefunden.'];
                Members::update($id, ['name' => $p['name'] ?? '', 'phone' => $p['phone'] ?? '']);
                return ['msg' => 'Gespeichert.'];
            case 'unpair':
                $owner = (string) Db::value('SELECT member_id FROM {devices} WHERE id = ?', [$id]);
                $t = Members::get($owner);
                if (!$t || $t['role'] !== 'mama' || self::role($n['id'], $owner) === null) return ['error' => 'Nicht gefunden.'];
                Db::run('DELETE FROM {devices} WHERE id = ?', [$id]);
                return ['msg' => 'Handy entkoppelt.'];
            case 'delete':
                if (!$isFounder) return ['error' => 'Nur der Gründer kann löschen.'];
                self::delete($n['id']);
                return ['msg' => 'Netzwerk gelöscht.', 'gone' => true];
        }
        return ['error' => 'Unbekannte Aktion'];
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
        Db::run('DELETE FROM {pending_invites} WHERE network_id = ?', [$networkId]);
    }

    // ───────────── Persönliche Einladungen (erscheinen direkt in der App) ─────────────

    /**
     * Lädt eine E-Mail-Adresse ein. Hat die Person schon ein Konto, sieht sie die Einladung sofort in der App
     * (und bekommt eine Meldung), sonst sobald sie sich mit dieser Adresse registriert und anmeldet.
     * Zusätzlich gibt es einen Link zum Weiterschicken.
     */
    public static function inviteEmail(array $n, array $by, string $email): array
    {
        $email = strtolower(trim($email));
        if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 254) return ['error' => 'Bitte eine gültige E-Mail-Adresse eingeben.'];
        $m = Db::one('SELECT * FROM {members} WHERE LOWER(email) = ?', [$email]);
        if ($m && self::role($n['id'], $m['id']) !== null) return ['error' => ($m['name'] ?: $email) . ' ist schon in „' . $n['name'] . '“.'];
        Db::run('DELETE FROM {pending_invites} WHERE network_id = ? AND (email = ?' . ($m ? ' OR member_id = ?' : '') . ')', $m ? [$n['id'], $email, $m['id']] : [$n['id'], $email]);
        Db::run('DELETE FROM {pending_invites} WHERE expires_at < ?', [time()]);
        Db::insert('pending_invites', ['id' => Db::id(), 'network_id' => $n['id'], 'created_by' => $by['id'], 'email' => $email,
            'member_id' => $m['id'] ?? null, 'created_at' => time(), 'expires_at' => time() + 30 * 86400]);
        if ($m) {
            try {
                Notify::send($m, ['type' => 'invite', 'priority' => 3, 'title' => '✉️ Einladung von ' . $by['name'],
                    'body' => 'Du bist eingeladen in „' . $n['name'] . '“. Öffne Mom Watch zum Annehmen.']);
            } catch (\Throwable) {
                // Die Einladung steht trotzdem in der App
            }
        }
        return ['msg' => $m
            ? 'Eingeladen. ' . ($m['name'] ?: $email) . ' sieht die Einladung jetzt in der App.'
            : 'Eingeladen. Sobald sich ' . $email . ' registriert und anmeldet, steht die Einladung in der App. Du kannst zusätzlich den Link schicken.',
            'token' => self::invite($n['id'], $by), 'known' => (bool) $m];
    }

    /** Merkt sich eine Link-Einladung für eine angemeldete Person, damit sie auch in der App erscheint. */
    public static function remember(array $invite, array $me): void
    {
        if (self::role($invite['network_id'], $me['id']) !== null) return;
        if (Db::value('SELECT COUNT(*) FROM {pending_invites} WHERE network_id = ? AND member_id = ?', [$invite['network_id'], $me['id']])) return;
        Db::insert('pending_invites', ['id' => Db::id(), 'network_id' => $invite['network_id'], 'created_by' => $invite['created_by'], 'email' => '',
            'member_id' => $me['id'], 'created_at' => time(), 'expires_at' => (int) $invite['expires_at']]);
    }

    /** Offene Einladungen für mich (per Konto oder per E-Mail-Adresse). */
    public static function pendingFor(array $me): array
    {
        $email = strtolower(trim((string) ($me['email'] ?? '')));
        $rows = Db::all("SELECT p.id, p.network_id, p.created_at, p.expires_at, n.name AS network_name, m.name AS by_name
            FROM {pending_invites} p JOIN {networks} n ON n.id = p.network_id LEFT JOIN {members} m ON m.id = p.created_by
            WHERE p.expires_at >= ? AND (p.member_id = ? OR (p.email <> '' AND p.email = ?)) ORDER BY p.created_at DESC", [time(), $me['id'], $email]);
        $seen = [];
        $out = [];
        foreach ($rows as $r) {
            if (isset($seen[$r['network_id']]) || self::role($r['network_id'], $me['id']) !== null) continue;
            $seen[$r['network_id']] = true;
            $out[] = $r;
        }
        return $out;
    }

    /** Annehmen oder ablehnen. Zurück: Netzwerk (angenommen), [] (abgelehnt) oder null (gibt es nicht). */
    public static function answer(string $id, array $me, bool $accept): ?array
    {
        $p = null;
        foreach (self::pendingFor($me) as $r) if ($r['id'] === $id) $p = $r;
        if (!$p) return null;
        if (!$accept) {
            $email = strtolower((string) ($me['email'] ?? ''));
            Db::run("DELETE FROM {pending_invites} WHERE network_id = ? AND (member_id = ? OR (email <> '' AND email = ?))", [$p['network_id'], $me['id'], $email]);
            return [];
        }
        self::join($p['network_id'], $me['id']);
        return self::get($p['network_id']);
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
