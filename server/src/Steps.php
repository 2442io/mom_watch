<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Akku und Schritte pro Tour, Schritte pro Tag und die Schritt-Statistik (Tag, Woche, Monat, Jahr).
 *
 * Schritte zählen NUR, solange die Person selbst unterwegs ist (eigene laufende Tour). Außerhalb einer Tour
 * wird nichts erfasst (Christophs Wunsch, 0.39.0).
 * Die Android-App zählt mit dem Schrittzähler des Handys und meldet steps_life: eine Gesamtsumme, die nie
 * kleiner wird (auch nicht nach einem Neustart). Schritte einer Tour = Gesamtsumme zuletzt − Gesamtsumme beim Start.
 * Die Tages-Statistik entsteht hier auf dem Server aus dem Zuwachs der Tour-Schritte (an dem Tag, an dem sie
 * dazukommen). Das früher gemeldete steps_days (ganzer Tag) wird ignoriert, auch von alten App-Versionen.
 * Web-App und iPhone haben keinen Schrittzähler: Bei ihnen bleibt das leer.
 */
final class Steps
{
    public const PERIODS = ['day', 'week', 'month', 'year'];
    /** Mehr Schritte an einem Tag gelten als Messfehler. */
    public const MAX_DAY = 150000;
    /** So lange gelten zuletzt gemeldete Werte als frisch genug für den Start einer Tour. */
    private const FRESH = 30 * 60;

    /** Akku/Schritte aus einer App-Anfrage: ['battery' => ?int, 'charging' => ?bool, 'steps' => ?int]. */
    public static function meterIn(mixed $m): array
    {
        $m = is_array($m) ? $m : [];
        $b = isset($m['battery']) && is_numeric($m['battery']) ? max(0, min(100, (int) $m['battery'])) : null;
        $s = isset($m['steps']) && is_numeric($m['steps']) && (int) $m['steps'] >= 0 ? (int) $m['steps'] : null;
        return ['battery' => $b, 'charging' => array_key_exists('charging', $m) ? !empty($m['charging']) : null, 'steps' => $s];
    }

    /** Felder für eine neue Tour: Akku und Schritte zu Beginn (aus der Anfrage, sonst frisch gemeldete Werte der Person). */
    public static function startFields(array $member, array $meter, bool $startsNow): array
    {
        if (!$startsNow) return []; // geplante Tour: Werte kommen mit der ersten Meldung nach dem Start
        $r = Db::one('SELECT battery, battery_at, steps_life, steps_at FROM {members} WHERE id = ?', [$member['id']]) ?? [];
        $fresh = static fn($at) => $at !== null && (int) $at > time() - self::FRESH;
        $b = $meter['battery'] ?? ($fresh($r['battery_at'] ?? null) && ($r['battery'] ?? null) !== null ? (int) $r['battery'] : null);
        $s = $meter['steps'] ?? ($fresh($r['steps_at'] ?? null) && ($r['steps_life'] ?? null) !== null ? (int) $r['steps_life'] : null);
        $f = [];
        if ($b !== null) $f += ['battery_start' => $b, 'battery_end' => $b];
        if ($s !== null) $f += ['steps_start' => $s, 'steps' => 0];
        return $f;
    }

    /**
     * Neue Werte in eine laufende (oder gerade endende) Tour der Person eintragen.
     * Fehlt der Startwert (geplante Tour, alte App), wird der erste Wert zum Start.
     */
    public static function applyToTrip(array $c, ?int $battery, ?bool $charging, ?int $life): void
    {
        $f = [];
        $added = 0;
        if ($battery !== null) {
            if ($c['battery_start'] === null) $f['battery_start'] = $battery;
            $f['battery_end'] = $battery;
            // Geladen: Ladekabel dran oder der Akku ist merklich gestiegen
            $prev = $c['battery_end'] ?? $c['battery_start'];
            if ($charging === true || ($prev !== null && $battery > (int) $prev + 2)) $f['battery_charged'] = 1;
        }
        if ($life !== null) {
            if ($c['steps_start'] === null || $life < (int) $c['steps_start']) {
                $f['steps_start'] = $life; // App neu installiert o. Ä.: ab hier zählen
                $f['steps'] = (int) ($c['steps'] ?? 0);
            } else {
                $f['steps'] = max((int) ($c['steps'] ?? 0), min(self::MAX_DAY * 14, $life - (int) $c['steps_start']));
                $added = $f['steps'] - (int) ($c['steps'] ?? 0);
            }
        }
        if ($f) Db::update('checkins', $f, 'id = ?', [$c['id']]);
        // Tages-Statistik: nur was auf dieser Tour dazugekommen ist, am heutigen Tag
        if ($added > 0 && !empty($c['member_id'])) self::addDay((string) $c['member_id'], null, $added);
    }

