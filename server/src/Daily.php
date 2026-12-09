<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Täglicher Check-in: Zu festen Zeiten meldet eine Person per Slider Grün (alles gut), Gelb (Problem) oder Rot (Alarm).
 *
 * Ablauf eines Termins (Tabelle daily_slots):
 *  - Zur Zeit: Meldung an die Person (Android: Vollbild-Wecker, der läutet, bis ein Code abgegeben ist; iPhone: ntfy),
 *    danach alle repeat_min Minuten wieder.
 *  - Nach grace_min ohne Code: das Netzwerk bekommt „hat sich noch nicht gemeldet“.
 *  - Nach 2 × grace_min: Alarm ans Netzwerk.
 *  - Grün: still (oder leiser Push, wenn eingestellt). Kam vorher schon „nicht gemeldet“, gibt es Entwarnung.
 *  - Gelb: Push mit Grund an das Netzwerk, einer kann „Ich kümmere mich“ drücken.
 *  - Rot: derselbe Notruf wie der Hilfe-Knopf (Checkins::sos) – Alarm, Standort, „Ich kümmere mich“, zweiter Alarm.
 * Melden geht auch ohne Termin (z. B. Gelb zwischendurch); bis 60 Minuten vorher zählt es für den nächsten Termin.
 */
final class Daily
{
    public const CODES = ['ok', 'problem', 'alarm'];
    public const EARLY_MIN = 60;      // so früh darf man sich für den nächsten Termin melden
    public const GIVE_UP_H = 12;      // danach gilt ein offener Termin als verpasst (ohne weitere Meldungen)
    public const REPEATS = [1, 2, 3, 5, 10];
    public const GRACES = [10, 15, 20, 30, 45, 60, 90, 120];
    public const PROBLEMS = ['Bitte ruft mich an', 'Mir geht\'s nicht gut', 'Medikamente', 'Brauche Einkauf', 'Bin traurig'];

    private static function tz(): \DateTimeZone
    {
        return new \DateTimeZone('Europe/Vienna');
    }

    // ───────────── Einstellungen ─────────────

    public static function plan(string $memberId): ?array
    {
        $p = Db::one('SELECT * FROM {daily_plans} WHERE member_id = ?', [$memberId]);
        if (!$p) return null;
        $p['times'] = self::cleanTimes(json_decode((string) $p['times'], true));
        $p['networks'] = array_values(array_filter((array) (json_decode((string) ($p['networks'] ?? ''), true) ?: []), 'is_string'));
        return $p;
    }

    /** Selbst, oder Gründer/Moderator eines gemeinsamen Netzwerks. */
    public static function canEdit(array $me, string $memberId): bool
    {
        if ($me['id'] === $memberId) return $me['role'] !== 'mama';
        foreach (Networks::ids($memberId) as $n) {
            if (Networks::canManage($n, $me)) return true;
        }
        return false;
    }

    /** Wen darf ich einrichten? Mich selbst und alle in Netzwerken, die ich verwalte. */
    public static function editable(array $me): array
    {
        $out = [];
        if ($me['role'] !== 'mama') $out[$me['id']] = ['id' => $me['id'], 'name' => $me['name'], 'kind' => $me['role'], 'me' => true];
        foreach (Networks::of($me['id']) as $n) {
            if (!Networks::canManage($n['id'], $me)) continue;
            foreach (Networks::members($n['id']) as $m) {
                $out[$m['id']] ??= ['id' => $m['id'], 'name' => $m['name'], 'kind' => $m['role'], 'me' => $m['id'] === $me['id']];
            }
        }
        return array_values(array_map(static function ($m) {
            $p = self::plan($m['id']);
            return $m + ['plan' => $p ? self::planJson($p) : null, 'networks' => array_map(static fn($n) => ['id' => $n['id'], 'name' => $n['name']], Networks::of($m['id']))];
        }, $out));
    }

