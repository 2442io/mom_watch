<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Web-Push für die Web-App (PWA), vor allem für iPhones ohne Mom-Watch-App: Safari ab iOS 16.4 bekommt Push,
 * wenn die Seite über „Zum Home-Bildschirm“ als App installiert ist. Funktioniert genauso in Chrome, Edge, Firefox.
 *
 * Ohne Bibliotheken und ohne Konfiguration: Der Server erzeugt sein VAPID-Schlüsselpaar (P-256) beim ersten Bedarf
 * selbst und legt den privaten Schlüssel verschlüsselt (Vault) in der Tabelle kv ab. Die Nachricht wird nach
 * RFC 8291 (aes128gcm) für das einzelne Gerät verschlüsselt, der Push-Dienst (Apple, Google, Mozilla) sieht nur
 * Datenmüll. Die Anmeldung beim Push-Dienst ist ein ES256-JWT nach RFC 8292.
 */
final class WebPush
{
    /** Für Tests: fn(string $endpoint, array $headers, string $body): array{code: int, detail: string} */
    public static $transport = null;

    /** Nur echte Push-Dienste, damit der Server nicht als Werkzeug für Anfragen an beliebige Adressen dient. */
    private const HOSTS = ['web.push.apple.com', 'fcm.googleapis.com', 'updates.push.services.mozilla.com', 'push.services.mozilla.com', '.notify.windows.com'];
    /** DER-Kopf eines unkomprimierten P-256-Schlüssels (SubjectPublicKeyInfo), danach folgen 65 Bytes 0x04‖X‖Y. */
    private const SPKI = '3059301306072a8648ce3d020106082a8648ce3d030107034200';

    // ───────────── Schlüssel ─────────────

    /** Öffentlicher VAPID-Schlüssel (base64url, 65 Bytes), den der Browser beim Abonnieren braucht. */
    public static function publicKey(): string
    {
        return self::b64u(self::vapid()['pub']);
    }

    /** @return array{pem: string, pub: string} */
    private static function vapid(): array
    {
        static $k = null;
        if ($k !== null) return $k;
        $stored = Kv::get('webpush_vapid');
        $pem = $stored !== null ? Vault::open($stored) : '';
        $key = $pem !== '' ? openssl_pkey_get_private($pem) : false;
        if ($key === false) {
            [$key, $pem] = self::newKey();
            Kv::set('webpush_vapid', Vault::seal($pem));
            // zwei gleichzeitige Anfragen: die gespeicherte Fassung gilt
            $again = Vault::open((string) Kv::get('webpush_vapid'));
            if ($again !== $pem && ($k2 = openssl_pkey_get_private($again)) !== false) { $key = $k2; $pem = $again; }
        }
        return $k = ['pem' => $pem, 'pub' => self::rawPublic($key)];
    }

    /** @return array{0: \OpenSSLAsymmetricKey, 1: string} */
    private static function newKey(): array
    {
        $key = openssl_pkey_new(['private_key_type' => OPENSSL_KEYTYPE_EC, 'curve_name' => 'prime256v1']);
        if ($key === false) throw new \RuntimeException('OpenSSL kann keinen P-256-Schlüssel erzeugen.');
        openssl_pkey_export($key, $pem);
        return [$key, (string) $pem];
    }

    private static function rawPublic(\OpenSSLAsymmetricKey $key): string
    {
        $ec = openssl_pkey_get_details($key)['ec'];
        return "\x04" . str_pad($ec['x'], 32, "\0", STR_PAD_LEFT) . str_pad($ec['y'], 32, "\0", STR_PAD_LEFT);
    }

    private static function publicFromRaw(string $raw): \OpenSSLAsymmetricKey|false
    {
        $pem = "-----BEGIN PUBLIC KEY-----\n" . chunk_split(base64_encode(hex2bin(self::SPKI) . $raw), 64, "\n") . "-----END PUBLIC KEY-----\n";
        return openssl_pkey_get_public($pem);
    }

    // ───────────── Abos ─────────────

    public static function allowedEndpoint(string $url): bool
    {
        if (strlen($url) > 1000 || !str_starts_with($url, 'https://')) return false;
        $host = strtolower((string) parse_url($url, PHP_URL_HOST));
        foreach (self::HOSTS as $h) {
            if ($h[0] === '.' ? str_ends_with($host, $h) : $host === $h) return true;
        }
        return false;
    }

