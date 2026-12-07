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
}
