<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Push an die Android-App über Firebase Cloud Messaging (HTTP v1). Kostenlos (Firebase „Spark“).
 * Braucht den Dienstkonto-Schlüssel des Firebase-Projekts in data/firebase-service-account.json
 * (in der App unter Einstellungen › Technik hochladen). Ohne Schlüssel ist FCM einfach aus.
 */
final class Fcm
{
    /** Für Tests: fn(array $message): array{ok: bool, gone: bool, detail: string} */
    public static $transport = null;

    public static function file(): string { return Paths::data('firebase-service-account.json'); }

    public static function account(): ?array
    {
        if (!is_file(self::file())) return null;
        $a = json_decode((string) file_get_contents(self::file()), true);
        return is_array($a) && !empty($a['private_key']) && !empty($a['client_email']) && !empty($a['project_id']) ? $a : null;
    }

    public static function enabled(): bool { return self::$transport !== null || self::account() !== null; }

    /** Prüft und speichert einen hochgeladenen Schlüssel. Gibt eine Fehlermeldung zurück oder null. */
    public static function saveAccount(string $json): ?string
    {
        $a = json_decode(trim($json), true);
        if (!is_array($a) || ($a['type'] ?? '') !== 'service_account' || empty($a['private_key']) || empty($a['project_id'])) {
            return 'Das ist keine Dienstkonto-JSON-Datei von Firebase.';
        }
        if (!openssl_pkey_get_private($a['private_key'])) return 'Der private Schlüssel in der Datei ist ungültig.';
        Paths::ensureDataDir();
        if (file_put_contents(self::file(), json_encode($a), LOCK_EX) === false) return 'Konnte nicht gespeichert werden.';
        @chmod(self::file(), 0600);
        foreach (glob(Paths::data('fcm-access-token*.json')) ?: [] as $f) @unlink($f);
        Kv::set('fcm_client_try', '0');
        self::discoverClient(true);
        return null;
    }

    // ───────────── Werte für die App (öffentlich, kein Geheimnis) ─────────────

    public const PACKAGE = 'at.momwatch.mom_watch';

    /**
     * Was die App zum Anmelden bei Firebase braucht: projectId, appId, apiKey, senderId.
     * Kommt aus dem Firebase-Projekt (automatisch über den Dienstkonto-Schlüssel) oder aus einer eingefügten google-services.json.
     */
    public static function clientConfig(): ?array
    {
        $c = json_decode((string) (Kv::get('fcm_client') ?? ''), true);
        if (is_array($c) && !empty($c['apiKey']) && !empty($c['appId']) && !empty($c['senderId']) && !empty($c['projectId'])) return $c;
        if (self::account()) {
            $c = self::discoverClient();
            if ($c) return $c;
        }
        return null;
    }

    /** Liest google-services.json (aus der Firebase-Konsole) und speichert die App-Werte. Fehlertext oder null. */
    public static function saveClientJson(string $json): ?string
    {
        $c = self::parseGoogleServices(json_decode(trim($json), true));
        if (!$c) return 'Das ist keine google-services.json mit einer Android-App.';
        Kv::set('fcm_client', json_encode($c));
        return null;
    }

    private static function parseGoogleServices($g): ?array
    {
        if (!is_array($g) || empty($g['project_info']['project_id']) || empty($g['client'])) return null;
        $pick = null;
        foreach ((array) $g['client'] as $cl) {
            if (($cl['client_info']['android_client_info']['package_name'] ?? '') === self::PACKAGE) { $pick = $cl; break; }
            $pick ??= $cl;
        }
        $c = ['projectId' => (string) $g['project_info']['project_id'], 'senderId' => (string) ($g['project_info']['project_number'] ?? ''),
            'appId' => (string) ($pick['client_info']['mobilesdk_app_id'] ?? ''), 'apiKey' => (string) ($pick['api_key'][0]['current_key'] ?? ''),
            'package' => (string) ($pick['client_info']['android_client_info']['package_name'] ?? '')];
        return $c['senderId'] !== '' && $c['appId'] !== '' && $c['apiKey'] !== '' ? $c : null;
    }

    /**
     * Holt die App-Werte mit dem Dienstkonto aus dem Firebase-Projekt (Firebase Management API).
     * Gibt es noch keine Android-App im Projekt, wird sie angelegt. Höchstens alle 10 Minuten ein Versuch.
     */
    public static function discoverClient(bool $force = false): ?array
    {
        $acc = self::account();
        if (!$acc) return null;
        if (!$force && (int) (Kv::get('fcm_client_try') ?? 0) > time() - 600) return null;
        Kv::set('fcm_client_try', (string) time());
        $token = self::accessToken($acc, 'https://www.googleapis.com/auth/cloud-platform');
        if (!$token) { Kv::set('fcm_client_error', 'Kein Zugriffstoken von Google.'); return null; }
        $base = 'https://firebase.googleapis.com/v1beta1/projects/' . rawurlencode($acc['project_id']);
        $h = ['Authorization: Bearer ' . $token, 'Content-Type: application/json'];
        [$code, $body] = self::get($base . '/androidApps?pageSize=100', $h);
        $apps = json_decode((string) $body, true)['apps'] ?? [];
        if ($code !== 200) { Kv::set('fcm_client_error', "Firebase-Projekt nicht lesbar (HTTP $code)."); return null; }
        $app = null;
        foreach ($apps as $a) if (($a['packageName'] ?? '') === self::PACKAGE) $app = $a;
        if (!$app) {
            // Android-App im Projekt anlegen (dauert ein paar Sekunden)
            [$code, $body] = self::http($base . '/androidApps', json_encode(['packageName' => self::PACKAGE, 'displayName' => 'Mom Watch']), $h);
            if ($code < 200 || $code >= 300) { Kv::set('fcm_client_error', "Android-App fehlt im Firebase-Projekt und konnte nicht angelegt werden (HTTP $code). Bitte in der Firebase-Konsole „App hinzufügen › Android“ mit " . self::PACKAGE . '.'); return null; }
            for ($i = 0; $i < 6 && !$app; $i++) {
                sleep(2);
                [, $body] = self::get($base . '/androidApps?pageSize=100', $h);
                foreach (json_decode((string) $body, true)['apps'] ?? [] as $a) if (($a['packageName'] ?? '') === self::PACKAGE) $app = $a;
            }
            if (!$app) { Kv::set('fcm_client_error', 'Android-App wird gerade angelegt. Bitte in einer Minute noch einmal.'); Kv::set('fcm_client_try', '0'); return null; }
        }
        [$code, $body] = self::get('https://firebase.googleapis.com/v1beta1/' . $app['name'] . '/config', $h);
        $file = json_decode((string) $body, true)['configFileContents'] ?? '';
        $c = self::parseGoogleServices(json_decode((string) base64_decode($file), true));
        if (!$c) { Kv::set('fcm_client_error', "App-Werte nicht lesbar (HTTP $code)."); return null; }
        Kv::set('fcm_client', json_encode($c));
        Kv::set('fcm_client_error', '');
        return $c;
    }

