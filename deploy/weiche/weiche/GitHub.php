<?php
declare(strict_types=1);

/**
 * Versionen direkt von GitHub holen (ab Weiche 1.7.0), statt die ZIP erst herunter- und wieder hochzuladen.
 *
 * Das App-Profil sagt, welche Datei eines Releases zu seinem Bereich gehört:
 *   'github' => ['repo' => 'besitzer/repo', 'asset' => 'momwatch-server.zip', 'weiche_asset' => 'momwatch-weiche.zip',
 *                'token_files' => ['shared/prod/storage/github-token.txt']]
 * Ohne 'github' im Profil gibt es keinen Knopf, die Weiche verhält sich wie 1.6.x.
 *
 * Releases heißen build-<N> (Tag), der Titel enthält die Versionsnummer („Mom Watch 0.26.4 (v137)“).
 * Private Repos brauchen ein Token, das nur lesen darf (Fine-grained, Contents: Read-only). Gesucht wird zuerst
 * data/github-token.txt der Weiche, dann die Dateien aus 'token_files' (relativ zum Installationsordner), z. B. das
 * Token, das die App selbst schon für ihre Updates nutzt. Ein Token verlässt den Server nie (nicht in state, nicht im Verlauf).
 *
 * Geholt wird nur auf Knopfdruck. Die geladene ZIP geht genau den Weg einer hochgeladenen: Prüfung, versions/vNN,
 * Code-Abnahme, wahlweise auf T. Nach Q und Prod kommt sie nur über die Kanäle wie jede andere Version.
 */
final class WeicheGitHub
{
    private const MAX_BYTES = 200 * 1048576;
    private const LIST = 8;

    /** Einstellungen des aktuellen Bereichs; repo/token_files/weiche_asset fallen auf den Hauptbereich zurück. */
    public static function cfg(): ?array
    {
        $g = Weiche::app()['github'] ?? null;
        $main = Weiche::appFor('')['github'] ?? [];
        if (!is_array($g) || empty($g['asset'])) return null;
        $g += is_array($main) ? $main : [];
        $repo = (string)($g['repo'] ?? '');
        if (!preg_match('#^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$#', $repo)) return null;
        return ['repo' => $repo, 'asset' => (string)$g['asset'], 'weiche_asset' => (string)($g['weiche_asset'] ?? ''),
            'token_files' => array_values(array_filter((array)($g['token_files'] ?? []), 'is_string'))];
    }

    private static function ownTokenFile(): string { return Weiche::gdata('github-token.txt'); }

    /** @return array{0:string,1:string} Token und Herkunft ('weiche', 'app' oder '') */
    public static function token(?array $cfg = null): array
    {
        $t = trim((string)@file_get_contents(self::ownTokenFile()));
        if ($t !== '') return [$t, 'weiche'];
        foreach (($cfg ?? self::cfg() ?? ['token_files' => []])['token_files'] as $rel) {
            if (str_contains($rel, '..')) continue;
            $t = trim((string)@file_get_contents(Weiche::base() . '/' . ltrim($rel, '/')));
            if ($t !== '') return [$t, 'app'];
        }
        return ['', ''];
    }

    /** Eigenes Token der Weiche speichern (leer = entfernen, dann gilt wieder das der App). Prüft es sofort. */
    public static function saveToken(string $t): array
    {
        $cfg = self::cfg() ?? throw new RuntimeException('Für diesen Bereich ist kein GitHub-Repo im Profil eingetragen.');
        $t = trim($t);
        if ($t === '') { @unlink(self::ownTokenFile()); return ['msg' => 'Eigenes Token entfernt.']; }
        if (!preg_match('/^(github_pat_|ghp_)[A-Za-z0-9_]{20,255}$/', $t)) throw new RuntimeException('Das sieht nicht wie ein GitHub-Token aus (beginnt mit github_pat_ oder ghp_).');
        $r = self::api('/repos/' . $cfg['repo'], $t);
        if ($r['status'] !== 200) throw new RuntimeException('GitHub lehnt das Token ab (HTTP ' . $r['status'] . '). Hat es Lesezugriff auf ' . $cfg['repo'] . '?');
        if (@file_put_contents(self::ownTokenFile(), $t, LOCK_EX) === false) throw new RuntimeException('Konnte nicht gespeichert werden (data/ beschreibbar?).');
        @chmod(self::ownTokenFile(), 0600);
        return ['msg' => 'Token gespeichert und geprüft.'];
    }