    /** Abo eines Browsers speichern. @return string|null Fehlertext */
    public static function subscribe(array $member, string $endpoint, string $p256dh, string $auth, string $label): ?string
    {
        if (!self::allowedEndpoint($endpoint)) return 'Unbekannter Push-Dienst.';
        $pub = self::unb64u($p256dh);
        $sec = self::unb64u($auth);
        if ($pub === null || strlen($pub) !== 65 || $pub[0] !== "\x04" || self::publicFromRaw($pub) === false) return 'Ungültiger Schlüssel.';
        if ($sec === null || strlen($sec) !== 16) return 'Ungültiger Schlüssel.';
        $id = substr(hash('sha256', $endpoint), 0, 16);
        $row = ['member_id' => $member['id'], 'endpoint' => $endpoint, 'p256dh' => $p256dh, 'auth' => $auth,
            'label' => mb_substr($label, 0, 80), 'fails' => 0];
        if (Db::value('SELECT COUNT(*) FROM {webpush} WHERE id = ?', [$id])) Db::update('webpush', $row, 'id = ?', [$id]);
        else Db::insert('webpush', $row + ['id' => $id, 'created_at' => time()]);
        return null;
    }

    public static function unsubscribe(array $member, string $idOrEndpoint): void
    {
        $id = strlen($idOrEndpoint) === 16 ? $idOrEndpoint : substr(hash('sha256', $idOrEndpoint), 0, 16);
        Db::run('DELETE FROM {webpush} WHERE id = ? AND member_id = ?', [$id, $member['id']]);
    }

    public static function of(string $memberId): array
    {
        return Db::all('SELECT id, label, created_at, last_ok_at, fails FROM {webpush} WHERE member_id = ? ORDER BY created_at', [$memberId]);
    }

    public static function has(string $memberId): bool
    {
        return (int) Db::value('SELECT COUNT(*) FROM {webpush} WHERE member_id = ?', [$memberId]) > 0;
    }

    // ───────────── Senden ─────────────

    /**
     * Meldung an alle Web-App-Geräte einer Person. Abgemeldete Geräte (404/410) werden entfernt.
     * @param array{title: string, body: string, url?: string, tag?: string, alarm?: bool} $note
     */
    public static function sendTo(array $member, array $note): bool
    {
        $subs = Db::all('SELECT * FROM {webpush} WHERE member_id = ?', [$member['id']]);
        $any = false;
        foreach ($subs as $s) {
            $r = self::send($s, $note);
            if ($r['code'] === 404 || $r['code'] === 410) {
                Db::run('DELETE FROM {webpush} WHERE id = ?', [$s['id']]);
            } elseif ($r['code'] >= 200 && $r['code'] < 300) {
                Db::update('webpush', ['last_ok_at' => time(), 'fails' => 0], 'id = ?', [$s['id']]);
                $any = true;
            } else {
                Db::update('webpush', ['fails' => (int) $s['fails'] + 1], 'id = ?', [$s['id']]);
            }
            Notify::logPublic($member, $note['checkin'] ?? null, (string) ($note['type'] ?? 'webpush'), $r['code'] >= 200 && $r['code'] < 300, 'webpush: ' . $r['detail']);
        }
        return $any;
    }

