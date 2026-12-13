<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Die Android-App direkt von GitHub holen: Der Server schaut regelmäßig nach dem neuesten Release (build-N),
 * lädt mom-watch.apk in seinen Datenordner und bietet sie den Handys an. So braucht ein App-Update keine neue
 * Server-Version mehr. Das Repo ist privat: nötig ist ein GitHub-Token, das nur lesen darf (Contents: Read-only).
 */
final class AppRelease
{
    public const REPO_DEFAULT = '2442io/mom_watch';
    private const CHECK_EVERY = 900;
    /** „Nach Update suchen“ in der App fragt GitHub höchstens so oft. */
    private const CHECK_NOW_EVERY = 60;
    private const KEEP = 2;

    public static function repo(): string
    {
        $r = Config::get('GITHUB_REPO');
        return preg_match('#^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$#', $r) ? $r : self::REPO_DEFAULT;
    }

    private static function tokenFile(): string { return Paths::data('github-token.txt'); }

    public static function token(): string
    {
        return trim((string) @file_get_contents(self::tokenFile()));
    }

    /** Token speichern (leer = entfernen). Prüft ihn sofort. Zurück: Fehlertext oder null. */
    public static function saveToken(string $t): ?string
    {
        $t = trim($t);
        if ($t === '') { @unlink(self::tokenFile()); Kv::set('gh_status', ''); return null; }
        if (!preg_match('/^(github_pat_|ghp_)[A-Za-z0-9_]{20,255}$/', $t)) return 'Das sieht nicht wie ein GitHub-Token aus (beginnt mit github_pat_ oder ghp_).';
        $r = self::api('/repos/' . self::repo(), $t);
        if ($r['status'] !== 200) return 'GitHub lehnt den Token ab (HTTP ' . $r['status'] . '). Hat er Lesezugriff auf ' . self::repo() . '?';
        Paths::ensureDataDir();
        if (@file_put_contents(self::tokenFile(), $t, LOCK_EX) === false) return 'Konnte nicht gespeichert werden.';
        @chmod(self::tokenFile(), 0600);
        return null;
    }

    /** Ab und zu nachsehen (vom Cron aufgerufen). */
    public static function maybeCheck(): void
    {
        if (self::token() === '') return;
        if (time() - (int) (Kv::get('gh_checked') ?? 0) < self::CHECK_EVERY) return;
        try { self::check(); } catch (\Throwable $e) { self::status(false, $e->getMessage()); }
    }

    /** Aus der App („Nach Update suchen“, jede/r): sofort prüfen, aber höchstens einmal pro Minute. */
    public static function checkNow(): string
    {
        if (self::token() === '') return 'Kein GitHub-Token eingetragen.';
        if (time() - (int) (Kv::get('gh_checked') ?? 0) < self::CHECK_NOW_EVERY) return (string) (Kv::get('gh_status') ?: '');
        try {
            return self::check();
        } catch (\Throwable $e) {
            self::status(false, $e->getMessage());
            return 'GitHub-Prüfung fehlgeschlagen.';
        }
    }

    /** Neuesten Release holen, falls neuer als die vorhandene APK. Zurück: Meldung für die Verwaltung. */
    public static function check(): string
    {
        Kv::set('gh_checked', (string) time());
        $t = self::token();
        if ($t === '') return 'Kein GitHub-Token eingetragen.';
        $r = self::api('/repos/' . self::repo() . '/releases/latest', $t);
        if ($r['status'] !== 200) { self::status(false, 'GitHub: HTTP ' . $r['status']); return 'GitHub antwortet nicht (HTTP ' . $r['status'] . ').'; }
        $rel = json_decode($r['body'], true);
        $build = preg_match('/^build-(\d+)$/', (string) ($rel['tag_name'] ?? ''), $m) ? (int) $m[1] : 0;
        $release = preg_match('/(\d+\.\d+\.\d+)/', (string) ($rel['name'] ?? ''), $m2) ? $m2[1] : '';
        $asset = null;
        foreach ((array) ($rel['assets'] ?? []) as $a) if (($a['name'] ?? '') === 'mom-watch.apk') $asset = $a;
        if ($build <= 0 || !$asset) { self::status(false, 'Neuester Release ohne mom-watch.apk'); return 'Im neuesten Release fehlt mom-watch.apk.'; }
        $have = App::apkInfo();
        if ($have && $have['build'] >= $build) { self::status(true, "Aktuell: $release (v$build)"); return "App ist aktuell: $release (v$build)."; }

        @set_time_limit(0);
        @ignore_user_abort(true);
        $dir = Paths::data('app');
        if (!is_dir($dir) && !@mkdir($dir, 0700, true)) throw new \RuntimeException('Datenordner nicht beschreibbar.');
        $tmp = "$dir/.dl-" . bin2hex(random_bytes(4));
        $ok = self::download((string) $asset['url'], $t, $tmp);
        if (!$ok || filesize($tmp) < 1_000_000) { @unlink($tmp); self::status(false, 'Download fehlgeschlagen'); return 'Download von GitHub fehlgeschlagen.'; }
        $sha = hash_file('sha256', $tmp);
        $want = preg_match('/^sha256:([a-f0-9]{64})$/', (string) ($asset['digest'] ?? ''), $m3) ? $m3[1] : null;
        if ($want !== null && !hash_equals($want, $sha)) { @unlink($tmp); self::status(false, 'Prüfsumme falsch'); return 'Die Datei von GitHub war beschädigt (Prüfsumme).'; }
        rename($tmp, "$dir/mom-watch-v$build.apk");
        file_put_contents("$dir/mom-watch-v$build.json", json_encode(['build' => $build, 'release' => $release, 'sha256' => $sha, 'at' => time()]));
        self::prune($dir);
        self::status(true, "Neu geladen: $release (v$build)");
        return "App $release (v$build) von GitHub geholt. Die Handys bieten das Update jetzt an.";
    }

