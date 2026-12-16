<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Unterwegs-Meldungen (intern „Check-ins“) anlegen, ändern, Timer – jede Änderung verschickt die passenden Meldungen
 * (Logic::messages) an die Menschen in den Netzwerken der Meldung.
 */
final class Checkins
{
    public static function load(string $id): ?array
    {
        $c = Db::one('SELECT c.*, m.name AS traveler_name, m.phone AS traveler_phone, m.role AS traveler_role, h.name AS handled_by_name
            FROM {checkins} c JOIN {members} m ON m.id = c.member_id LEFT JOIN {members} h ON h.id = c.handled_by
            WHERE c.id = ?', [$id]);
        if (!$c) return null;
        $c['acks'] = Db::all('SELECT a.member_id, a.at, m.name FROM {acks} a JOIN {members} m ON m.id = a.member_id
            WHERE a.checkin_id = ? ORDER BY a.at', [$id]);
        $c['networks'] = Db::all('SELECT n.id, n.name FROM {checkin_networks} cn JOIN {networks} n ON n.id = cn.network_id
            WHERE cn.checkin_id = ? ORDER BY n.name', [$id]);
        $c['events'] = Db::all('SELECT e.*, m.name FROM {checkin_events} e LEFT JOIN {members} m ON m.id = e.member_id
            WHERE e.checkin_id = ? ORDER BY e.at', [$id]);
        $c['companions'] = Db::all('SELECT m.id, m.name FROM {checkin_companions} cc JOIN {members} m ON m.id = cc.member_id
            WHERE cc.checkin_id = ? ORDER BY m.name', [$id]);
        return $c;
    }

    /** Eigene Meldung oder als Mitreisende/r dabei: darf beenden, verlängern, abbrechen. */
    public static function canControl(array $c, array $member): bool
    {
        return $c['member_id'] === $member['id'] || in_array($member['id'], array_column($c['companions'] ?? [], 'id'), true);
    }

    /** Mitreisende: nur Leute aus den gewählten Netzwerken (nicht man selbst), höchstens 20. */
    private static function companions(string $checkinId, string $ownerId, array $nets, mixed $with): void
    {
        if (!is_array($with) || !$nets) return;
        $ok = array_column(Db::all('SELECT DISTINCT nm.member_id FROM {network_members} nm WHERE nm.network_id IN ('
            . implode(',', array_fill(0, count($nets), '?')) . ')', $nets), 'member_id');
        foreach (array_slice(array_unique(array_map('strval', $with)), 0, 20) as $m) {
            if ($m !== $ownerId && in_array($m, $ok, true)) Db::insert('checkin_companions', ['checkin_id' => $checkinId, 'member_id' => $m]);
        }
    }

    /** Wer bekommt die Meldungen? Alle in den Netzwerken der Meldung, ohne die Person selbst. */
    public static function audience(array $c): array
    {
        return Db::all('SELECT DISTINCT m.* FROM {members} m JOIN {network_members} nm ON nm.member_id = m.id
            JOIN {checkin_networks} cn ON cn.network_id = nm.network_id WHERE cn.checkin_id = ? AND m.id <> ?', [$c['id'], $c['member_id']]);
    }

    /** Darf diese Person die Meldung sehen (eigene oder aus einem ihrer Netzwerke)? */
    public static function visibleTo(array $c, array $member): bool
    {
        if ($c['member_id'] === $member['id']) return true;
        return (bool) Db::value('SELECT 1 FROM {checkin_networks} cn JOIN {network_members} nm ON nm.network_id = cn.network_id
            WHERE cn.checkin_id = ? AND nm.member_id = ?', [$c['id'], $member['id']]);
    }

    /** Offener Check-in einer Person (Mama). */
    public static function openFor(string $memberId): ?array
    {
        $id = Db::value("SELECT id FROM {checkins} WHERE member_id = ? AND status IN ('active','due','escalated','sos')
            ORDER BY started_at DESC LIMIT 1", [$memberId]);
        return $id ? self::load((string) $id) : null;
    }

    /** Offene Meldungen, die eine Person sehen darf (ohne Angabe: alle – nur für Tests und den Timer). */
    public static function open(?array $for = null): array
    {
        return self::visible("status IN ('active','due','escalated','sos')", $for, 100);
    }

    public static function recent(int $limit = 20, ?array $for = null): array
    {
        return self::visible("status = 'done'", $for, max(1, min(100, $limit)));
    }

    public const HISTORY_GROUPS = ['week' => 4, 'month' => 3, 'year' => 1];   // Zeiträume pro Seite

    /**
     * Verlauf nach Woche, Monat oder Jahr, seitenweise (Seite 0 = aktueller Zeitraum).
     * Zurück: ['group', 'page', 'periods' => [['from', 'to', 'count', 'sos', 'cancel', 'items' => [...]]], 'more' => bool]
     */
    public static function history(array $for, string $group = 'week', int $page = 0): array
    {
        if (!isset(self::HISTORY_GROUPS[$group])) $group = 'week';
        $per = self::HISTORY_GROUPS[$group];
        $page = max(0, min(500, $page));
        $now = new \DateTimeImmutable('now');
        $base = match ($group) {
            'week' => $now->modify('monday this week')->setTime(0, 0),
            'month' => $now->modify('first day of this month')->setTime(0, 0),
            default => $now->setDate((int) $now->format('Y'), 1, 1)->setTime(0, 0),
        };
        $step = ['week' => '1 week', 'month' => '1 month', 'year' => '1 year'][$group];
        $start = $base;
        for ($i = 0; $i < $page * $per; $i++) $start = $start->modify("-$step");
        $periods = [];
        $from = $start;
        for ($i = 0; $i < $per; $i++) {
            $to = $from->modify("+$step");
            $items = self::visibleBetween($for, $from->getTimestamp(), $to->getTimestamp(), 200);
            $periods[] = [
                'from' => $from->getTimestamp(), 'to' => $to->getTimestamp(), 'count' => count($items),
                'sos' => count(array_filter($items, static fn($c) => !empty($c['sos_reason']))),
                'cancel' => count(array_filter($items, static fn($c) => ($c['end_kind'] ?? '') === 'cancel')),
                'items' => $items,
            ];
            $from = $from->modify("-$step");
        }
        $oldest = $from->modify("+$step")->getTimestamp();
        $more = (bool) Db::value("SELECT 1 FROM {checkins} c LEFT JOIN {checkin_networks} cn ON cn.checkin_id = c.id
            LEFT JOIN {network_members} nm ON nm.network_id = cn.network_id
            WHERE c.status = 'done' AND c.started_at < ? AND (c.member_id = ? OR nm.member_id = ?) LIMIT 1", [$oldest, $for['id'], $for['id']]);
        return ['group' => $group, 'page' => $page, 'periods' => $periods, 'more' => $more];
    }

    private static function visibleBetween(array $for, int $from, int $to, int $limit): array
    {
        $ids = Db::all("SELECT DISTINCT c.id, c.started_at FROM {checkins} c LEFT JOIN {checkin_networks} cn ON cn.checkin_id = c.id
            LEFT JOIN {network_members} nm ON nm.network_id = cn.network_id
            WHERE c.status = 'done' AND c.started_at >= ? AND c.started_at < ? AND (c.member_id = ? OR nm.member_id = ?)
            ORDER BY c.started_at DESC LIMIT $limit", [$from, $to, $for['id'], $for['id']]);
        return array_map(static fn($r) => self::load($r['id']), $ids);
    }

    private static function visible(string $where, ?array $for, int $limit): array
    {
        if ($for === null) {
            $ids = Db::all("SELECT id FROM {checkins} WHERE $where ORDER BY started_at DESC LIMIT $limit");
        } else {
            $ids = Db::all("SELECT DISTINCT c.id, c.started_at FROM {checkins} c LEFT JOIN {checkin_networks} cn ON cn.checkin_id = c.id
                LEFT JOIN {network_members} nm ON nm.network_id = cn.network_id
                WHERE c.$where AND (c.member_id = ? OR nm.member_id = ?) ORDER BY c.started_at DESC LIMIT $limit", [$for['id'], $for['id']]);
        }
        return array_map(static fn($r) => self::load($r['id']), $ids);
    }

    /**
     * Neue Unterwegs-Meldung.
     * $opt: title, link, note, starts_at (Zeitstempel, sonst jetzt), until (Zeitstempel, sonst jetzt + $minutes), networks (IDs, sonst alle eigenen),
     *       activity_label + emoji (eigene Aktivität, z. B. „Auszeit“ 🧘 – wird für die Person gemerkt)
     */
    public static function start(array $member, string $activity, int $minutes, ?array $loc = null, array $opt = []): array
    {
        $custom = Activities::clean($opt['activity_label'] ?? null, $opt['emoji'] ?? null);
        if ($custom) $activity = 'sonstiges';
        if (!isset(Logic::ACTIVITIES[$activity])) $activity = 'sonstiges';
        $now = time();
        $start = (int) ($opt['starts_at'] ?? 0);
        $start = $start > $now + 60 && $start < $now + 30 * 86400 ? $start : $now;
        $until = (int) ($opt['until'] ?? 0);
        if ($until <= $start) $until = $start + max(5, min(24 * 60, $minutes)) * 60;
        $until = min($until, $start + 14 * 86400);
        // Eine noch offene, nicht alarmierte alte Meldung wird beendet (die Person ist ja offensichtlich wieder da).
        foreach (Db::all("SELECT id FROM {checkins} WHERE member_id = ? AND status = 'active' AND started_at <= ?", [$member['id'], $now]) as $old) {
            Db::update('checkins', ['status' => 'done', 'ended_at' => $now, 'end_kind' => 'back', 'updated_at' => $now], 'id = ?', [$old['id']]);
        }
        $mine = Networks::ids($member['id']);
        $nets = array_values(array_intersect($mine, array_map('strval', (array) ($opt['networks'] ?? $mine))));
        if (!$nets) $nets = $mine;
        $id = Db::id();
        $row = [
            'id' => $id, 'member_id' => $member['id'], 'activity' => $activity, 'duration_min' => intdiv($until - $start, 60),
            'status' => 'active', 'started_at' => $start, 'deadline' => $until, 'updated_at' => $now, 'created_at' => $now,
            'title' => self::text($opt['title'] ?? null, 80), 'link' => self::url($opt['link'] ?? null), 'note' => self::text($opt['note'] ?? null, 300),
            'activity_label' => $custom['label'] ?? null, 'emoji' => $custom['emoji'] ?? null,
            'loc_every' => self::locEvery($opt['loc_every'] ?? 0),
        ] + Steps::startFields($member, Steps::meterIn($opt['meter'] ?? null), $start <= $now) + (self::locEvery($opt['loc_every'] ?? 0) < 0 ? [] : self::locFields($loc));
        if ($custom) Activities::remember($member['id'], $custom);
        // Ende-zu-Ende ersetzt Klartext-Link und -Standort
        $row = array_merge($row, self::secretFields($opt['secret'] ?? null, !empty($opt['secret_loc'])));
        Db::insert('checkins', $row);
        self::trackPoint($id, $row);
        foreach ($nets as $n) Db::insert('checkin_networks', ['checkin_id' => $id, 'network_id' => $n]);
        self::companions($id, $member['id'], $nets, $opt['with'] ?? null);
        self::event($id, $member['id'], 'start');
        $after = self::load($id);
        self::notify(null, $after);
        return $after;
    }

    public static function extend(array $c, int $minutes, string $reason = '', ?array $by = null): array
    {
        $minutes = max(5, min(24 * 60, $minutes));
        $base = max((int) $c['deadline'], time());
        $reason = (string) self::text($reason, 200);
        self::event($c['id'], $by['id'] ?? $c['member_id'], 'extend', $minutes, $reason);
        return self::change($c, [
            'status' => 'active', 'deadline' => $base + $minutes * 60, 'due_at' => null, 'soon_sent' => 0,
            'extensions' => (int) $c['extensions'] + 1, 'reescalated' => 0,
        ], null, $reason);
    }

    /** Beenden. [$at]: ohne Netz gedrückt und später gesendet → echte Zeit (höchstens 12 Std. zurück, nicht vor dem Start). */
    public static function finish(array $c, ?string $closedBy = null, ?int $at = null, ?array $meter = null): array
    {
        if ($meter) Steps::applyToTrip($c, $meter['battery'], $meter['charging'], $meter['steps']);
        $now = time();
        $end = $at !== null && $at < $now && $at > max($now - 12 * 3600, (int) $c['started_at']) ? $at : $now;
        self::event($c['id'], null, 'finish', null, $closedBy);
        return self::change($c, ['status' => 'done', 'ended_at' => $end, 'closed_by' => $closedBy, 'end_kind' => 'back']);
    }

    /** Standort-Modus: 0 = live, 5/15/30/60 = alle N Minuten, -1 = nicht teilen. */
    public static function locEvery(mixed $v): int
    {
        $v = (int) $v;
        return in_array($v, [-1, 0, 5, 15, 30, 60], true) ? $v : 0;
    }

    /** Standort-Modus während der Tour ändern. „Nicht teilen“ löscht den zuletzt geteilten Standort;
     *  bei Ende-zu-Ende schickt die App dazu einen neuen Umschlag nur mit dem Tour-Link ($secret, '' = keiner). */
    public static function setLocEvery(array $c, mixed $every, ?string $secret = null): array
    {
        $e = self::locEvery($every);
        $f = ['loc_every' => $e, 'updated_at' => time()];
        if ($e < 0) {
            $f += ['lat' => null, 'lng' => null, 'acc' => null, 'loc_at' => null];
            Db::run('DELETE FROM {track} WHERE checkin_id = ?', [$c['id']]); // auch die Route verschwindet
            if ($secret !== null) $f['secret'] = $secret === '' ? null : E2e::normalize($secret);
        }
        Db::update('checkins', $f, 'id = ?', [$c['id']]);
        return self::load($c['id']);
    }

    /** Abbrechen (mit Grund) – z. B. Wanderung wegen Wetter abgesagt. */
    public static function cancel(array $c, string $reason, ?array $by = null, ?array $meter = null): array
    {
        if ($meter) Steps::applyToTrip($c, $meter['battery'], $meter['charging'], $meter['steps']);
        $reason = (string) self::text($reason, 200);
        self::event($c['id'], $by['id'] ?? $c['member_id'], 'cancel', null, $reason);
        return self::change($c, ['status' => 'done', 'ended_at' => time(), 'end_kind' => 'cancel', 'end_reason' => $reason], null, $reason);
    }

    /**
     * Neuer Standort während der Tour. $ts = Messzeit vom Handy (Unix-Sekunden): Ein älterer
     * Fix (z. B. letzter bekannter Standort) wird mit seiner echten Zeit gespeichert und überschreibt
     * nie einen neueren.
     */
    public static function location(array $c, array $loc, ?string $secret = null, ?int $ts = null): array
    {
        if ((int) ($c['loc_every'] ?? 0) < 0) return $c; // „Standort nicht teilen“
        $f = $secret !== null ? self::secretFields($secret, true) : self::locFields($loc);
        if (!$f) return $c;
        $now = time();
        if ($ts !== null && $ts > $now - 86400 && $ts < $now) $f['loc_at'] = $ts;
        self::trackPoint($c['id'], $f); // auch ein älterer Fix gehört zur Route
        if (!empty($c['loc_at']) && isset($f['loc_at']) && (int) $c['loc_at'] > $f['loc_at']) return $c;
        Db::update('checkins', $f + ['updated_at' => time()], 'id = ?', [$c['id']]);
        return self::load($c['id']);
    }

    public static function sos(array $member, string $reason, ?array $loc = null, ?string $secret = null): array
    {
        $reason = mb_substr(trim($reason) ?: 'Hilfe-Knopf', 0, 80);
        $open = self::openFor($member['id']);
        $where = $secret !== null && E2e::valid($secret, 4096) ? self::secretFields($secret, true) : self::locFields($loc);
        if ($open) {
            self::trackPoint($open['id'], $where);
            if ($open['status'] === 'sos') {
                if ($where) Db::update('checkins', $where + ['updated_at' => time()], 'id = ?', [$open['id']]);
                return self::load($open['id']);
            }
            return self::change($open, ['status' => 'sos', 'sos_at' => time(), 'sos_reason' => $reason, 'reescalated' => 0] + $where);
        }
        $now = time();
        $id = Db::id();
        Db::insert('checkins', [
            'id' => $id, 'member_id' => $member['id'], 'activity' => 'sonstiges', 'duration_min' => 0, 'status' => 'sos',
            'started_at' => $now, 'deadline' => $now, 'sos_at' => $now, 'sos_reason' => $reason, 'updated_at' => $now, 'created_at' => $now,
        ] + $where);
        self::trackPoint($id, $where);
        // Notruf geht an alle eigenen Netzwerke
        foreach (Networks::ids($member['id']) as $n) Db::insert('checkin_networks', ['checkin_id' => $id, 'network_id' => $n]);
        $after = self::load($id);
        self::notify(null, $after);
        return $after;
    }

    /** „Gesehen“. Eines reicht: Beim ersten erfahren es die anderen und die Person unterwegs. */
    public static function ack(array $c, array $member): void
    {
        if ($c['member_id'] === $member['id']) return;
        if (Db::one('SELECT 1 FROM {acks} WHERE checkin_id = ? AND member_id = ?', [$c['id'], $member['id']])) return;
        $first = empty($c['acks']);
        Db::insert('acks', ['checkin_id' => $c['id'], 'member_id' => $member['id'], 'at' => time()]);
        if ($first && in_array($c['status'], ['active'], true)) {
            $msg = Logic::acked($c, $member['name']);
            $msg['to'] = 'kidsExcept';
            $msg['except'] = $member['id'];
            self::deliver($msg, $c);
            if ($c['traveler_role'] !== 'mama') self::deliver(['to' => 'traveler'] + $msg, $c);
        }
    }

    /**
     * „Nochmal erinnern“: Die Person unterwegs (oder ein Mitreisender) erinnert das Netzwerk von Hand, solange niemand bestätigt hat.
     * @return string|null Fehlermeldung oder null
     */
    public static function nudge(array $c): ?string
    {
        if ($c['status'] !== 'active') return 'Die Meldung läuft nicht mehr.';
        if (!empty($c['acks'])) return 'Schon bestätigt.';
        $now = time();
        if ($now < Logic::nudgeAt($c, self::lastNudge($c['id']))) return 'Bitte noch kurz warten.';
        Kv::set('nudge:' . $c['id'], (string) $now);
        self::deliver(Logic::nudge($c), $c);
        return null;
    }

    public static function lastNudge(string $checkinId): ?int
    {
        $v = Kv::get('nudge:' . $checkinId);
        return $v === null ? null : (int) $v;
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
            if (!empty($d['soon'])) self::deliver(Logic::soon($after), $after);
            if (!empty($d['noack'])) self::deliver(Logic::noAck($after), $after);
            if (!empty($d['reescalate'])) self::deliver(Logic::reescalation($after), $after);
        }
        self::purgeTracks($now);
        try {
            $n += Daily::tick($now); // täglicher Check-in
        } catch (\Throwable $e) {
            error_log('Mom Watch daily tick: ' . $e->getMessage());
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

    private static function change(array $before, array $set, ?int $now = null, string $reason = ''): array
    {
        Db::update('checkins', $set + ['updated_at' => $now ?? time()], 'id = ?', [$before['id']]);
        $after = self::load($before['id']);
        self::notify($before, $after + ['event_reason' => $reason]);
        return $after;
    }

    private static function event(string $checkinId, ?string $memberId, string $type, ?int $minutes = null, ?string $reason = null): void
    {
        Db::insert('checkin_events', ['id' => Db::id(), 'checkin_id' => $checkinId, 'member_id' => $memberId, 'type' => $type,
            'minutes' => $minutes, 'reason' => $reason !== '' ? $reason : null, 'at' => time()]);
    }

    private static function text(mixed $v, int $max): ?string
    {
        $v = trim(preg_replace('/\s+/u', ' ', (string) $v) ?? '');
        return $v === '' ? null : mb_substr($v, 0, $max);
    }

    /** Nur http(s)-Links (z. B. zur Tour bei Komoot oder Outdooractive). */
    private static function url(mixed $v): ?string
    {
        $v = trim((string) $v);
        if ($v === '') return null;
        if (!preg_match('#^https?://#i', $v)) $v = 'https://' . $v;
        return filter_var($v, FILTER_VALIDATE_URL) && strlen($v) <= 500 ? $v : null;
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
        foreach (self::audience($c) as $kid) {
            if ($msg['to'] === 'kidsExcept' && $kid['id'] === ($msg['except'] ?? null)) continue;
            if ($msg['to'] === 'kidsUnacked' && in_array($kid['id'], $acked, true)) continue;
            Notify::send($kid, $msg, $c);
        }
    }

    /**
     * Ende-zu-Ende: Tour-Link und Standort stecken verschlüsselt in „secret“. Klartext-Felder werden dann geleert.
     * $hasLoc: der Umschlag enthält einen Standort (dann gilt loc_at = jetzt).
     */
    /** Höchstens so viele Punkte pro Tour (live alle 30 s ≈ 40 Stunden). */
    public const TRACK_MAX = 5000;
    /** So viele Tage nach dem Ende bleibt die Route im Verlauf (Karte, GPX, Weg nachgehen), dann wird sie gelöscht. */
    public const TRACK_KEEP_DAYS = 90;
    public const TRACK_KEEP = self::TRACK_KEEP_DAYS * 86400;

    /** Standort-Felder einer Änderung zusätzlich als Punkt der Route merken. */
    private static function trackPoint(string $id, array $f): void
    {
        $at = (int) ($f['loc_at'] ?? 0);
        $secret = $f['secret'] ?? null;
        if ($at <= 0 || ($secret === null && !isset($f['lat'], $f['lng']))) return;
        try {
            // gleiche Sekunde: der neuere Punkt ersetzt den alten
            Db::run('DELETE FROM {track} WHERE checkin_id = ? AND at = ?', [$id, $at]);
            if ((int) Db::value('SELECT COUNT(*) FROM {track} WHERE checkin_id = ?', [$id]) >= self::TRACK_MAX) return;
            Db::insert('track', ['checkin_id' => $id, 'at' => $at, 'lat' => $secret === null ? $f['lat'] : null,
                'lng' => $secret === null ? $f['lng'] : null, 'acc' => $secret === null ? ($f['acc'] ?? null) : null, 'secret' => $secret]);
        } catch (\Throwable $e) {
            error_log('Mom Watch Route: ' . $e->getMessage()); // z. B. Migration noch nicht gelaufen
        }
    }

    /**
     * Route einer Tour für die Karte: Punkte nach $since (Unix-Sekunden), zeitlich gleichmäßig auf höchstens $max
     * ausgedünnt (der letzte Punkt ist immer dabei). Bei Ende-zu-Ende liefert jeder Punkt nur seinen Umschlag.
     */
    public static function track(array $c, int $since = 0, int $max = 400): array
    {
        if ((int) ($c['loc_every'] ?? 0) < 0) return [];
        $rows = Db::all('SELECT at, lat, lng, acc, secret FROM {track} WHERE checkin_id = ? AND at > ? ORDER BY at', [$c['id'], $since]);
        $n = count($rows);
        $max = max(2, min(2000, $max));
        if ($n > $max) {
            $keep = [];
            for ($i = 0; $i < $max - 1; $i++) $keep[] = $rows[intdiv($i * $n, $max)];
            $keep[] = $rows[$n - 1];
            $rows = $keep;
        }
        return array_map(static fn($r) => $r['secret'] !== null
            ? ['at' => (int) $r['at'], 'secret' => $r['secret']]
            : ['at' => (int) $r['at'], 'lat' => (float) $r['lat'], 'lng' => (float) $r['lng'], 'acc' => $r['acc'] !== null ? (float) $r['acc'] : null], $rows);
    }

    /** Gibt es für die Tour eine Route (dann zeigt die Detailseite die Karte)? */
    public static function hasTrack(array $c): bool
    {
        if ((int) ($c['loc_every'] ?? 0) < 0) return false;
        try {
            return (bool) Db::value('SELECT 1 FROM {track} WHERE checkin_id = ? LIMIT 1', [$c['id']]);
        } catch (\Throwable $e) {
            return false;
        }
    }

    /** Welche dieser Touren haben eine Route? (für den Verlauf: eine Abfrage statt einer pro Tour) */
    public static function withTrack(array $ids): array
    {
        $ids = array_values(array_unique(array_filter($ids, static fn($x) => is_string($x) && preg_match('/^[a-f0-9]{16}$/', $x))));
        if (!$ids) return [];
        try {
            $rows = Db::all('SELECT DISTINCT checkin_id FROM {track} WHERE checkin_id IN (' . implode(',', array_fill(0, count($ids), '?')) . ')', $ids);
            return array_fill_keys(array_column($rows, 'checkin_id'), true);
        } catch (\Throwable $e) {
            return [];
        }
    }

    /** Routen beendeter Touren nach TRACK_KEEP löschen (läuft mit dem Timer). */
    public static function purgeTracks(?int $now = null): int
    {
        $now ??= time();
        try {
            return Db::run("DELETE FROM {track} WHERE checkin_id IN (SELECT id FROM {checkins} WHERE status = 'done' AND ended_at < ?)",
                [$now - self::TRACK_KEEP])->rowCount();
        } catch (\Throwable $e) {
            return 0;
        }
    }

    private static function secretFields(mixed $secret, bool $hasLoc): array
    {
        if (!is_string($secret) || !E2e::valid($secret, 4096)) return [];
        return ['secret' => E2e::normalize($secret), 'link' => null, 'lat' => null, 'lng' => null, 'acc' => null] + ($hasLoc ? ['loc_at' => time()] : []);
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