    /**
     * Was liegt auf GitHub? Die letzten Releases mit der Datei dieses Bereichs, neueste zuerst.
     * @param callable(int):bool $have  Gibt es Version vN schon?
     */
    public static function state(callable $have): array
    {
        $cfg = self::cfg();
        if (!$cfg) return ['enabled' => false];
        [$t, $src] = self::token($cfg);
        $out = ['enabled' => true, 'repo' => $cfg['repo'], 'asset' => $cfg['asset'], 'weiche_asset' => $cfg['weiche_asset'], 'token' => $src, 'releases' => [], 'weiche' => null];
        if ($t === '') return $out + ['error' => 'Kein GitHub-Token. Trag unten eines ein (nur Lesezugriff).'];
        $r = self::api('/repos/' . $cfg['repo'] . '/releases?per_page=' . self::LIST, $t);
        if ($r['status'] !== 200) return $out + ['error' => self::httpError($r['status'])];
        foreach ((array)json_decode($r['body'], true) as $rel) {
            if (!is_array($rel) || !empty($rel['draft'])) continue;
            $one = self::describe($rel, $cfg['asset']);
            if (!$one) continue;
            $one['have'] = $have($one['build']);
            $out['releases'][] = $one;
            if ($out['weiche'] === null && $cfg['weiche_asset'] !== '' && ($w = self::describe($rel, $cfg['weiche_asset']))) {
                $out['weiche'] = $w + ['weiche' => self::weicheVersion($rel, $cfg['weiche_asset'])];
            }
        }
        if (!$out['releases']) $out['error'] = 'Kein Release mit ' . $cfg['asset'] . ' gefunden.';
        return $out;
    }

    /** Release + gesuchte Datei → kurze Beschreibung, oder null. */
    private static function describe(array $rel, string $assetName): ?array
    {
        $build = preg_match('/^build-(\d+)$/', (string)($rel['tag_name'] ?? ''), $m) ? (int)$m[1] : 0;
        if ($build <= 0) return null;
        foreach ((array)($rel['assets'] ?? []) as $a) {
            if (($a['name'] ?? '') !== $assetName) continue;
            return ['build' => $build, 'tag' => (string)$rel['tag_name'], 'title' => (string)($rel['name'] ?? ''),
                'release' => preg_match('/(\d+\.\d+\.\d+)/', (string)($rel['name'] ?? ''), $m2) ? $m2[1] : '',
                'published' => (string)($rel['published_at'] ?? ''), 'latest' => false, 'size' => (int)($a['size'] ?? 0),
                'sha256' => preg_match('/^sha256:([a-f0-9]{64})$/', (string)($a['digest'] ?? ''), $m3) ? $m3[1] : '',
                'url' => (string)($a['url'] ?? ''), 'html' => (string)($rel['html_url'] ?? '')];
        }
        return null;
    }

    /**
     * Datei eines bestimmten Releases (build-N) in eine temporäre Datei laden und gegen die Prüfsumme von GitHub prüfen.
     * @return array{file:string, info:array}
     */
    public static function download(int $build, bool $weiche): array
    {
        $cfg = self::cfg() ?? throw new RuntimeException('Für diesen Bereich ist kein GitHub-Repo im Profil eingetragen.');
        $name = $weiche ? $cfg['weiche_asset'] : $cfg['asset'];
        if ($name === '') throw new RuntimeException('Im Profil ist keine Weiche-Datei eingetragen.');
        if ($build <= 0) throw new RuntimeException('Welcher Build? Bitte die Seite neu laden.');
        [$t] = self::token($cfg);
        if ($t === '') throw new RuntimeException('Kein GitHub-Token.');
        $r = self::api('/repos/' . $cfg['repo'] . '/releases/tags/build-' . $build, $t);
        if ($r['status'] !== 200) throw new RuntimeException('Release build-' . $build . ': ' . self::httpError($r['status']));
        $rel = json_decode($r['body'], true);
        $info = is_array($rel) ? self::describe($rel, $name) : null;
        if (!$info) throw new RuntimeException("Im Release build-$build fehlt $name.");
        if ($info['size'] > self::MAX_BYTES) throw new RuntimeException("$name ist größer als " . (self::MAX_BYTES >> 20) . ' MB.');
        if ($weiche) $info['weiche'] = self::weicheVersion($rel, $name);

        @set_time_limit(0);
        @ignore_user_abort(true);
        $dir = Weiche::gdata();
        $tmp = $dir . '/.gh-' . bin2hex(random_bytes(6)) . '.zip';
        if (!self::fetch($info['url'], $t, $tmp)) { @unlink($tmp); throw new RuntimeException("Download von $name fehlgeschlagen. Später noch einmal versuchen."); }
        $sha = hash_file('sha256', $tmp);
        if ($info['sha256'] !== '' && !hash_equals($info['sha256'], $sha)) { @unlink($tmp); throw new RuntimeException("$name von GitHub war beschädigt (Prüfsumme stimmt nicht). Nichts geändert."); }
        if ($info['size'] > 0 && filesize($tmp) !== $info['size']) { @unlink($tmp); throw new RuntimeException("$name unvollständig geladen. Nichts geändert."); }
        $info['sha256'] = $sha;
        return ['file' => $tmp, 'info' => $info];
    }

