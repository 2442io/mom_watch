<?php
declare(strict_types=1);

namespace MomWatch;

/** Hilfebereich: Fragen an die Verwalter stellen, Antworten kommen als Meldung und stehen in der App. */
final class Help
{
    public const MAX = 2000;

    public static function ask(array $me, string $q): ?string
    {
        $q = trim(str_replace("\r\n", "\n", $q));
        if (mb_strlen($q) < 3) return 'Bitte schreib deine Frage.';
        if (mb_strlen($q) > self::MAX) return 'Die Frage ist zu lang.';
        if (!RateLimit::hit('help:' . $me['id'], 5, 3600)) return 'Bitte warte etwas, bevor du die nächste Frage stellst.';
        Db::insert('help_questions', ['id' => Db::id(), 'member_id' => $me['id'], 'question' => Vault::seal($q), 'created_at' => time()]);
        foreach (Db::all('SELECT * FROM {members} WHERE is_admin = 1') as $a) {
            if ($a['id'] === $me['id']) continue;
            try {
                Notify::send($a, ['type' => 'help', 'priority' => 3, 'title' => '❓ Frage von ' . $me['name'], 'body' => 'In der App unter Einstellungen › Hilfe beantworten.']);
            } catch (\Throwable) {}
        }
        return null;
    }

    public static function answer(array $admin, string $id, string $a): ?string
    {
        if (!$admin['is_admin']) return 'Nur für Verwalter.';
        $a = trim(str_replace("\r\n", "\n", $a));
        if ($a === '') return 'Bitte schreib eine Antwort.';
        if (mb_strlen($a) > self::MAX) return 'Die Antwort ist zu lang.';
        $q = Db::one('SELECT * FROM {help_questions} WHERE id = ?', [$id]);
        if (!$q) return 'Diese Frage gibt es nicht.';
        Db::update('help_questions', ['answer' => Vault::seal($a), 'answered_by' => $admin['id'], 'answered_at' => time()], 'id = ?', [$id]);
        $m = Members::get($q['member_id']);
        try {
            if ($m) Notify::send($m, ['type' => 'help', 'priority' => 3, 'title' => '💡 Antwort auf deine Frage', 'body' => 'Von ' . $admin['name'] . '. In der App unter Einstellungen › Hilfe.']);
        } catch (\Throwable) {}
        return null;
    }

    /** Meine Fragen (neueste zuerst). */
    public static function mine(array $me): array
    {
        return array_map([self::class, 'out'], Db::all('SELECT h.*, a.name AS by_name FROM {help_questions} h LEFT JOIN {members} a ON a.id = h.answered_by
            WHERE h.member_id = ? ORDER BY h.created_at DESC LIMIT 50', [$me['id']]));
    }

    /** Für Verwalter: alle Fragen, offene zuerst. */
    public static function inbox(): array
    {
        return array_map([self::class, 'out'], Db::all('SELECT h.*, m.name AS from_name, a.name AS by_name FROM {help_questions} h
            LEFT JOIN {members} m ON m.id = h.member_id LEFT JOIN {members} a ON a.id = h.answered_by
            ORDER BY CASE WHEN h.answer IS NULL THEN 0 ELSE 1 END, h.created_at DESC LIMIT 100'));
    }

    private static function out(array $r): array
    {
        return ['id' => $r['id'], 'question' => Vault::open((string) $r['question']), 'from' => $r['from_name'] ?? null, 'at' => (int) $r['created_at'],
            'answer' => $r['answer'] !== null ? Vault::open((string) $r['answer']) : null, 'by' => $r['by_name'] ?? null,
            'answered_at' => $r['answered_at'] !== null ? (int) $r['answered_at'] : null];
    }
}