    /**
     * Meldung der App: Akku und Schritte in die laufende eigene Tour. Touren, bei denen die Person nur mitgeht,
     * zählen nicht (dort zählt das Handy der meldenden Person). Ohne eigene Tour wird kein Schritt erfasst.
     * $days (Schritte pro Tag von App-Versionen vor 0.39.0, ganzer Tag) wird bewusst nicht mehr gespeichert.
     */
    public static function report(array $me, ?int $battery, ?bool $charging, ?int $life, array $days = []): void
    {
        self::tripOnly();
        $now = time();
        if ($life !== null && $life >= 0) Db::update('members', ['steps_life' => $life, 'steps_at' => $now], 'id = ?', [$me['id']]);
        foreach (Db::all("SELECT * FROM {checkins} WHERE member_id = ? AND status <> 'done' AND started_at <= ?", [$me['id'], $now]) as $c) {
            self::applyToTrip($c, $battery, $charging, $life);
        }
    }

    /** Tour-Schritte zur Tages-Statistik addieren ($day 'Y-m-d', null = heute in Wien). Gedeckelt auf MAX_DAY pro Tag. */
    public static function addDay(string $memberId, ?string $day, int $steps): void
    {
        if ($steps <= 0) return;
        $day ??= (new \DateTimeImmutable('now', new \DateTimeZone('Europe/Vienna')))->format('Y-m-d');
        $old = Db::value('SELECT steps FROM {steps_daily} WHERE member_id = ? AND day = ?', [$memberId, $day]);
        if ($old === null) Db::insert('steps_daily', ['member_id' => $memberId, 'day' => $day, 'steps' => min(self::MAX_DAY, $steps), 'updated_at' => time()]);
        else Db::update('steps_daily', ['steps' => min(self::MAX_DAY, (int) $old + $steps), 'updated_at' => time()], 'member_id = ? AND day = ?', [$memberId, $day]);
    }

    /**
     * Einmalig nach dem Update auf 0.39.0: Bis dahin standen in steps_daily die Schritte des ganzen Tages.
     * Die werden gelöscht und aus den Tour-Schritten neu aufgebaut (Tag = Start der Tour).
     */
    public static function tripOnly(): void
    {
        if (Kv::get('steps_trip_only') !== null) return;
        Kv::set('steps_trip_only', (string) time());
        Db::run('DELETE FROM {steps_daily}');
        $tz = new \DateTimeZone('Europe/Vienna');
        foreach (Db::all('SELECT member_id, started_at, steps FROM {checkins} WHERE steps > 0') as $c) {
            self::addDay((string) $c['member_id'], (new \DateTimeImmutable('@' . (int) $c['started_at']))->setTimezone($tz)->format('Y-m-d'), (int) $c['steps']);
        }
    }

