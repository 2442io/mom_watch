<?php
declare(strict_types=1);

namespace MomWatch;

/** Check-ins anlegen, ändern, Timer – jede Änderung verschickt die passenden Meldungen (Logic::messages). */
final class Checkins
{
    public static function load(string $id): ?array
    {
        $c = Db::one('SELECT c.*, m.name AS traveler_name, m.phone AS traveler_phone, h.name AS handled_by_name
            FROM {checkins} c JOIN {members} m ON m.id = c.member_id LEFT JOIN {members} h ON h.id = c.handled_by
            WHERE c.id = ?', [$id]);
        if (!$c) return null;
        $c['acks'] = Db::all('SELECT a.member_id, a.at, m.name FROM {acks} a JOIN {members} m ON m.id = a.member_id
            WHERE a.checkin_id = ? ORDER BY a.at', [$id]);
        return $c;
    }

    /** Offener Check-in einer Person (Mama). */
    public static function openFor(string $memberId): ?array
    {
        $id = Db::value("SELECT id FROM {checkins} WHERE member_id = ? AND status IN ('active','due','escalated','sos')
            ORDER BY started_at DESC LIMIT 1", [$memberId]);
        return $id ? self::load((string) $id) : null;
    }

    public static function open(): array
    {
        $ids = Db::all("SELECT id FROM {checkins} WHERE status IN ('active','due','escalated','sos') ORDER BY started_at DESC");
        return array_map(static fn($r) => self::load($r['id']), $ids);
    }

    public static function recent(int $limit = 20): array
    {
        $ids = Db::all("SELECT id FROM {checkins} WHERE status = 'done' ORDER BY started_at DESC LIMIT " . max(1, min(100, $limit)));
        return array_map(static fn($r) => self::load($r['id']), $ids);
    }

    public static function start(array $member, string $activity, int $minutes, ?array $loc = null): array
    {
        if (!isset(Logic::ACTIVITIES[$activity])) $activity = 'sonstiges';
        $minutes = max(5, min(12 * 60, $minutes));
        // Ein noch offener alter Check-in wird beendet (Mama ist ja offensichtlich wieder da).
        foreach (Db::all("SELECT id FROM {checkins} WHERE member_id = ? AND status = 'active'", [$member['id']]) as $old) {
            Db::update('checkins', ['status' => 'done', 'ended_at' => time(), 'updated_at' => time()], 'id = ?', [$old['id']]);
        }
        $now = time();
        $id = Db::id();
        Db::insert('checkins', [
            'id' => $id, 'member_id' => $member['id'], 'activity' => $activity, 'duration_min' => $minutes,
            'status' => 'active', 'started_at' => $now, 'deadline' => $now + $minutes * 60, 'updated_at' => $now,
        ] + self::locFields($loc));
        $after = self::load($id);
        self::notify(null, $after);
        return $after;
    }

    public static function extend(array $c, int $minutes): array
    {
        $minutes = max(5, min(240, $minutes));
        $base = max((int) $c['deadline'], time());
        return self::change($c, [
            'status' => 'active', 'deadline' => $base + $minutes * 60, 'due_at' => null,
            'extensions' => (int) $c['extensions'] + 1, 'reescalated' => 0,
        ]);
    }

    public static function finish(array $c, ?string $closedBy = null): array
    {
        return self::change($c, ['status' => 'done', 'ended_at' => time(), 'closed_by' => $closedBy]);
    }

    public static function location(array $c, array $loc): array
    {
        $f = self::locFields($loc);
        if (!$f) return $c;
        Db::update('checkins', $f + ['updated_at' => time()], 'id = ?', [$c['id']]);
        return self::load($c['id']);
    }

    public static function sos(array $member, string $reason, ?array $loc = null): array
    {
        $reason = mb_substr(trim($reason) ?: 'Hilfe-Knopf', 0, 80);
        $open = self::openFor($member['id']);
        if ($open) {
            if ($open['status'] === 'sos') return self::location($open, $loc ?? []);
            return self::change($open, ['status' => 'sos', 'sos_at' => time(), 'sos_reason' => $reason, 'reescalated' => 0] + self::locFields($loc));
        }
        $now = time();
        $id = Db::id();
        Db::insert('checkins', [
            'id' => $id, 'member_id' => $member['id'], 'activity' => 'sonstiges', 'duration_min' => 0, 'status' => 'sos',
            'started_at' => $now, 'deadline' => $now, 'sos_at' => $now, 'sos_reason' => $reason, 'updated_at' => $now,
        ] + self::locFields($loc));
        $after = self::load($id);
        self::notify(null, $after);
        return $after;
    }

    public static function ack(array $c, array $member): void
    {
        if (Db::one('SELECT 1 FROM {acks} WHERE checkin_id = ? AND member_id = ?', [$c['id'], $member['id']])) return;
        Db::insert('acks', ['checkin_id' => $c['id'], 'member_id' => $member['id'], 'at' => time()]);
    }

    public static function takeCare(array $c, array $member): array
    {
        self::ack($c, $member);
        if (!empty($c['handled_by'])) return $c;
        return self::change($c, ['handled_by' => $member['id'], 'handled_at' => time()]);
    }

    // ───────────── Timer ─────────────

    /** Läuft per Cron, per externem Aufruf (/cron?key=…) und nebenbei bei Aufrufen (höchstens 1× pro Minute). */
    public static function tick(?int $now = null): int
    {
        $now ??= time();
        $n = 0;
        foreach (Db::all("SELECT id FROM {checkins} WHERE status IN ('active','due','escalated','sos')") as $r) {
            $c = self::load($r['id']);
            $d = Logic::tick($c, $now);
            if (!$d) continue;
            $n++;
            $after = self::change($c, $d['update'], $now);
            if (!empty($d['remind'])) self::deliver(Logic::reminder($after), $after);
            if (!empty($d['reescalate'])) self::deliver(Logic::reescalation($after), $after);
        }
        return $n;
    }

    /** Merkt sich, wann ein echter Cron zuletzt lief (für die Einrichtungs-Übersicht). */
    public static function markCron(string $kind): void
    {
        $k = 'cron_' . $kind;
        if (Db::update('kv', ['v' => (string) time()], 'k = ?', [$k]) === 0 && Db::value('SELECT v FROM {kv} WHERE k = ?', [$k]) === null) {
            Db::insert('kv', ['k' => $k, 'v' => (string) time()]);
        }
    }

    public static function maybeTick(): void
    {
        try {
            $now = time();
            if (Db::run("UPDATE {kv} SET v = ? WHERE k = 'last_tick' AND CAST(v AS SIGNED) <= ?", [(string) $now, $now - 55])->rowCount() === 0) {
                if (Db::value("SELECT v FROM {kv} WHERE k = 'last_tick'") !== null) return;
                Db::insert('kv', ['k' => 'last_tick', 'v' => (string) $now]);
            }
            self::tick($now);
        } catch (\Throwable $e) {
            error_log('Mom Watch tick: ' . $e->getMessage());
        }
    }

    // ───────────── intern ─────────────

    private static function change(array $before, array $set, ?int $now = null): array
    {
        Db::update('checkins', $set + ['updated_at' => $now ?? time()], 'id = ?', [$before['id']]);
        $after = self::load($before['id']);
        self::notify($before, $after);
        return $after;
    }

    private static function notify(?array $before, array $after): void
    {
        foreach (Logic::messages($before, $after) as $msg) self::deliver($msg, $after);
    }

    private static function deliver(array $msg, array $c): void
    {
        if ($msg['to'] === 'traveler') {
            $t = Members::get($c['member_id']);
            if ($t) Notify::send($t, $msg, $c);
            return;
        }
        $acked = array_column($c['acks'] ?? [], 'member_id');
        foreach (Members::kids() as $kid) {
            if ($msg['to'] === 'kidsExcept' && $kid['id'] === ($msg['except'] ?? null)) continue;
            if ($msg['to'] === 'kidsUnacked' && in_array($kid['id'], $acked, true)) continue;
            Notify::send($kid, $msg, $c);
        }
    }

    private static function locFields(?array $loc): array
    {
        if (!$loc || !is_numeric($loc['lat'] ?? null) || !is_numeric($loc['lng'] ?? null)) return [];
        $lat = (float) $loc['lat'];
        $lng = (float) $loc['lng'];
        if (abs($lat) > 90 || abs($lng) > 180) return [];
        return ['lat' => round($lat, 6), 'lng' => round($lng, 6),
            'acc' => is_numeric($loc['acc'] ?? null) ? round((float) $loc['acc'], 1) : null, 'loc_at' => time()];
    }
}
