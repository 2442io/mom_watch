<?php
declare(strict_types=1);

namespace MomWatch;

final class View
{
    public static function page(string $template, array $vars = [], int $httpStatus = 200): void
    {
        http_response_code($httpStatus);
        header('Content-Type: text/html; charset=utf-8');
        header('Cache-Control: no-store');
        $vars['title'] ??= 'Mom Watch';
        extract($vars, EXTR_SKIP);
        ob_start();
        require MW_ROOT . '/templates/' . $template . '.php';
        $content = ob_get_clean();
        require MW_ROOT . '/templates/layout.php';
    }

    public static function json(array $data, int $status = 200): void
    {
        http_response_code($status);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    }

    public static function e(?string $s): string { return htmlspecialchars((string) $s, ENT_QUOTES, 'UTF-8'); }

    public static function url(string $path): string { return self::e(Config::appUrl() . $path); }

    public static function time(?int $ts): string { return $ts ? Logic::hhmm((int) $ts) : ''; }

    public static function day(int $ts): string
    {
        $d = (new \DateTimeImmutable('@' . $ts))->setTimezone(new \DateTimeZone('Europe/Vienna'));
        $days = ['So', 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa'];
        return $days[(int) $d->format('w')] . ' ' . $d->format('j.n. H:i');
    }

    /** Verstecktes Feld + Formular-Anfang für POST-Knöpfe. */
    public static function form(string $action, array $me, string $extra = ''): string
    {
        return '<form method="post" action="' . self::url($action) . '"' . $extra . '><input type="hidden" name="csrf" value="' . self::e(Auth::csrf($me)) . '">';
    }

    public static function tel(string $phone): string { return 'tel:' . preg_replace('/[^0-9+]/', '', $phone); }

    /** Linien-Symbole (24er-Raster, Strich 2) – einheitlich statt Emojis in der Bedienung. */
    private const ICONS = [
        'home' => '<path d="M3 10.5 12 3l9 7.5"/><path d="M5 9.5V20h14V9.5"/><path d="M10 20v-6h4v6"/>',
        'phone' => '<path d="M22 16.9v3a2 2 0 0 1-2.2 2 19.8 19.8 0 0 1-8.6-3.1 19.5 19.5 0 0 1-6-6A19.8 19.8 0 0 1 2.1 4.2 2 2 0 0 1 4.1 2h3a2 2 0 0 1 2 1.7c.1 1 .4 1.9.7 2.8a2 2 0 0 1-.5 2.1L8 9.9a16 16 0 0 0 6 6l1.3-1.3a2 2 0 0 1 2.1-.4c.9.3 1.8.6 2.8.7a2 2 0 0 1 1.7 2z"/>',
        'smartphone' => '<rect x="6" y="2" width="12" height="20" rx="2.5"/><path d="M11 18h2"/>',
        'users' => '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.9"/><path d="M16 3.1a4 4 0 0 1 0 7.8"/>',
        'sliders' => '<path d="M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3M1 14h6M9 8h6M17 16h6"/>',
        'bell' => '<path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"/><path d="M10.3 21a1.9 1.9 0 0 0 3.4 0"/>',
        'map' => '<path d="M20 10c0 6-8 12-8 12S4 16 4 10a8 8 0 0 1 16 0z"/><circle cx="12" cy="10" r="3"/>',
        'check' => '<path d="M20 6 9 17l-5-5"/>',
        'check-circle' => '<circle cx="12" cy="12" r="10"/><path d="m8 12 3 3 5-6"/>',
        'alert' => '<path d="M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/><path d="M12 9v4M12 17h.01"/>',
        'clock' => '<circle cx="12" cy="12" r="10"/><path d="M12 6v6l4 2"/>',
        'chevron' => '<path d="m9 18 6-6-6-6"/>',
        'locate' => '<circle cx="12" cy="12" r="4"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/>',
        'follow' => '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="3" fill="currentColor"/>',
        'route' => '<circle cx="6" cy="19" r="2"/><circle cx="18" cy="5" r="2"/><path d="M8 19h8.5a3.5 3.5 0 0 0 0-7h-9a3.5 3.5 0 0 1 0-7H16"/>',
        'download' => '<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><path d="m7 10 5 5 5-5M12 15V3"/>',
        'copy' => '<rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/>',
        'message' => '<path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/>',
        'mail' => '<rect x="2" y="4" width="20" height="16" rx="2"/><path d="m22 7-10 6L2 7"/>',
        'shield' => '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="m9 12 2 2 4-4"/>',
        'heart' => '<path d="M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7z"/>',
        'run' => '<circle cx="13" cy="4" r="2"/><path d="m4 22 4-8 3 3v5"/><path d="M7 11l2-4 4 1 3 3 3 1"/>',
        'plus' => '<path d="M12 5v14M5 12h14"/>',
        'send' => '<path d="m22 2-7 20-4-9-9-4z"/><path d="M22 2 11 13"/>',
        'x' => '<path d="M18 6 6 18M6 6l12 12"/>',
        'share' => '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="m8.6 13.5 6.8 4M15.4 6.5l-6.8 4"/>',
        'ios-share' => '<path d="M12 3v12M8 7l4-4 4 4"/><path d="M7 10H5.5A1.5 1.5 0 0 0 4 11.5v8A1.5 1.5 0 0 0 5.5 21h13a1.5 1.5 0 0 0 1.5-1.5v-8a1.5 1.5 0 0 0-1.5-1.5H17"/>',
        'apple' => '<path d="M12 7c-1-1.5-2.5-2-4-2-3 0-5 2.5-5 6 0 4.5 3 10 6 10 1 0 2-.6 3-.6s2 .6 3 .6c3 0 6-5.5 6-10 0-3.5-2-6-5-6-1.5 0-3 .5-4 2z"/><path d="M12 7c0-2 1-4 3-5"/>',
        'plus-circle' => '<circle cx="12" cy="12" r="10"/><path d="M12 8v8M8 12h8"/>',
        'link' => '<path d="M10 13a5 5 0 0 0 7.5.5l3-3a5 5 0 0 0-7-7l-1.7 1.7"/><path d="M14 11a5 5 0 0 0-7.5-.5l-3 3a5 5 0 0 0 7 7l1.7-1.7"/>',
        'search' => '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>',
        'help' => '<circle cx="12" cy="12" r="10"/><path d="M9.1 9a3 3 0 0 1 5.8 1c0 2-3 3-3 3M12 17h.01"/>',
        'chart' => '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
        'flag' => '<path d="M4 22V4a1 1 0 0 1 1-1h11l-2 4 2 4H5"/>',
        'stop' => '<circle cx="12" cy="12" r="10"/><path d="m15 9-6 6M9 9l6 6"/>',
        'android' => '<path d="M5 16V10a7 7 0 0 1 14 0v6a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2z"/><path d="M8 3l1.5 2.5M16 3l-1.5 2.5M9 10h.01M15 10h.01"/>',
    ];

    public static function icon(string $name, int $size = 20): string
    {
        $p = self::ICONS[$name] ?? self::ICONS['alert'];
        return '<svg class="ic" width="' . $size . '" height="' . $size . '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' . $p . '</svg>';
    }

    /** Anfangsbuchstabe für runde Namens-Symbole. */
    public static function initial(string $name): string
    {
        return self::e(mb_strtoupper(mb_substr(trim($name) ?: '?', 0, 1)));
    }

    /** „vor 5 Min.“, „vor 2 Std.“, sonst Tag und Uhrzeit. */
    public static function ago(?int $ts): string
    {
        if (!$ts) return 'noch nie';
        $d = time() - $ts;
        if ($d < 90) return 'gerade eben';
        if ($d < 3600) return 'vor ' . intdiv($d, 60) . ' Min.';
        if ($d < 6 * 3600) return 'vor ' . intdiv($d, 3600) . ' Std.';
        return self::day($ts);
    }
}
