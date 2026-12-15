<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Anmeldung:
 *  - Kinder: über das SSO (lib/sso-client.php, Kopplung per Klick oder SSO_URL/SSO_CLIENT_ID/SSO_CLIENT_SECRET).
 *  - Mamas Handy: einmal per Kopplungs-Code verbunden, danach mit einem Geräte-Token (Bearer).
 *  - Knöpfe in ntfy-Meldungen: signierte Links (24 h gültig, nur für eine Person und einen Check-in).
 */
final class Auth
{
    private static bool $ssoLoaded = false;
    /** Gerät der aktuellen API-Anfrage (nach deviceMember). */
    public static ?array $device = null;

    public static function loadSso(): void
    {
        if (self::$ssoLoaded) return;
        self::$ssoLoaded = true;
        foreach (['SSO_URL', 'SSO_CLIENT_ID', 'SSO_CLIENT_SECRET'] as $k) {
            $v = Config::get($k);
            if ($v !== '' && getenv($k) === false) putenv("$k=$v");
        }
        Paths::ensureDataDir();
        if (Paths::weiche() && defined('MW_SSO_FILE') && defined('MW_SSO_STATE')) {
            // Hinter der Weiche: deren Kit und Kopplung je Kanal (dieselbe, die /sso.php der Weiche benutzt)
            require_once (string) MW_SSO_FILE;
            \Sso::$stateDir = (string) MW_SSO_STATE;
        } else {
            require_once MW_ROOT . '/lib/sso-client.php';
            \Sso::$stateDir = Paths::data('sso');
        }
        \Sso::$kitUrl = Config::appUrl() . '/sso.php';
    }

    /** Angemeldetes Familienmitglied (legt es beim ersten Login an) – oder Weiterleitung zum SSO. */
    public static function webMember(): array
    {
        // Nur für die lokalen Tests mit dem eingebauten PHP-Server, nie auf dem Webspace
        if (PHP_SAPI === 'cli-server' && getenv('MW_TEST_SUB')) {
            $u = ['sub' => getenv('MW_TEST_SUB'), 'name' => getenv('MW_TEST_NAME') ?: 'Test', 'email' => '', 'app_roles' => []];
        } else {
            self::loadSso();
            $u = \Sso::guard();
        }
        $m = Db::one('SELECT * FROM {members} WHERE sub = ?', [$u['sub']]);
        $roles = (array) ($u['app_roles'] ?? []);
        if (!$m) {
            // Die allererste Person richtet ein: Verwaltung des Servers und Gründer des ersten Netzwerks.
            // Alle anderen kommen über einen Einladungs-Link in ein Netzwerk (das SSO darf für die App offen sein).
            $first = (int) Db::value("SELECT COUNT(*) FROM {members} WHERE role = 'kind'") === 0;
            $m = Members::create([
                'sub' => $u['sub'],
                'email' => (string) ($u['email'] ?? ''),
                'name' => (string) ($u['name'] ?? '') ?: 'Ich',
                'role' => 'kind',
                'is_admin' => $first || in_array('admin', $roles, true) ? 1 : 0,
            ]);
            if ($first) {
                $fam = Networks::get('familie000000000');
                if ($fam) {
                    Networks::join($fam['id'], $m['id'], 'founder');
                    Db::update('networks', ['created_by' => $m['id']], 'id = ?', [$fam['id']]);
                } else {
                    Networks::create('Familie', $m);
                }
            }
        }
        // SSO-Rolle „admin“ macht zum Verwalter – und nur solange sie besteht. Wer sonst Verwalter ist (die erste Person,
        // oder in System › Verwalter ernannt), bleibt es, bis ein anderer Verwalter das ändert.
        if (in_array('admin', $roles, true)) {
            if (!(int) $m['is_admin']) Db::update('members', ['is_admin' => 1], 'id = ?', [$m['id']]);
            if (!Members::adminViaSso($m['id'])) Kv::set('sso_admin_' . $m['id'], '1');
            $m['is_admin'] = 1;
        } elseif (Members::adminViaSso($m['id'])) {
            Db::run('DELETE FROM {kv} WHERE k = ?', ['sso_admin_' . $m['id']]);
            if ((int) $m['is_admin'] && count(Members::admins()) > 1) {
                Db::update('members', ['is_admin' => 0], 'id = ?', [$m['id']]);
                $m['is_admin'] = 0;
            }
        }
        $email = (string) ($u['email'] ?? '');
        if ($email !== '' && $email !== (string) $m['email']) {   // E-Mail im SSO geändert: für persönliche Einladungen aktuell halten
            Db::update('members', ['email' => $email], 'id = ?', [$m['id']]);
            $m['email'] = $email;
        }
        Db::update('members', ['last_seen_at' => time()], 'id = ?', [$m['id']]);
        return $m;
    }

    // ───────────── Geräte (Mamas App) ─────────────

