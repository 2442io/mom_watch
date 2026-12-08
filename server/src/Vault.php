<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Verschlüsselt Chat-Nachrichten und -Dateien, bevor sie in Datenbank bzw. Datenordner landen (libsodium secretbox).
 * Der Schlüssel liegt im Datenordner des Kanals (vault.key, nur für den Server lesbar), nicht in der Datenbank:
 * Eine gestohlene Datenbank-Sicherung allein verrät also keine Nachrichten. Geht der Schlüssel verloren, sind die
 * Nachrichten nicht mehr lesbar – vault.key gehört deshalb in jede Sicherung des Datenordners.
 */
final class Vault
{
    private const PREFIX = 'v1:';

    private static function file(): string { return Paths::data('vault.key'); }

    private static function key(): string
    {
        static $key = null;
        if ($key !== null) return $key;
        $raw = @file_get_contents(self::file());
        if (is_string($raw) && strlen($raw) === SODIUM_CRYPTO_SECRETBOX_KEYBYTES) return $key = $raw;
        Paths::ensureDataDir();
        $new = sodium_crypto_secretbox_keygen();
        // nur anlegen, wenn es noch keinen gibt (zwei gleichzeitige Anfragen)
        $fh = @fopen(self::file(), 'x');
        if ($fh) { fwrite($fh, $new); fclose($fh); @chmod(self::file(), 0600); return $key = $new; }
        $raw = (string) @file_get_contents(self::file());
        if (strlen($raw) !== SODIUM_CRYPTO_SECRETBOX_KEYBYTES) throw new \RuntimeException('vault.key ist beschädigt.');
        return $key = $raw;
    }

    public static function seal(string $plain): string
    {
        $nonce = random_bytes(SODIUM_CRYPTO_SECRETBOX_NONCEBYTES);
        return self::PREFIX . base64_encode($nonce . sodium_crypto_secretbox($plain, $nonce, self::key()));
    }

    public static function sealed(string $v): bool { return str_starts_with($v, self::PREFIX); }

    /** Entschlüsseln; ältere, unverschlüsselte Werte kommen unverändert zurück. */
    public static function open(string $v): string
    {
        if (!self::sealed($v)) return $v;
        $raw = base64_decode(substr($v, strlen(self::PREFIX)), true);
        if ($raw === false || strlen($raw) < SODIUM_CRYPTO_SECRETBOX_NONCEBYTES + SODIUM_CRYPTO_SECRETBOX_MACBYTES) return '[nicht lesbar]';
        $p = sodium_crypto_secretbox_open(substr($raw, SODIUM_CRYPTO_SECRETBOX_NONCEBYTES), substr($raw, 0, SODIUM_CRYPTO_SECRETBOX_NONCEBYTES), self::key());
        return $p === false ? '[nicht lesbar]' : $p;
    }

    /** Für Dateien: Binärformat ohne base64 (Nonce + Box). */
    public static function sealBytes(string $plain): string
    {
        $nonce = random_bytes(SODIUM_CRYPTO_SECRETBOX_NONCEBYTES);
        return "MWV1" . $nonce . sodium_crypto_secretbox($plain, $nonce, self::key());
    }

    public static function openBytes(string $data): ?string
    {
        if (!str_starts_with($data, 'MWV1')) return $data;
        $n = SODIUM_CRYPTO_SECRETBOX_NONCEBYTES;
        $p = sodium_crypto_secretbox_open(substr($data, 4 + $n), substr($data, 4, $n), self::key());
        return $p === false ? null : $p;
    }
}