    /** Neueste geholte APK: ['file' => …, 'build' => …, 'release' => …, 'sha256' => …] oder null. */
    public static function latest(): ?array
    {
        $best = null;
        foreach (glob(Paths::data('app/mom-watch-v*.json')) ?: [] as $j) {
            $m = json_decode((string) file_get_contents($j), true);
            $f = substr($j, 0, -5) . '.apk';
            if (!is_array($m) || !is_file($f)) continue;
            if (!$best || (int) $m['build'] > $best['build']) $best = ['file' => $f, 'build' => (int) $m['build'], 'release' => (string) ($m['release'] ?? ''), 'sha256' => (string) ($m['sha256'] ?? '')];
        }
        return $best;
    }

    /** Für die Verwaltung: Token gesetzt? Letzte Prüfung, Ergebnis. */
    public static function info(): array
    {
        return ['repo' => self::repo(), 'token' => self::token() !== '', 'checked' => (int) (Kv::get('gh_checked') ?? 0) ?: null,
            'status' => Kv::get('gh_status') ?: null, 'ok' => Kv::get('gh_ok') === '1'];
    }

    private static function status(bool $ok, string $msg): void
    {
        Kv::set('gh_ok', $ok ? '1' : '0');
        Kv::set('gh_status', mb_substr($msg, 0, 200));
    }

    private static function prune(string $dir): void
    {
        $all = glob("$dir/mom-watch-v*.apk") ?: [];
        usort($all, static fn($a, $b) => (int) preg_replace('/\D/', '', basename($b)) <=> (int) preg_replace('/\D/', '', basename($a)));
        foreach (array_slice($all, self::KEEP) as $f) { @unlink($f); @unlink(substr($f, 0, -4) . '.json'); }
    }

    /** @return array{status:int, body:string} */
    private static function api(string $path, string $token): array
    {
        if (isset(self::$fake)) return (self::$fake)('GET', $path);
        if (!function_exists('curl_init')) return ['status' => 0, 'body' => ''];
        $ch = curl_init('https://api.github.com' . $path);
        curl_setopt_array($ch, [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 20, CURLOPT_HTTPHEADER => [
            'Authorization: Bearer ' . $token, 'Accept: application/vnd.github+json', 'X-GitHub-Api-Version: 2022-11-28', 'User-Agent: MomWatch-Server']]);
        $body = curl_exec($ch);
        $r = ['status' => (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE), 'body' => is_string($body) ? $body : ''];
        curl_close($ch);
        return $r;
    }

    private static function download(string $url, string $token, string $to): bool
    {
        if (isset(self::$fake)) { file_put_contents($to, (self::$fake)('DL', $url)['body']); return true; }
        $fh = fopen($to, 'wb');
        if (!$fh) return false;
        $ch = curl_init($url);
        // Authorization nur an GitHub; die Weiterleitung zum Speicher bekommt ihn nicht (curl-Standard)
        curl_setopt_array($ch, [CURLOPT_FILE => $fh, CURLOPT_FOLLOWLOCATION => true, CURLOPT_MAXREDIRS => 5, CURLOPT_TIMEOUT => 600, CURLOPT_CONNECTTIMEOUT => 15,
            CURLOPT_HTTPHEADER => ['Authorization: Bearer ' . $token, 'Accept: application/octet-stream', 'User-Agent: MomWatch-Server']]);
        $ok = curl_exec($ch) !== false && (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE) === 200;
        curl_close($ch);
        fclose($fh);
        return $ok;
    }

    /** Nur für Tests: GitHub ersetzen. fn(string $method, string $pathOrUrl): array{status:int, body:string} */
    public static ?\Closure $fake = null;
}