    /** Weiche-Version aus den Release-Notizen („`momwatch-weiche.zip`: Weiche 1.7.0“); '' = unbekannt, geprüft wird ohnehin die ZIP. */
    private static function weicheVersion(array $rel, string $asset): string
    {
        return preg_match('/' . preg_quote($asset, '/') . '`?:\s*Weiche (\d+\.\d+\.\d+)/', (string)($rel['body'] ?? ''), $m) ? $m[1] : '';
    }

    private static function httpError(int $s): string
    {
        return match (true) {
            $s === 0 => 'GitHub ist vom Server aus nicht erreichbar.',
            $s === 401 => 'GitHub lehnt das Token ab (abgelaufen?). Bitte neues Token eintragen.',
            $s === 403 => 'GitHub verweigert den Zugriff (Token-Rechte oder zu viele Anfragen).',
            $s === 404 => 'Nicht gefunden. Hat das Token Lesezugriff auf das Repo?',
            default => 'GitHub antwortet mit HTTP ' . $s . '.',
        };
    }

    /** Basis-Adresse der GitHub-API; nur Tests setzen WEICHE_GITHUB_API auf einen eigenen Server. */
    private static function base(): string
    {
        $o = (string)getenv('WEICHE_GITHUB_API');
        return preg_match('#^http://127\.0\.0\.1:\d+$#', $o) ? $o : 'https://api.github.com';
    }

    /** @return array{status:int, body:string} */
    private static function api(string $path, string $token): array
    {
        if (!function_exists('curl_init')) throw new RuntimeException('Auf dem Server fehlt die PHP-Erweiterung „curl“.');
        $ch = curl_init(self::base() . $path);
        curl_setopt_array($ch, [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 20, CURLOPT_CONNECTTIMEOUT => 8, CURLOPT_HTTPHEADER => [
            'Authorization: Bearer ' . $token, 'Accept: application/vnd.github+json', 'X-GitHub-Api-Version: 2022-11-28', 'User-Agent: Weiche/' . Weiche::VERSION]]);
        $body = curl_exec($ch);
        $r = ['status' => (int)curl_getinfo($ch, CURLINFO_RESPONSE_CODE), 'body' => is_string($body) ? $body : ''];
        curl_close($ch);
        return $r;
    }

    private static function fetch(string $url, string $token, string $to): bool
    {
        if (!str_starts_with($url, self::base() . '/')) return false;   // nur Asset-Adressen der API
        $fh = @fopen($to, 'wb');
        if (!$fh) throw new RuntimeException('Kann im Ordner data/ keine Datei anlegen.');
        $ch = curl_init($url);
        // Das Token geht nur an die API; curl schickt es bei der Weiterleitung zum Datei-Speicher (anderer Host) nicht mit.
        curl_setopt_array($ch, [CURLOPT_FILE => $fh, CURLOPT_FOLLOWLOCATION => true, CURLOPT_MAXREDIRS => 5, CURLOPT_TIMEOUT => 600, CURLOPT_CONNECTTIMEOUT => 15,
            CURLOPT_MAXFILESIZE => self::MAX_BYTES,
            CURLOPT_HTTPHEADER => ['Authorization: Bearer ' . $token, 'Accept: application/octet-stream', 'User-Agent: Weiche/' . Weiche::VERSION]]);
        $ok = curl_exec($ch) !== false && (int)curl_getinfo($ch, CURLINFO_RESPONSE_CODE) === 200;
        curl_close($ch);
        fclose($fh);
        return $ok;
    }
}