    public static function planJson(array $p): array
    {
        return [
            'times' => $p['times'], 'days' => (string) $p['days'], 'repeat_min' => (int) $p['repeat_min'], 'grace_min' => (int) $p['grace_min'],
            'ok_push' => (bool) $p['ok_push'], 'active' => (bool) $p['active'],
            'paused_until' => $p['paused_until'] !== null ? (int) $p['paused_until'] : null, 'networks' => $p['networks'],
        ];
    }

    /** Speichern. Zurück: Fehlertext oder null. */
    public static function save(array $me, string $memberId, array $in, ?int $now = null): ?string
    {
        $now ??= time();
        $who = Members::get($memberId);
        if (!$who || !self::canEdit($me, $memberId)) return 'Das darfst du nicht einrichten.';
        if (!empty($in['delete'])) {
            Db::run('DELETE FROM {daily_plans} WHERE member_id = ?', [$memberId]);
            Db::run("UPDATE {daily_slots} SET status = 'missed' WHERE member_id = ? AND status = 'open'", [$memberId]);
            return null;
        }
        $times = self::cleanTimes($in['times'] ?? []);
        if (!$times) return 'Bitte mindestens eine Uhrzeit wählen.';
        $days = implode('', array_unique(array_filter(str_split(preg_replace('/[^1-7]/', '', (string) ($in['days'] ?? '1234567'))))));
        $days = $days === '' ? '1234567' : implode('', (static function ($d) { sort($d); return $d; })(str_split($days)));
        $repeat = self::pick((int) ($in['repeat_min'] ?? 3), self::REPEATS);
        $grace = self::pick((int) ($in['grace_min'] ?? 30), self::GRACES);
        $mine = Networks::ids($memberId);
        $nets = array_values(array_intersect($mine, array_map('strval', (array) ($in['networks'] ?? []))));
        $pause = (int) ($in['paused_until'] ?? 0);
        $row = [
            'times' => json_encode($times), 'days' => $days, 'repeat_min' => $repeat, 'grace_min' => $grace,
            'ok_push' => !empty($in['ok_push']) ? 1 : 0, 'active' => array_key_exists('active', $in) ? (!empty($in['active']) ? 1 : 0) : 1,
            'paused_until' => $pause > $now ? min($pause, $now + 366 * 86400) : null,
            'networks' => $nets && count($nets) < count($mine) ? json_encode($nets) : null, 'updated_at' => $now,
        ];
        if (Db::one('SELECT 1 FROM {daily_plans} WHERE member_id = ?', [$memberId])) {
            Db::update('daily_plans', $row, 'member_id = ?', [$memberId]);
        } else {
            Db::insert('daily_plans', $row + ['member_id' => $memberId, 'created_by' => $me['id'], 'created_at' => $now]);
            if ($me['id'] !== $memberId) {
                try {
                    Notify::send($who, ['type' => 'daily_info', 'priority' => 3, 'title' => '🟢 Täglicher Check-in eingerichtet',
                        'body' => $me['name'] . ' hat für dich einen täglichen Check-in eingerichtet: ' . implode(' und ', $times) . ' Uhr.']);
                } catch (\Throwable) {}
            }
        }
        // Pausiert oder abgeschaltet: offene Termine nicht mehr nachlaufen lassen
        if (!$row['active'] || $row['paused_until']) {
            Db::run("UPDATE {daily_slots} SET status = 'missed' WHERE member_id = ? AND status = 'open'", [$memberId]);
        }
        return null;
    }

    private static function cleanTimes(mixed $v): array
    {
        $out = [];
        foreach ((array) $v as $t) {
            if (is_string($t) && preg_match('/^([01]?\d|2[0-3]):([0-5]\d)$/', trim($t), $m)) $out[] = sprintf('%02d:%02d', (int) $m[1], (int) $m[2]);
        }
        $out = array_values(array_unique($out));
        sort($out);
        return array_slice($out, 0, 6);
    }

