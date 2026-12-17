<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Statistiken über die Meldungen, die eine Person sehen darf (eigene und die ihrer Netzwerke),
 * optional auf ein Netzwerk eingeschränkt. Dazu für Verwalter: Zustellung und Geräte.
 */
final class Stats
{
    public const PERIODS = [7 => '7 Tage', 30 => '30 Tage', 90 => '3 Monate', 365 => '12 Monate'];

    public static function compute(array $me, int $days = 30, ?string $networkId = null): array
    {
        $days = isset(self::PERIODS[$days]) ? $days : 30;
        $since = time() - $days * 86400;
        $netIds = Networks::ids($me['id']);
        if ($networkId !== null && !in_array($networkId, $netIds, true)) $networkId = null;
        $scope = $networkId !== null ? [$networkId] : $netIds;

        // Sichtbare Meldungen im Zeitraum (ohne Duplikate über mehrere Netzwerke)
        $params = [$since, $me['id']];
        $in = '';
        if ($scope) {
            $in = ' OR c.id IN (SELECT checkin_id FROM {checkin_networks} WHERE network_id IN (' . implode(',', array_fill(0, count($scope), '?')) . '))';
            $params = array_merge($params, $scope);
        }
        $ownClause = $networkId !== null ? '(c.member_id = ? AND c.id IN (SELECT checkin_id FROM {checkin_networks} WHERE network_id = ?))' : 'c.member_id = ?';
        if ($networkId !== null) array_splice($params, 2, 0, [$networkId]);
        $rows = Db::all("SELECT c.*, m.name AS traveler_name, m.role AS traveler_role,
                (SELECT MIN(a.at) FROM {acks} a WHERE a.checkin_id = c.id) AS first_ack
            FROM {checkins} c JOIN {members} m ON m.id = c.member_id
            WHERE c.started_at >= ? AND ($ownClause$in) ORDER BY c.started_at", $params);

        $now = time();
        $tot = ['trips' => 0, 'hours' => 0.0, 'on_time' => 0, 'finished' => 0, 'extended' => 0, 'extensions' => 0,
            'alarms' => 0, 'sos' => 0, 'cancelled' => 0, 'ack_sum' => 0, 'ack_n' => 0, 'unacked' => 0];
        $people = [];
        $acts = [];
        $weekday = array_fill(0, 7, 0);
        $hours = array_fill(0, 24, 0);
        $weeks = [];
        $tz = new \DateTimeZone('Europe/Vienna');
        $weekCount = min(12, max(1, (int) ceil($days / 7)));
        for ($i = $weekCount - 1; $i >= 0; $i--) {
            $d = (new \DateTimeImmutable('@' . ($now - $i * 7 * 86400)))->setTimezone($tz);
            $weeks[$d->format('o-W')] = ['label' => 'KW ' . (int) $d->format('W'), 'trips' => 0, 'alarms' => 0];
        }

        foreach ($rows as $c) {
            $start = (int) $c['started_at'];
            $end = $c['ended_at'] !== null ? (int) $c['ended_at'] : min($now, max($start, (int) $c['deadline']));
            $h = max(0, $end - $start) / 3600;
            $done = $c['status'] === 'done';
            $late = $c['due_at'] !== null || $c['escalated_at'] !== null;
            $alarm = $c['escalated_at'] !== null || $c['sos_at'] !== null;
            $tot['trips']++;
            $tot['hours'] += $h;
            if ($done && ($c['end_kind'] ?? '') !== 'cancel') { $tot['finished']++; if (!$late) $tot['on_time']++; }
            if (($c['end_kind'] ?? '') === 'cancel') $tot['cancelled']++;
            if ((int) $c['extensions'] > 0) $tot['extended']++;
            $tot['extensions'] += (int) $c['extensions'];
            if ($c['escalated_at'] !== null) $tot['alarms']++;
            if ($c['sos_at'] !== null) $tot['sos']++;
            $created = (int) ($c['created_at'] ?? 0) ?: $start;
            if ($c['first_ack'] !== null) { $tot['ack_sum'] += max(0, (int) $c['first_ack'] - $created); $tot['ack_n']++; } else $tot['unacked']++;

            $p = &$people[$c['member_id']];
            $p ??= ['name' => $c['traveler_name'], 'me' => $c['member_id'] === $me['id'], 'trips' => 0, 'hours' => 0.0, 'finished' => 0, 'on_time' => 0, 'alarms' => 0, 'extensions' => 0];
            $p['trips']++;
            $p['hours'] += $h;
            if ($done && ($c['end_kind'] ?? '') !== 'cancel') { $p['finished']++; if (!$late) $p['on_time']++; }
            if ($alarm) $p['alarms']++;
            $p['extensions'] += (int) $c['extensions'];
            unset($p);

            $a = Logic::actOf($c);
            $ak = !empty($c['activity_label']) ? 'eigen:' . mb_strtolower((string) $c['activity_label']) : $c['activity'];
            $acts[$ak] ??= ['label' => $a['label'], 'emoji' => $a['emoji'], 'trips' => 0, 'hours' => 0.0];
            $acts[$ak]['trips']++;
            $acts[$ak]['hours'] += $h;

            $dt = (new \DateTimeImmutable('@' . $start))->setTimezone($tz);
            $weekday[(int) $dt->format('N') - 1]++;
            $hours[(int) $dt->format('G')]++;
            $wk = $dt->format('o-W');
            if (isset($weeks[$wk])) { $weeks[$wk]['trips']++; if ($alarm) $weeks[$wk]['alarms']++; }
        }

        $pct = static fn(int $a, int $b) => $b > 0 ? (int) round($a * 100 / $b) : null;
        $people = array_values(array_map(static fn($p) => array_merge($p, ['hours' => round($p['hours'], 1), 'on_time_pct' => $pct($p['on_time'], $p['finished'])]), $people));
        usort($people, static fn($a, $b) => $b['trips'] <=> $a['trips']);
        $acts = array_values(array_map(static fn($a) => ['hours' => round($a['hours'], 1)] + $a, $acts));
        usort($acts, static fn($a, $b) => $b['trips'] <=> $a['trips']);

        $out = [
            'days' => $days,
            'period' => self::PERIODS[$days],
            'network' => $networkId,
            'networks' => array_map(static fn($n) => ['id' => $n['id'], 'name' => $n['name']], Networks::of($me['id'])),
            'totals' => [
                'trips' => $tot['trips'],
                'hours' => round($tot['hours'], 1),
                'on_time_pct' => $pct($tot['on_time'], $tot['finished']),
                'extended' => $tot['extended'],
                'extensions' => $tot['extensions'],
                'alarms' => $tot['alarms'],
                'sos' => $tot['sos'],
                'cancelled' => $tot['cancelled'],
                'ack_minutes' => $tot['ack_n'] ? round($tot['ack_sum'] / $tot['ack_n'] / 60, 1) : null,
                'unacked' => $tot['unacked'],
            ],
            'people' => $people,
            'activities' => $acts,
            'weekdays' => array_map(null, ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'], $weekday),
            'hours' => $hours,
            'weeks' => array_values($weeks),
        ];
        return $out;
    }

    /** Zustellung und Geräte der letzten Tage (nur Admin, steht im Admin-Bereich). */
    public static function ops(int $days = 30): array
    {
        $since = time() - $days * 86400;
        $log = Db::all('SELECT type, ok, detail FROM {notify_log} WHERE at >= ?', [$since]);
        $sent = count($log);
        $ok = count(array_filter($log, static fn($l) => (int) $l['ok'] === 1));
        $viaPush = count(array_filter($log, static fn($l) => (int) $l['ok'] === 1 && str_starts_with((string) $l['detail'], 'fcm:')));
        $devices = Db::all('SELECT d.last_seen_at, d.fcm_token, m.role FROM {devices} d JOIN {members} m ON m.id = d.member_id');
        $active = count(array_filter($devices, static fn($d) => (int) $d['last_seen_at'] > time() - 7 * 86400));
        return [
            'sent' => $sent,
            'delivered_pct' => $sent ? (int) round($ok * 100 / $sent) : null,
            'failed' => $sent - $ok,
            'via_push' => $viaPush,
            'via_ntfy' => $ok - $viaPush,
            'devices' => count($devices),
            'devices_push' => count(array_filter($devices, static fn($d) => !empty($d['fcm_token']))),
            'devices_active_7d' => $active,
            'members' => (int) Db::value('SELECT COUNT(*) FROM {members}'),
            'networks' => (int) Db::value('SELECT COUNT(*) FROM {networks}'),
            'days' => $days,
        ];
    }
}
