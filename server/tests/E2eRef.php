<?php
declare(strict_types=1);

/** Referenz des E2E-Verfahrens in PHP (nur für Tests): erzeugt und öffnet Umschläge wie App und Browser. */
final class E2eRef
{
    public static function keypair(): array
    {
        $sk = random_bytes(32);
        return ['sk' => $sk, 'pk' => sodium_crypto_scalarmult_base($sk)];
    }

    private static function gcm(string $key, string $nonce, string $plain): string
    {
        $tag = '';
        $c = openssl_encrypt($plain, 'aes-256-gcm', $key, OPENSSL_RAW_DATA, $nonce, $tag, '', 16);
        return $c . $tag;
    }

    private static function ungcm(string $key, string $nonce, string $data): ?string
    {
        $p = openssl_decrypt(substr($data, 0, -16), 'aes-256-gcm', $key, OPENSSL_RAW_DATA, $nonce, substr($data, -16));
        return $p === false ? null : $p;
    }

    private static function wrapKey(string $shared, string $epk, string $rpk): string
    {
        return hash_hkdf('sha256', $shared, 32, 'mom-watch e2e v1', $epk . $rpk);
    }

    /** @param string[] $pubs rohe 32-Byte-Schlüssel */
    public static function seal(string $plain, array $pubs): string
    {
        $k = random_bytes(32); $n = random_bytes(12);
        $entries = [];
        foreach ($pubs as $p) {
            $e = self::keypair();
            $wn = random_bytes(12);
            $w = self::gcm(self::wrapKey(sodium_crypto_scalarmult($e['sk'], $p), $e['pk'], $p), $wn, $k);
            $entries[] = ['p' => base64_encode($p), 'e' => base64_encode($e['pk']), 'n' => base64_encode($wn), 'w' => base64_encode($w)];
        }
        return json_encode(['v' => 1, 'n' => base64_encode($n), 'c' => base64_encode(self::gcm($k, $n, $plain)), 'k' => $entries]);
    }

    public static function open(string $env, array $kp): ?string
    {
        $j = json_decode($env, true);
        $mine = base64_encode($kp['pk']);
        foreach ($j['k'] as $e) {
            if ($e['p'] !== $mine) continue;
            $epk = base64_decode($e['e']);
            $k = self::ungcm(self::wrapKey(sodium_crypto_scalarmult($kp['sk'], $epk), $epk, $kp['pk']), base64_decode($e['n']), base64_decode($e['w']));
            if ($k === null) return null;
            return self::ungcm($k, base64_decode($j['n']), base64_decode($j['c']));
        }
        return null;
    }

    /** Datei: AES-GCM mit eigenem Schlüssel; Schlüssel und Nonce stehen im Nachrichten-Umschlag. */
    public static function sealFile(string $data): array
    {
        $k = random_bytes(32); $n = random_bytes(12);
        return ['blob' => self::gcm($k, $n, $data), 'key' => base64_encode($k), 'nonce' => base64_encode($n)];
    }

    public static function openFile(string $blob, string $key, string $nonce): ?string
    {
        return self::ungcm(base64_decode($key), base64_decode($nonce), $blob);
    }
}