    /** @return array{0: int, 1: string|false} */
    private static function get(string $url, array $headers): array
    {
        $ch = curl_init($url);
        curl_setopt_array($ch, [CURLOPT_HTTPHEADER => $headers, CURLOPT_RETURNTRANSFER => true, CURLOPT_CONNECTTIMEOUT => 5, CURLOPT_TIMEOUT => 10]);
        $res = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);
        return [$code, $res];
    }

    /**
     * Daten-Nachricht an ein Gerät. Die App zeigt sie selbst an (laut als Alarm oder normal).
     * @return array{ok: bool, gone: bool, detail: string}  gone = Token ungültig, Gerät entfernen
     */
    public static function send(string $token, array $data): array
    {
        $message = ['message' => [
            'token' => $token,
            'data' => array_map('strval', $data),
            'android' => ['priority' => 'HIGH', 'ttl' => '3600s'],
        ]];
        if (self::$transport) return (self::$transport)($message);
        $acc = self::account();
        if (!$acc) return ['ok' => false, 'gone' => false, 'detail' => 'FCM nicht eingerichtet'];
        $access = self::accessToken($acc);
        if (!$access) return ['ok' => false, 'gone' => false, 'detail' => 'kein Zugriffstoken von Google'];
        [$code, $body] = self::http('https://fcm.googleapis.com/v1/projects/' . rawurlencode($acc['project_id']) . '/messages:send',
            json_encode($message, JSON_UNESCAPED_UNICODE), ['Content-Type: application/json', 'Authorization: Bearer ' . $access]);
        if ($code >= 200 && $code < 300) return ['ok' => true, 'gone' => false, 'detail' => "HTTP $code"];
        $gone = $code === 404 || str_contains((string) $body, 'UNREGISTERED') || str_contains((string) $body, 'INVALID_ARGUMENT') && str_contains((string) $body, 'token');
        return ['ok' => false, 'gone' => $gone, 'detail' => "HTTP $code " . mb_substr((string) $body, 0, 150)];
    }

    private static function accessToken(array $acc, string $scope = 'https://www.googleapis.com/auth/firebase.messaging'): ?string
    {
        $cache = Paths::data($scope === 'https://www.googleapis.com/auth/firebase.messaging' ? 'fcm-access-token.json' : 'fcm-access-token-' . substr(sha1($scope), 0, 8) . '.json');
        $c = is_file($cache) ? json_decode((string) file_get_contents($cache), true) : null;
        if (is_array($c) && ($c['exp'] ?? 0) > time() + 60) return $c['token'];

        $now = time();
        $tokenUri = $acc['token_uri'] ?? 'https://oauth2.googleapis.com/token';
        $b64 = static fn(string $s) => rtrim(strtr(base64_encode($s), '+/', '-_'), '=');
        $head = $b64(json_encode(['alg' => 'RS256', 'typ' => 'JWT']));
        $claims = $b64(json_encode(['iss' => $acc['client_email'], 'scope' => $scope,
            'aud' => $tokenUri, 'iat' => $now, 'exp' => $now + 3600]));
        if (!openssl_sign("$head.$claims", $sig, $acc['private_key'], OPENSSL_ALGO_SHA256)) return null;
        $jwt = "$head.$claims." . $b64($sig);
        [$code, $body] = self::http($tokenUri, http_build_query(['grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer', 'assertion' => $jwt]),
            ['Content-Type: application/x-www-form-urlencoded']);
        $r = json_decode((string) $body, true);
        if ($code !== 200 || empty($r['access_token'])) {
            error_log('Mom Watch FCM token: HTTP ' . $code . ' ' . mb_substr((string) $body, 0, 200));
            return null;
        }
        @file_put_contents($cache, json_encode(['token' => $r['access_token'], 'exp' => $now + (int) ($r['expires_in'] ?? 3600)]), LOCK_EX);
        @chmod($cache, 0600);
        return $r['access_token'];
    }

    /** @return array{0: int, 1: string|false} */
    private static function http(string $url, string $body, array $headers): array
    {
        $ch = curl_init($url);
        curl_setopt_array($ch, [CURLOPT_POST => true, CURLOPT_POSTFIELDS => $body, CURLOPT_HTTPHEADER => $headers,
            CURLOPT_RETURNTRANSFER => true, CURLOPT_CONNECTTIMEOUT => 5, CURLOPT_TIMEOUT => 10]);
        $res = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);
        return [$code, $res];
    }
}