    /**
     * Statistik: $period day|week|month|year, $offset 0 = jetzt, 1 = davor …; $networkId = nur dieses Netzwerk, sonst
     * ich und alle aus meinen Netzwerken. Mama-Handys zählen mit (wenn sie die Android-App haben).
     */
    public static function stats(array $me, string $period = 'week', int $offset = 0, ?string $networkId = null, ?string $today = null): array
    {
        self::tripOnly();
        $period = in_array($period, self::PERIODS, true) ? $period : 'week';
        $offset = max(0, min(400, $offset));
        $tz = new \DateTimeZone('Europe/Vienna');
        $now = new \DateTimeImmutable($today ?? 'today', $tz);
        $now = $now->setTime(0, 0);
        [$from, $to] = match ($period) {
            'day' => [$s = $now->modify("-$offset days"), $s->modify('+1 day')],
            'week' => [$s = $now->modify('monday this week')->modify("-$offset weeks"), $s->modify('+1 week')],
            'month' => [$s = $now->modify('first day of this month')->modify("-$offset months"), $s->modify('+1 month')],
            default => [$s = $now->setDate((int) $now->format('Y') - $offset, 1, 1), $s->modify('+1 year')],
        };
        $mine = Networks::of($me['id']);
        $netIds = array_column($mine, 'id');
        if ($networkId !== null && !in_array($networkId, $netIds, true)) $networkId = null;
        $people = $networkId !== null ? Networks::members($networkId) : array_merge([Members::get($me['id']) ?? $me], Networks::peers($me['id']));
        $ids = array_values(array_unique(array_column($people, 'id')));
        $names = array_column($people, 'name', 'id');

        // Balken: Tage (Tag/Woche/Monat) oder Monate (Jahr)
        $buckets = [];
        if ($period === 'year') {
            for ($m = 0; $m < 12; $m++) $buckets[] = $from->modify("+$m months")->format('Y-m');
        } else {
            for ($d = $from; $d < $to; $d = $d->modify('+1 day')) $buckets[] = $d->format('Y-m-d');
        }
        $index = array_flip($buckets);
        $fromS = $from->format('Y-m-d');
        $toS = $to->format('Y-m-d');
        $rows = [];
        $counts = [];
        $more = false;
        if ($ids) {
            $in = implode(',', array_fill(0, count($ids), '?'));
            $rows = Db::all("SELECT member_id, day, steps FROM {steps_daily} WHERE member_id IN ($in) AND day >= ? AND day < ?", array_merge($ids, [$fromS, $toS]));
            $counts = array_flip(array_column(Db::all("SELECT DISTINCT member_id FROM {steps_daily} WHERE member_id IN ($in)", $ids), 'member_id'));
            $more = (bool) Db::value("SELECT 1 FROM {steps_daily} WHERE member_id IN ($in) AND day < ? AND steps > 0 LIMIT 1", array_merge($ids, [$fromS]));
        }
        $per = [];
        foreach ($ids as $id) $per[$id] = ['series' => array_fill(0, count($buckets), 0), 'total' => 0, 'days' => 0, 'best' => 0, 'best_day' => null];
        foreach ($rows as $r) {
            $p = &$per[$r['member_id']];
            $n = (int) $r['steps'];
            $k = $period === 'year' ? substr((string) $r['day'], 0, 7) : (string) $r['day'];
            if (isset($index[$k])) $p['series'][$index[$k]] += $n;
            $p['total'] += $n;
            if ($n > 0) $p['days']++;
            if ($n > $p['best']) { $p['best'] = $n; $p['best_day'] = (string) $r['day']; }
            unset($p);
        }
        // Tag: Vergleich mit dem Schnitt der 7 Tage davor
        $avg7 = [];
        if ($period === 'day' && $ids) {
            $in = implode(',', array_fill(0, count($ids), '?'));
            foreach (Db::all("SELECT member_id, SUM(steps) AS s, COUNT(*) AS n FROM {steps_daily} WHERE member_id IN ($in) AND day >= ? AND day < ? AND steps > 0 GROUP BY member_id",
                array_merge($ids, [$from->modify('-7 days')->format('Y-m-d'), $fromS])) as $r) {
                $avg7[$r['member_id']] = (int) round((int) $r['s'] / max(1, (int) $r['n']));
            }
        }
        $out = [];
        foreach ($per as $id => $p) {
            $out[] = [
                'id' => $id, 'name' => (string) ($names[$id] ?? '?'), 'me' => $id === $me['id'],
                'series' => $p['series'], 'total' => $p['total'], 'days' => $p['days'],
                'avg' => $p['days'] ? (int) round($p['total'] / $p['days']) : 0,
                'best' => $p['best'], 'best_day' => $p['best_day'],
                'avg7' => $period === 'day' ? ($avg7[$id] ?? null) : null,
                'counts' => isset($counts[$id]),
            ];
        }
        // Wer zählt, nach Schritten; wer (noch) nichts zählt, ans Ende
        usort($out, static fn($a, $b) => [$b['counts'], $b['total'], $a['name']] <=> [$a['counts'], $a['total'], $b['name']]);
        return [
            'period' => $period, 'offset' => $offset, 'label' => self::label($period, $from, $offset),
            'from' => $fromS, 'to' => $toS, 'network' => $networkId,
            'networks' => array_map(static fn($n) => ['id' => $n['id'], 'name' => $n['name']], $mine),
            'buckets' => $buckets, 'people' => $out, 'more' => $more,
        ];
    }

    /** „Heute“, „Diese Woche“, „KW 50 · 7.12.–13.12.“, „Dezember 2026“, „2026“ (deutsch, fürs Web). */
    public static function label(string $period, \DateTimeImmutable $from, int $offset): string
    {
        $months = ['Jänner', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
        return match ($period) {
            'day' => $offset === 0 ? 'Heute' : ($offset === 1 ? 'Gestern' : ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][(int) $from->format('N') - 1] . ' ' . $from->format('j.n.Y')),
            'week' => $offset === 0 ? 'Diese Woche' : ($offset === 1 ? 'Letzte Woche' : 'KW ' . (int) $from->format('W') . ' · ' . $from->format('j.n.') . '–' . $from->modify('+6 days')->format('j.n.')),
            'month' => $months[(int) $from->format('n') - 1] . ' ' . $from->format('Y'),
            default => $from->format('Y'),
        };
    }

    /** Kurzer Text für den Verlauf: „🔋 −12 % · 👣 4.210 Schritte“ (leer, wenn nichts bekannt). */
    public static function tripLine(array $c): string
    {
        $parts = [];
        if (($c['battery_start'] ?? null) !== null && ($c['battery_end'] ?? null) !== null) {
            $parts[] = !empty($c['battery_charged'])
                ? '🔋 ' . (int) $c['battery_start'] . ' → ' . (int) $c['battery_end'] . ' % (geladen)'
                : '🔋 −' . max(0, (int) $c['battery_start'] - (int) $c['battery_end']) . ' % (' . (int) $c['battery_start'] . ' → ' . (int) $c['battery_end'] . ' %)';
        }
        if (($c['steps'] ?? null) !== null) $parts[] = '👣 ' . number_format((int) $c['steps'], 0, ',', '.') . ' Schritte';
        return implode(' · ', $parts);
    }
}