    private static function pick(int $v, array $allowed): int
    {
        $best = $allowed[0];
        foreach ($allowed as $a) if (abs($a - $v) < abs($best - $v)) $best = $a;
        return $best;
    }

    /** Ist der Plan gerade wirksam? */
    public static function running(array $p, int $now): bool
    {
        return (int) $p['active'] === 1 && !((int) ($p['paused_until'] ?? 0) > $now);
    }

    /** Termine (Zeitstempel) eines Plans in [$from, $to], nach Wiener Zeit. */
    public static function dueTimes(array $p, int $from, int $to): array
    {
        $out = [];
        $tz = self::tz();
        $day = (new \DateTimeImmutable('@' . $from))->setTimezone($tz)->setTime(0, 0);
        $end = (new \DateTimeImmutable('@' . $to))->setTimezone($tz);
        for ($i = 0; $i < 40 && $day <= $end; $i++, $day = $day->modify('+1 day')) {
            if (!str_contains((string) $p['days'], $day->format('N'))) continue;
            foreach ($p['times'] as $t) {
                [$h, $m] = array_map('intval', explode(':', $t));
                $ts = $day->setTime($h, $m)->getTimestamp();
                if ($ts >= $from && $ts <= $to) $out[] = $ts;
            }
        }
        return $out;
    }

    /** Nächster Termin ab jetzt (oder null). */
    public static function nextDue(array $p, int $now): ?int
    {
        if ((int) $p['active'] !== 1) return null;
        $from = max($now + 1, (int) ($p['paused_until'] ?? 0));
        return self::dueTimes($p, $from, $from + 8 * 86400)[0] ?? null;
    }

    // ───────────── Wer bekommt was? ─────────────

    /** Netzwerke, die über diese Person informiert werden. */
    public static function networksOf(string $memberId, ?array $plan = null): array
    {
        $plan ??= self::plan($memberId);
        $mine = Networks::ids($memberId);
        $sel = $plan ? array_values(array_intersect($mine, $plan['networks'])) : [];
        return $sel ?: $mine;
    }

