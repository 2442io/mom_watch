<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Akkustand: Die Android-App meldet ihn regelmäßig (auch im Hintergrund, etwa alle 15 Minuten).
 * Fällt er auf 15 % oder weniger und das Handy lädt nicht, bekommen die Person selbst und alle aus ihren
 * Netzwerken einmal eine Warnung. Erst ab 25 % oder beim Laden wird wieder gewarnt.
 */
final class Battery
{
    public const LOW = 15;
    private const REARM = 25;
    /** So lange gilt ein gemeldeter Wert als aktuell. */
    public const FRESH = 3 * 3600;

    public static function report(array $me, int $level, bool $charging, ?int $stepsLife = null, array $stepDays = []): bool
    {
        $level = max(0, min(100, $level));
        // Akku und Schritte in die laufende eigene Tour, Schritte pro Tag für die Statistik
        Steps::report($me, $level, $charging, $stepsLife, $stepDays);
        $warned = (int) (Db::value('SELECT battery_warned FROM {members} WHERE id = ?', [$me['id']]) ?? 0);
        $warn = $level <= self::LOW && !$charging && !$warned;
        if ($charging || $level >= self::REARM) $warned = 0;
        if ($warn) $warned = 1;
        Db::update('members', ['battery' => $level, 'battery_charging' => $charging ? 1 : 0, 'battery_at' => time(), 'battery_warned' => $warned], 'id = ?', [$me['id']]);
        if (!$warn) return false;
        $self = Members::get($me['id']);
        try {
            if ($self) Notify::send($self, ['type' => 'battery', 'priority' => 4, 'title' => '🔋 Akku nur noch ' . $level . ' %',
                'body' => 'Bitte bald laden, damit Mom Watch dich erreicht und Alarme ankommen.']);
        } catch (\Throwable) {}
        foreach (Networks::peers($me['id']) as $p) {
            if ($p['id'] === $me['id'] || $p['role'] === 'mama') continue;
            try {
                Notify::send($p, ['type' => 'battery', 'priority' => 4, 'title' => '🔋 ' . $me['name'] . ': Akku ' . $level . ' %',
                    'body' => 'Das Handy von ' . $me['name'] . ' ist fast leer. Vielleicht kurz Bescheid geben.']);
            } catch (\Throwable) {}
        }
        return true;
    }

    /** Leute aus meinen Netzwerken mit fast leerem Akku (aktuell gemeldet, lädt nicht). */
    public static function lowPeers(array $me): array
    {
        $out = [];
        foreach (Networks::peers($me['id']) as $p) {
            if ($p['id'] === $me['id']) continue;
            $r = Db::one('SELECT battery, battery_charging, battery_at FROM {members} WHERE id = ?', [$p['id']]);
            if (!$r || $r['battery'] === null || (int) $r['battery_charging'] || (int) $r['battery_at'] < time() - self::FRESH) continue;
            if ((int) $r['battery'] <= self::LOW) $out[] = ['name' => $p['name'], 'level' => (int) $r['battery'], 'at' => (int) $r['battery_at']];
        }
        return $out;
    }
}
