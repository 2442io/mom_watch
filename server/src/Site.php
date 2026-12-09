<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Texte der öffentlichen Webseite. Die Webseite ist ein eigenes Paket (eigener Bereich der Weiche mit T/Q/Prod)
 * und holt sich Texte und App-Link über GET /api/site. Bearbeitet werden sie unter System › Webseite (Web und App).
 */
final class Site
{
    public const FIELDS = [
        'badge'    => ['Kleiner Hinweis über der Überschrift', 'line'],
        'title1'   => ['Überschrift, erste Zeile', 'line'],
        'title2'   => ['Überschrift, zweite Zeile (farbig)', 'line'],
        'lead'     => ['Einleitung', 'text'],
        'contact'  => ['Kontakt-E-Mail (Fragen, Datenschutz)', 'line'],
        'impressum' => ['Impressum (Name, Adresse, Kontakt)', 'text'],
        'privacy'  => ['Zusatz zur Datenschutzerklärung', 'text'],
        'badge_en'  => ['Englisch: Hinweis über der Überschrift (leer = Übersetzung des Standardtexts)', 'line'],
        'title1_en' => ['Englisch: Überschrift, erste Zeile', 'line'],
        'title2_en' => ['Englisch: Überschrift, zweite Zeile', 'line'],
        'lead_en'   => ['Englisch: Einleitung', 'text'],
        'privacy_en' => ['Englisch: Zusatz zur Datenschutzerklärung', 'text'],
        'donate_url' => ['Spenden-Link (optional, z. B. PayPal.me, Buy Me a Coffee, GitHub Sponsors; leer = kein Spenden-Knopf)', 'line'],
        'donate_text' => ['Text zum Spenden (leer = Standardtext)', 'text'],
    ];

    public const DONATE_DEFAULT = 'Mom Watch ist kostenlos und ohne Werbung. Wenn du magst, hilf mit, die Serverkosten zu decken. Danke!';

    public const DEFAULTS = [
        'badge' => 'Für Familie und Freunde · kostenlos',
        'title1' => 'Kurz Bescheid sagen.',
        'title2' => 'Wir passen auf dich auf.',
        'lead' => 'Mom Watch ist die einfache Check-in-App für unterwegs. Du sagst, wohin du gehst und bis wann du zurück bist. Meldest du dich nicht, bekommt dein Netzwerk einen Alarm.',
        'contact' => '',
        'impressum' => '',
        'privacy' => '',
        'badge_en' => '', 'title1_en' => '', 'title2_en' => '', 'lead_en' => '', 'privacy_en' => '',
        'donate_url' => '', 'donate_text' => '',
    ];

    public static function settings(): array
    {
        $raw = Kv::get('site');
        $s = $raw ? (json_decode($raw, true) ?: []) : [];
        $out = [];
        foreach (self::DEFAULTS as $k => $def) {
            $v = $s[$k] ?? $def;
            $out[$k] = (string) $v;
        }
        return $out;
    }

    /** Speichert die Einstellungen aus einem Formular oder der App. Liefert eine Fehlermeldung oder null. */
    public static function save(array $in): ?string
    {
        $cur = self::settings();
        foreach (self::FIELDS as $k => [, $type]) {
            if (!array_key_exists($k, $in)) continue;
            $v = str_replace("\r\n", "\n", trim((string) $in[$k]));
            $v = mb_substr($v, 0, $type === 'text' ? 4000 : 200);
            if ($type === 'line') $v = preg_replace('/\s+/', ' ', $v) ?? '';
            // Leere Überschriften fallen auf den Standardtext zurück
            if ($v === '' && in_array($k, ['badge', 'title1', 'title2', 'lead'], true)) $v = self::DEFAULTS[$k];
            $cur[$k] = $v;
        }
        if ($cur['contact'] !== '' && !filter_var($cur['contact'], FILTER_VALIDATE_EMAIL)) return 'Die Kontakt-Adresse sieht nicht wie eine E-Mail aus.';
        if ($cur['donate_url'] !== '' && !preg_match('#^https://[^\s<>"]+$#i', $cur['donate_url'])) return 'Der Spenden-Link muss mit https:// beginnen.';
        Kv::set('site', (string) json_encode($cur, JSON_UNESCAPED_UNICODE));
        return null;
    }

    /** Spenden-Knopf für App und Web: null, wenn kein Link eingetragen ist. */
    public static function donate(): ?array
    {
        try {
            $s = self::settings();
        } catch (\Throwable) {
            return null; // z. B. noch keine Datenbank (Einrichtung)
        }
        if ($s['donate_url'] === '') return null;
        return ['url' => $s['donate_url'], 'text' => $s['donate_text'] !== '' ? $s['donate_text'] : self::DONATE_DEFAULT];
    }

    /** Für die Webseite (eigenes Paket, eigener Bereich der Weiche): Texte, App-Download und Version. Öffentlich. */
    public static function publicJson(): array
    {
        $apk = App::apkInfo();
        return [
            'site' => self::settings(),
            'backend' => Config::appUrl(),
            'apk' => $apk ? ['url' => Config::appUrl() . '/mom-watch.apk', 'release' => $apk['release'] ?? MW_RELEASE, 'build' => $apk['build'] ?? null, 'size' => $apk['size']] : null,
            'server' => ['release' => MW_RELEASE, 'version' => MW_VERSION],
        ];
    }
}