    /** Alle aus diesen Netzwerken, ohne die Person selbst und ohne Mama (ihre App bleibt einfach). */
    public static function audience(string $memberId, ?array $plan = null): array
    {
        $nets = self::networksOf($memberId, $plan);
        if (!$nets) return [];
        $in = implode(',', array_fill(0, count($nets), '?'));
        return Db::all("SELECT DISTINCT m.* FROM {members} m JOIN {network_members} nm ON nm.member_id = m.id
            WHERE nm.network_id IN ($in) AND m.id <> ? AND m.role <> 'mama' ORDER BY m.name", [...$nets, $memberId]);
    }

    private static function tell(array $who, array $msg, ?string $except = null): void
    {
        foreach (self::audience($who['id']) as $m) {
            if ($m['id'] === $except) continue;
            try {
                Notify::send($m, $msg + ['daily' => $who['id']]);
            } catch (\Throwable $e) {
                error_log('Mom Watch daily: ' . $e->getMessage());
            }
        }
    }

    private static function tellSelf(array $who, array $msg): void
    {
        try {
            Notify::send($who, $msg + ['daily' => $who['id']]);
        } catch (\Throwable $e) {
            error_log('Mom Watch daily: ' . $e->getMessage());
        }
    }

    // ───────────── Timer ─────────────

    public static function tick(?int $now = null): int
    {
        $now ??= time();
        $n = 0;
        foreach (Db::all('SELECT member_id FROM {daily_plans} WHERE active = 1') as $r) {
            $p = self::plan($r['member_id']);
            $who = Members::get($r['member_id']);
            if (!$p || !$who) continue;
            if (!self::running($p, $now)) continue;
            $n += self::materialize($p, $who['id'], $now);
            foreach (Db::all("SELECT * FROM {daily_slots} WHERE member_id = ? AND status = 'open' ORDER BY due_at", [$who['id']]) as $s) {
                $n += self::tickSlot($p, $who, $s, $now) ? 1 : 0;
            }
        }
        return $n;
    }

    /**
     * Fällige Termine anlegen (nicht rückwirkend vor dem Einrichten oder vor der Pause).
     * Läuft im Cron und sofort, wenn die App fragt – sonst wäre der Termin bis zum nächsten
     * Cron-Lauf (bis 5 Min.) noch nicht „offen“, obwohl der Wecker am Handy schon läutet.
     */
    private static function materialize(array $p, string $memberId, int $now): int
    {
        if (!self::running($p, $now)) return 0;
        $n = 0;
        $from = max((int) $p['created_at'], (int) ($p['paused_until'] ?? 0), $now - self::GIVE_UP_H * 3600);
        foreach (self::dueTimes($p, $from, $now) as $ts) {
            if (Db::one('SELECT 1 FROM {daily_slots} WHERE member_id = ? AND due_at = ?', [$memberId, $ts])) continue;
            // Ein neuer Termin schließt ältere offene ab (die Meldungen dazu sind schon raus)
            Db::run("UPDATE {daily_slots} SET status = 'missed' WHERE member_id = ? AND status = 'open' AND due_at < ?", [$memberId, $ts]);
            Db::insert('daily_slots', ['id' => Db::id(), 'member_id' => $memberId, 'due_at' => $ts, 'planned' => 1, 'status' => 'open', 'created_at' => $now]);
            $n++;
        }
        return $n;
    }

    private static function tickSlot(array $p, array $who, array $s, int $now): bool
    {
        $due = (int) $s['due_at'];
        $grace = (int) $p['grace_min'] * 60;
        if ($now - $due >= self::GIVE_UP_H * 3600) {
            Db::update('daily_slots', ['status' => 'missed'], 'id = ?', [$s['id']]);
            return true;
        }
        $changed = false;
        $name = $who['name'];
        // Netzwerk: erst „noch nicht gemeldet“, dann Alarm
        if ((int) $s['missed_sent'] === 0 && $now - $due >= $grace) {
            Db::update('daily_slots', ['missed_sent' => 1], 'id = ?', [$s['id']]);
            self::tell($who, ['type' => 'daily_missed', 'priority' => 4, 'alarm' => false, 'slot' => $s['id'],
                'title' => "⏰ $name hat sich noch nicht gemeldet",
                'body' => 'Check-in war um ' . Logic::hhmm($due) . ' fällig, ' . self::pronoun($who) . ' wird seit ' . intdiv($now - $due, 60) . ' Min. erinnert. Bitte kurz anrufen.']);
            $changed = true;
        } elseif ((int) $s['missed_sent'] === 1 && $now - $due >= 2 * $grace) {
            Db::update('daily_slots', ['missed_sent' => 2], 'id = ?', [$s['id']]);
            self::tell($who, ['type' => 'daily_alarm', 'priority' => 5, 'alarm' => true, 'slot' => $s['id'],
                'title' => "🚨 $name meldet sich nicht!",
                'body' => 'Kein Check-in seit ' . Logic::hhmm($due) . ' (' . intdiv($now - $due, 60) . ' Min.). Bitte anrufen oder hinfahren und „Ich kümmere mich“ drücken.']);
            $changed = true;
        }
        // Person selbst: alle repeat_min Minuten wieder (Absicherung zum lokalen Wecker, für iPhones die einzige Erinnerung)
        $last = (int) ($s['reminded_at'] ?? 0);
        if ($now - $last >= (int) $p['repeat_min'] * 60 - 20) {
            Db::update('daily_slots', ['reminded_at' => $now], 'id = ?', [$s['id']]);
            self::tellSelf($who, ['type' => 'daily_due', 'priority' => 5, 'alarm' => true, 'slot' => $s['id'], 'due' => $due,
                'title' => '🟢 Täglicher Check-in: Wie geht es dir?',
                'body' => 'Bitte melde dich: Grün = alles gut, Gelb = Problem, Rot = Alarm.']);
            $changed = true;
        }
        return $changed;
    }

    private static function pronoun(array $who): string
    {
        return $who['role'] === 'mama' ? 'sie' : 'die Person';
    }

    // ───────────── Melden ─────────────

    public static function openSlot(string $memberId): ?array
    {
        return Db::one("SELECT * FROM {daily_slots} WHERE member_id = ? AND status = 'open' ORDER BY due_at DESC LIMIT 1", [$memberId]);
    }

    /**
     * Code abgeben. $note: kurzer Grund (bei Gelb/Rot), $loc / $secret wie beim Hilfe-Knopf.
     * @return array{error?: string, slot?: array}
     */
    public static function answer(array $me, string $code, string $note = '', ?array $loc = null, ?string $secret = null, ?int $now = null, ?int $at = null): array
    {
        $now ??= time();
        // ohne Netz gemeldet und später gesendet: echte Meldezeit (höchstens 12 Std. zurück)
        $answeredAt = $at !== null && $at < $now && $at > $now - 12 * 3600 ? $at : $now;
        if (!in_array($code, self::CODES, true)) return ['error' => 'Unbekannter Code'];
        $note = trim(preg_replace('/\s+/u', ' ', $note) ?? '');
        $note = $note === '' ? null : mb_substr($note, 0, 200);
        $p = self::plan($me['id']);
        if ($p) self::materialize($p, $me['id'], $now);
        $s = self::openSlot($me['id']);
        if (!$s) {
            // Früh dran (bis 60 Min.) → zählt für den nächsten Termin; sonst eine Meldung zwischendurch
            $next = $p && self::running($p, $now) ? self::nextDue($p, $now) : null;
            $due = $next !== null && $next - $now <= self::EARLY_MIN * 60 ? $next : $now;
            $existing = Db::one('SELECT * FROM {daily_slots} WHERE member_id = ? AND due_at = ?', [$me['id'], $due]);
            if ($existing && $existing['status'] !== 'open') {
                // Termin schon gemeldet: eine weitere Meldung (z. B. erst Grün, später Gelb) bekommt einen eigenen Eintrag
                $due = max($now, (int) Db::value('SELECT MAX(due_at) FROM {daily_slots} WHERE member_id = ?', [$me['id']]) + 1);
                $existing = null;
            }
            if (!$existing) {
                $id = Db::id();
                Db::insert('daily_slots', ['id' => $id, 'member_id' => $me['id'], 'due_at' => $due, 'planned' => $due === $next ? 1 : 0,
                    'status' => 'open', 'created_at' => $now]);
                $s = Db::one('SELECT * FROM {daily_slots} WHERE id = ?', [$id]);
            } else {
                $s = $existing;
            }
        }
        $wasMissed = (int) $s['missed_sent'] > 0;
        $set = ['status' => $code, 'note' => $note, 'answered_at' => $answeredAt];
        $name = $me['name'];
        if ($code === 'alarm') {
            $c = Checkins::sos($me, 'Täglicher Check-in: ROT' . ($note ? ' – ' . $note : ''), $loc, $secret);
            $set['checkin_id'] = $c['id'];
        }
        Db::update('daily_slots', $set, 'id = ?', [$s['id']]);
        // Alle eigenen Geräte: Wecker aus
        self::tellSelf($me, ['type' => 'daily_stop', 'priority' => 1, 'title' => '', 'body' => '', 'slot' => $s['id']]);
        if ($code === 'ok') {
            if ($wasMissed) {
                self::tell($me, ['type' => 'daily_ok', 'priority' => 4, 'alarm' => false, 'slot' => $s['id'],
                    'title' => "✅ Entwarnung: $name hat sich gemeldet", 'body' => 'Alles gut (' . Logic::hhmm($now) . ').']);
            } elseif ($p && (int) $p['ok_push']) {
                self::tell($me, ['type' => 'daily_ok', 'priority' => 2, 'alarm' => false, 'slot' => $s['id'],
                    'title' => "🟢 $name: alles gut", 'body' => 'Check-in um ' . Logic::hhmm($now) . '.']);
            }
        } elseif ($code === 'problem') {
            self::tell($me, ['type' => 'daily_problem', 'priority' => 4, 'alarm' => false, 'slot' => $s['id'],
                'title' => "🟡 $name meldet ein Problem", 'body' => ($note ? "„{$note}“" : 'Ohne Angabe.') . ' Bitte kurz anrufen.']);
        }
        return ['slot' => self::slotJson(Db::one('SELECT * FROM {daily_slots} WHERE id = ?', [$s['id']]))];
    }

    /** „Ich kümmere mich“ bei Gelb oder fehlender Meldung. */
    public static function care(array $me, string $slotId): ?string
    {
        $s = Db::one('SELECT * FROM {daily_slots} WHERE id = ?', [$slotId]);
        if (!$s || !self::visibleTo($s['member_id'], $me) || $s['member_id'] === $me['id']) return 'Nicht gefunden';
        if (!empty($s['handled_by'])) return null;
        if ($s['checkin_id'] && ($c = Checkins::load($s['checkin_id']))) Checkins::takeCare($c, $me);
        Db::update('daily_slots', ['handled_by' => $me['id'], 'handled_at' => time()], 'id = ?', [$slotId]);
        $who = Members::get($s['member_id']);
        if (!$who || $s['checkin_id']) return null; // Rot: die Meldungen verschickt schon der Notruf
        self::tell($who, ['type' => 'daily_handled', 'priority' => 3, 'alarm' => false, 'slot' => $slotId,
            'title' => '👉 ' . $me['name'] . ' kümmert sich', 'body' => 'um ' . $who['name'] . '.'], $me['id']);
        self::tellSelf($who, ['type' => 'daily_handled', 'priority' => 4, 'alarm' => false, 'slot' => $slotId,
            'title' => '👉 ' . $me['name'] . ' kümmert sich um dich', 'body' => 'Du wirst gleich angerufen.']);
        return null;
    }

    /** Sehe ich die Check-ins dieser Person? (gleiches informiertes Netzwerk) */
    public static function visibleTo(string $memberId, array $me): bool
    {
        if ($memberId === $me['id']) return true;
        $mine = Networks::ids($me['id']);
        return (bool) array_intersect($mine, self::networksOf($memberId));
    }

    // ───────────── Anzeige ─────────────

    public static function slotJson(array $s): array
    {
        $h = !empty($s['handled_by']) ? Members::get($s['handled_by']) : null;
        return [
            'id' => $s['id'], 'due_at' => (int) $s['due_at'], 'planned' => (bool) $s['planned'], 'status' => $s['status'],
            'note' => $s['note'], 'answered_at' => $s['answered_at'] !== null ? (int) $s['answered_at'] : null,
            'missed' => (int) $s['missed_sent'] > 0, 'handled_by' => $h['name'] ?? null, 'checkin_id' => $s['checkin_id'],
        ];
    }

    /** Für die eigene App: Plan, offener Termin, nächster Termin. */
    public static function mine(array $me, ?int $now = null): ?array
    {
        $now ??= time();
        $p = self::plan($me['id']);
        if ($p) self::materialize($p, $me['id'], $now);
        $open = self::openSlot($me['id']);
        if (!$p && !$open) return null;
        $last = Db::one("SELECT * FROM {daily_slots} WHERE member_id = ? AND status <> 'open' ORDER BY due_at DESC LIMIT 1", [$me['id']]);
        return [
            'plan' => $p ? self::planJson($p) : null,
            'open' => $open ? self::slotJson($open) + ['repeat_min' => (int) ($p['repeat_min'] ?? 3), 'grace_min' => (int) ($p['grace_min'] ?? 30)] : null,
            'next' => $p ? self::nextDue($p, $now) : null,
            'upcoming' => $p && self::running($p, $now) ? array_slice(self::dueTimes($p, $now + 1, $now + 3 * 86400), 0, 12) : [],
            'last' => $last ? self::slotJson($last) : null,
            'problems' => self::PROBLEMS,
        ];
    }

    /**
     * Für die Übersicht: alle mit täglichem Check-in, die ich sehen darf (auch ich selbst),
     * mit den Terminen von heute und einer Zusammenfassung der letzten 7 Tage.
     */
    public static function board(array $me, ?int $now = null): array
    {
        $now ??= time();
        $ids = [];
        foreach (Db::all('SELECT member_id FROM {daily_plans}') as $r) {
            if (self::visibleTo($r['member_id'], $me)) $ids[] = $r['member_id'];
        }
        // auch Leute ohne Plan, die heute zwischendurch etwas gemeldet haben
        $tz = self::tz();
        $today = (new \DateTimeImmutable('@' . $now))->setTimezone($tz)->setTime(0, 0);
        $week = $today->modify('-6 days')->getTimestamp();
        foreach (Db::all('SELECT DISTINCT member_id FROM {daily_slots} WHERE due_at >= ?', [$today->getTimestamp()]) as $r) {
            if (!in_array($r['member_id'], $ids, true) && self::visibleTo($r['member_id'], $me)) $ids[] = $r['member_id'];
        }
        $out = [];
        foreach ($ids as $id) {
            $m = Members::get($id);
            if (!$m) continue;
            $p = self::plan($id);
            $slots = Db::all('SELECT * FROM {daily_slots} WHERE member_id = ? AND due_at >= ? ORDER BY due_at', [$id, $week]);
            $days = [];
            for ($i = 6; $i >= 0; $i--) {
                $d = $today->modify("-$i days");
                $a = $d->getTimestamp();
                $b = $d->modify('+1 day')->getTimestamp();
                $days[] = ['day' => $d->format('Y-m-d'), 'codes' => array_values(array_map(static fn($s) => $s['status'],
                    array_filter($slots, static fn($s) => (int) $s['due_at'] >= $a && (int) $s['due_at'] < $b)))];
            }
            // Heute geplante, noch nicht fällige Termine als „kommt noch“
            if ($p && self::running($p, $now)) {
                foreach (self::dueTimes($p, $now + 1, $today->modify('+1 day')->getTimestamp() - 1) as $_) $days[6]['codes'][] = 'later';
            }
            $todaySlots = array_values(array_filter($slots, static fn($s) => (int) $s['due_at'] >= $today->getTimestamp()));
            $latest = $todaySlots ? end($todaySlots) : null;
            $out[] = [
                'id' => $id, 'name' => $m['name'], 'phone' => $m['phone'], 'kind' => $m['role'], 'me' => $id === $me['id'],
                'today' => array_map([self::class, 'slotJson'], $todaySlots),
                'latest' => $latest ? self::slotJson($latest) : null,
                'next' => $p ? self::nextDue($p, $now) : null,
                'paused' => $p && !self::running($p, $now),
                'week' => $days,
            ];
        }
        // Wichtiges zuerst: Rot, Gelb/verpasst, offen, dann der Rest
        $rank = static function ($e) {
            $s = $e['latest']['status'] ?? '';
            return match (true) {
                $s === 'alarm' => 0, $s === 'problem' && empty($e['latest']['handled_by']) => 1, $s === 'open' && $e['latest']['missed'] => 1,
                $s === 'open' => 2, $s === 'problem' => 3, default => 4,
            };
        };
        usort($out, static fn($a, $b) => [$a['me'], $rank($a), $a['name']] <=> [$b['me'], $rank($b), $b['name']]);
        return $out;
    }
}