    public static function createPairCode(string $memberId): string
    {
        Db::run('DELETE FROM {pair_codes} WHERE expires_at < ? OR member_id = ?', [time(), $memberId]);
        $alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
        $code = '';
        for ($i = 0; $i < 6; $i++) $code .= $alphabet[random_int(0, strlen($alphabet) - 1)];
        Db::insert('pair_codes', ['code' => $code, 'member_id' => $memberId, 'expires_at' => time() + 1800]);
        return $code;
    }

    // ───────────── Anmelden aus der App ─────────────

    /** Browser-Seite /app-login/<nonce>: nach der SSO-Anmeldung die Person dem Geheimnis der App zuordnen. */
    public static function approveAppLogin(string $nonce, array $member): void
    {
        $h = hash('sha256', $nonce);
        Db::run('DELETE FROM {app_logins} WHERE expires_at < ? OR nonce_hash = ?', [time(), $h]);
        Db::insert('app_logins', ['nonce_hash' => $h, 'member_id' => $member['id'], 'expires_at' => time() + 600]);
    }

    /** Die App fragt nach: schon angemeldet? Dann einmalig ein Geräte-Token. */
    public static function loginPoll(string $nonce, string $label): ?array
    {
        $h = hash('sha256', $nonce);
        $row = Db::one('SELECT * FROM {app_logins} WHERE nonce_hash = ? AND expires_at >= ?', [$h, time()]);
        if (!$row || !$row['member_id']) return null;
        Db::run('DELETE FROM {app_logins} WHERE nonce_hash = ?', [$h]);
        return self::newDevice($row['member_id'], $label);
    }

    private static function newDevice(string $memberId, string $label): array
    {
        $token = bin2hex(random_bytes(32));
        Db::insert('devices', ['id' => Db::id(), 'member_id' => $memberId, 'token_hash' => hash('sha256', $token),
            'label' => mb_substr($label, 0, 80), 'created_at' => time(), 'last_seen_at' => time()]);
        return ['token' => $token, 'member' => Members::get($memberId)];
    }

    /** Ein neues Gerät für eine Person (z. B. ein Browser im Fokus Mode). */
    public static function deviceFor(string $memberId, string $label): array
    {
        return self::newDevice($memberId, $label);
    }

    /** @return array{token: string, member: array}|null */
    public static function pair(string $code, string $label): ?array
    {
        $code = strtoupper((string) preg_replace('/[^A-Za-z0-9]/', '', $code));   // eingefügt mit Leerzeichen oder Bindestrich: egal
        $row = Db::one('SELECT * FROM {pair_codes} WHERE code = ? AND expires_at >= ?', [$code, time()]);
        if (!$row) return null;
        Db::run('DELETE FROM {pair_codes} WHERE code = ?', [$code]);
        return self::newDevice($row['member_id'], $label);
    }

    public static function deviceMember(): ?array
    {
        $h = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
        if (!preg_match('/^Bearer\s+([a-f0-9]{64})$/i', trim($h), $m)) return null;
        $dev = Db::one('SELECT * FROM {devices} WHERE token_hash = ?', [hash('sha256', strtolower($m[1]))]);
        if (!$dev) return null;
        self::$device = $dev;
        Db::update('devices', ['last_seen_at' => time()], 'id = ?', [$dev['id']]);
        Db::update('members', ['last_seen_at' => time()], 'id = ?', [$dev['member_id']]);
        return Members::get($dev['member_id']);
    }

    // ───────────── signierte Aktions-Links (ntfy-Knöpfe) ─────────────

    public static function actionUrl(string $memberId, string $checkinId, string $action): string
    {
        $data = self::b64u(json_encode([$memberId, $checkinId, $action, time() + 86400]));
        return Config::appUrl() . '/a/' . $data . '.' . self::b64u(hash_hmac('sha256', 'action:' . $data, Config::secret(), true));
    }

    /** @return array{0: string, 1: string, 2: string}|null  [member_id, checkin_id, action] */
    public static function verifyAction(string $token): ?array
    {
        if (!preg_match('/^([A-Za-z0-9_-]+)\.([A-Za-z0-9_-]+)$/', $token, $m)) return null;
        $sig = self::b64u(hash_hmac('sha256', 'action:' . $m[1], Config::secret(), true));
        if (!hash_equals($sig, $m[2])) return null;
        $d = json_decode((string) base64_decode(strtr($m[1], '-_', '+/')), true);
        if (!is_array($d) || count($d) !== 4 || (int) $d[3] < time()) return null;
        return [(string) $d[0], (string) $d[1], (string) $d[2]];
    }

    // ───────────── CSRF für Formulare der Web-App ─────────────

    public static function csrf(array $member): string
    {
        return self::b64u(hash_hmac('sha256', 'csrf:' . $member['id'] . ':' . ($member['sub'] ?? ''), Config::secret(), true));
    }

    public static function checkCsrf(array $member): bool
    {
        return hash_equals(self::csrf($member), (string) ($_POST['csrf'] ?? ''));
    }

    private static function b64u(string $bin): string { return rtrim(strtr(base64_encode($bin), '+/', '-_'), '='); }
}
