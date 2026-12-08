<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Eigene Aktivitäten („Was?“ selbst definieren, z. B. Ruhe 😌, Auszeit 🧘, Schlafen 😴).
 * Wer eine eigene Aktivität meldet, bekommt sie beim nächsten Mal wieder angeboten (zuletzt benutzte zuerst).
 */
final class Activities
{
    public const MAX = 12;
    public const DEFAULT_EMOJI = '📍';

    /** Bereinigt Name und Emoji. null, wenn kein Name. */
    public static function clean(mixed $label, mixed $emoji): ?array
    {
        $label = trim(preg_replace('/\s+/u', ' ', (string) $label) ?? '');
        if ($label === '') return null;
        $label = mb_substr($label, 0, 40);
        $emoji = trim((string) $emoji);
        // nur ein kurzes Symbol, keine Buchstaben/Ziffern (Emoji können aus mehreren Zeichen bestehen)
        if ($emoji === '' || mb_strlen($emoji) > 8 || strlen($emoji) > 16 || preg_match('/[\p{L}\p{N}<>&"\']/u', $emoji)) $emoji = self::DEFAULT_EMOJI;
        return ['label' => $label, 'emoji' => $emoji];
    }

    public static function remember(string $memberId, array $a): void
    {
        $now = time();
        if (Db::one('SELECT 1 FROM {custom_activities} WHERE member_id = ? AND label = ?', [$memberId, $a['label']])) {
            Db::update('custom_activities', ['emoji' => $a['emoji'], 'used_at' => $now], 'member_id = ? AND label = ?', [$memberId, $a['label']]);
        } else {
            Db::insert('custom_activities', ['member_id' => $memberId, 'label' => $a['label'], 'emoji' => $a['emoji'], 'used_at' => $now]);
        }
        // nur die letzten MAX behalten
        $old = Db::all('SELECT label FROM {custom_activities} WHERE member_id = ? ORDER BY used_at DESC', [$memberId]);
        foreach (array_slice($old, self::MAX) as $r) self::forget($memberId, (string) $r['label']);
    }

    /** Neu anlegen, ohne gleich zu melden (App: „Eigenes …“). */
    public static function add(string $memberId, mixed $label, mixed $emoji): ?array
    {
        $a = self::clean($label, $emoji);
        if ($a) self::remember($memberId, $a);
        return $a;
    }

    public static function forget(string $memberId, string $label): void
    {
        Db::run('DELETE FROM {custom_activities} WHERE member_id = ? AND label = ?', [$memberId, $label]);
    }

    /** @return list<array{label:string, emoji:string}> */
    public static function mine(string $memberId): array
    {
        return array_map(static fn($r) => ['label' => (string) $r['label'], 'emoji' => (string) $r['emoji']],
            Db::all('SELECT label, emoji FROM {custom_activities} WHERE member_id = ? ORDER BY used_at DESC', [$memberId]));
    }
}