    /** @return array{code: int, detail: string} */
    public static function send(array $sub, array $note): array
    {
        $alarm = !empty($note['alarm']);
        $payload = json_encode([
            'title' => mb_substr((string) $note['title'], 0, 120),
            'body' => mb_substr((string) $note['body'], 0, 600),
            'url' => (string) ($note['url'] ?? ''),
            'tag' => (string) ($note['tag'] ?? ''),
            'alarm' => $alarm,
        ], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        try {
            $body = self::encrypt($payload, (string) self::unb64u($sub['p256dh']), (string) self::unb64u($sub['auth']));
        } catch (\Throwable $e) {
            return ['code' => 0, 'detail' => 'Verschlüsselung: ' . $e->getMessage()];
        }
        $headers = [
            'Authorization' => 'vapid t=' . self::jwt($sub['endpoint']) . ', k=' . self::publicKey(),
            'Content-Encoding' => 'aes128gcm',
            'Content-Type' => 'application/octet-stream',
            'TTL' => $alarm ? '86400' : '43200',
            'Urgency' => $alarm ? 'high' : 'normal',
        ];
        if (!empty($note['tag']) && preg_match('/^[A-Za-z0-9_-]{1,32}$/', (string) $note['tag'])) $headers['Topic'] = $note['tag'];
        return self::post($sub['endpoint'], $headers, $body);
    }

    /** @return array{code: int, detail: string} */
    private static function post(string $url, array $headers, string $body): array
    {
        if (self::$transport) return (self::$transport)($url, $headers, $body);
        $h = [];
        foreach ($headers as $k => $v) $h[] = "$k: $v";
        $ch = curl_init($url);
        curl_setopt_array($ch, [CURLOPT_POST => true, CURLOPT_POSTFIELDS => $body, CURLOPT_HTTPHEADER => $h, CURLOPT_RETURNTRANSFER => true,
            CURLOPT_CONNECTTIMEOUT => 5, CURLOPT_TIMEOUT => 10, CURLOPT_FOLLOWLOCATION => false]);
        $res = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $err = curl_error($ch);
        curl_close($ch);
        if ($res === false) return ['code' => 0, 'detail' => 'curl: ' . $err];
        return ['code' => $code, 'detail' => "HTTP $code" . ($code >= 400 ? ' ' . mb_substr(trim((string) $res), 0, 120) : '')];
    }

    // ───────────── Kryptografie ─────────────

    /** VAPID-Anmeldung (RFC 8292): ES256-JWT für den Ursprung des Push-Dienstes, 12 h gültig. */
    public static function jwt(string $endpoint, ?int $now = null): string
    {
        $p = parse_url($endpoint);
        $aud = $p['scheme'] . '://' . $p['host'] . (isset($p['port']) ? ':' . $p['port'] : '');
        $app = Config::appUrl();
        // Apple verlangt eine echte https-Adresse oder mailto: als Kontakt
        $sub = str_starts_with($app, 'https://') && !preg_match('#^https://(localhost|127\.)#', $app) ? $app : 'mailto:push@mom-watch.invalid';
        $head = self::b64u('{"typ":"JWT","alg":"ES256"}');
        $claims = self::b64u(json_encode(['aud' => $aud, 'exp' => ($now ?? time()) + 12 * 3600, 'sub' => $sub], JSON_UNESCAPED_SLASHES));
        $key = openssl_pkey_get_private(self::vapid()['pem']);
        if (!openssl_sign("$head.$claims", $der, $key, OPENSSL_ALGO_SHA256)) throw new \RuntimeException('Signieren fehlgeschlagen.');
        return "$head.$claims." . self::b64u(self::derToRaw($der));
    }

    /**
     * Nachricht für ein Gerät verschlüsseln (RFC 8291, Content-Encoding aes128gcm, ein Datensatz).
     * $uaPublic = p256dh des Browsers (65 Bytes), $authSecret = auth (16 Bytes).
     */
    public static function encrypt(string $plain, string $uaPublic, string $authSecret, ?string $salt = null, ?\OpenSSLAsymmetricKey $ephemeral = null): string
    {
        $peer = self::publicFromRaw($uaPublic);
        if ($peer === false) throw new \RuntimeException('Schlüssel des Geräts ungültig');
        $as = $ephemeral ?? self::newKey()[0];
        $asPublic = self::rawPublic($as);
        $shared = openssl_pkey_derive($peer, $as, 32);
        if ($shared === false) throw new \RuntimeException('ECDH fehlgeschlagen');
        $ikm = hash_hkdf('sha256', $shared, 32, "WebPush: info\0" . $uaPublic . $asPublic, $authSecret);
        $salt ??= random_bytes(16);
        $cek = hash_hkdf('sha256', $ikm, 16, "Content-Encoding: aes128gcm\0", $salt);
        $nonce = hash_hkdf('sha256', $ikm, 12, "Content-Encoding: nonce\0", $salt);
        $ct = openssl_encrypt($plain . "\x02", 'aes-128-gcm', $cek, OPENSSL_RAW_DATA, $nonce, $tag);
        if ($ct === false) throw new \RuntimeException('AES-GCM fehlgeschlagen');
        return $salt . pack('N', 4096) . chr(65) . $asPublic . $ct . $tag;
    }

    /** ECDSA-Signatur von DER (SEQUENCE{r, s}) in 64 Bytes r‖s, wie JWT sie will. */
    private static function derToRaw(string $der): string
    {
        $o = 2 + (ord($der[1]) & 0x80 ? (ord($der[1]) & 0x7f) : 0);
        $out = '';
        for ($i = 0; $i < 2; $i++) {
            $len = ord($der[$o + 1]);
            $int = ltrim(substr($der, $o + 2, $len), "\0");
            $out .= str_pad($int, 32, "\0", STR_PAD_LEFT);
            $o += 2 + $len;
        }
        return $out;
    }

    public static function b64u(string $bin): string { return rtrim(strtr(base64_encode($bin), '+/', '-_'), '='); }

    public static function unb64u(string $s): ?string
    {
        $r = base64_decode(strtr($s, '-_', '+/') . str_repeat('=', (4 - strlen($s) % 4) % 4), true);
        return $r === false ? null : $r;
    }
}
