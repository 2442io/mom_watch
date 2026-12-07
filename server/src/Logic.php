<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Reine Ablauf-Logik ohne Datenbank (getestet in tests/).
 * Ein Check-in ist ein Array mit den Spalten der Tabelle checkins (+ traveler_name, handled_by_name, acks).
 */
final class Logic
{
    public const ESCALATE_AFTER_MIN = 5;   // so lange hat Mama nach Ablauf Zeit, bevor alle Kinder alarmiert werden
    public const REMIND_UNACKED_MIN = 5;   // Erinnerung an Kinder, die noch nicht „Gesehen“ gedrückt haben
    public const REESCALATE_AFTER_MIN = 10; // zweiter Alarm, wenn sich niemand kümmert

    public const ACTIVITIES = [
        'garten'    => ['Garten', '🌷'],
        'einkaufen' => ['Einkaufen', '🛒'],
        'spazieren' => ['Spazieren', '🚶‍♀️'],
        'arzt'      => ['Arzt', '🩺'],
        'besuch'    => ['Besuch', '☕'],
        'sonstiges' => ['Unterwegs', '📍'],
    ];

    public const OPEN = ['active', 'due', 'escalated', 'sos'];
    public const ALARM = ['due', 'escalated', 'sos'];

    public static function activity(string $key): array
    {
        [$label, $emoji] = self::ACTIVITIES[$key] ?? self::ACTIVITIES['sonstiges'];
        return ['label' => $label, 'emoji' => $emoji];
    }

    public static function hhmm(int $ts): string
    {
        return (new \DateTimeImmutable('@' . $ts))->setTimezone(new \DateTimeZone('Europe/Vienna'))->format('H:i');
    }

    public static function mapsUrl(array $c): ?string
    {
        if (($c['lat'] ?? null) === null || ($c['lng'] ?? null) === null) return null;
        return 'https://www.google.com/maps/search/?api=1&query=' . $c['lat'] . ',' . $c['lng'];
    }

    public static function locationText(array $c): string
    {
        $url = self::mapsUrl($c);
        if (!$url) return 'Kein Standort verfügbar.';
        return 'Standort' . (!empty($c['loc_at']) ? ' von ' . self::hhmm((int) $c['loc_at']) : '') . ': ' . $url;
    }

    /**
     * Was soll der Timer mit diesem Check-in tun?
     * @return array{update: array, remind?: bool, reescalate?: bool}|null
     */
    public static function tick(array $c, int $now): ?array
    {
        $status = $c['status'];
        if ($status === 'active') {
            $over = $now - (int) $c['deadline'];
            // Lief der Timer länger nicht (Cron alle 5 Min): Mamas Wecker klingelt da schon lange → gleich alarmieren.
            if ($over >= self::ESCALATE_AFTER_MIN * 60) {
                return ['update' => ['status' => 'escalated', 'due_at' => (int) $c['deadline'], 'escalated_at' => $now]];
            }
            if ($over >= 0) return ['update' => ['status' => 'due', 'due_at' => $now]];
            if (!(int) ($c['reminder_sent'] ?? 0) && $now - (int) $c['started_at'] >= self::REMIND_UNACKED_MIN * 60) {
                return ['update' => ['reminder_sent' => 1], 'remind' => true];
            }
            return null;
        }
        if ($status === 'due') {
            // Gezählt wird ab Ablauf der Zeit, nicht ab Erkennung: Läuft der Cron nur alle 5 Minuten,
            // kommt der Alarm trotzdem so früh wie möglich. Mamas Handy klingelt ohnehin pünktlich (lokaler Wecker).
            if ($now - (int) $c['deadline'] >= self::ESCALATE_AFTER_MIN * 60) {
                return ['update' => ['status' => 'escalated', 'escalated_at' => $now]];
            }
            return null;
        }
        if ($status === 'escalated' || $status === 'sos') {
            $since = (int) ($c['escalated_at'] ?? 0) ?: (int) ($c['sos_at'] ?? 0);
            if (empty($c['handled_by']) && !(int) ($c['reescalated'] ?? 0) && $since > 0
                && $now - $since >= self::REESCALATE_AFTER_MIN * 60) {
                return ['update' => ['reescalated' => 1], 'reescalate' => true];
            }
        }
        return null;
    }

    /**
     * Nachrichten für eine Änderung (vorher → nachher). $before = null bei neuem Check-in.
     * Ergebnis: Liste von ['to' => kids|kidsExcept|kidsUnacked|traveler, 'except' => member_id, 'type', 'title', 'body', 'priority', 'alarm']
     */
    public static function messages(?array $before, array $after): array
    {
        $out = [];
        $name = $after['traveler_name'] ?? 'Mama';
        $a = self::activity((string) $after['activity']);
        $deadline = (int) $after['deadline'];
        $prev = $before['status'] ?? null;
        $now = $after['status'];
        $wasAlarm = in_array($prev, self::ALARM, true);

        if ($prev !== $now) {
            if ($now === 'active' && $prev === null) {
                $out[] = self::msg('kids', 'checkin', 4, false, "{$a['emoji']} $name: {$a['label']}",
                    'Zurück bis ca. ' . self::hhmm($deadline) . " ({$after['duration_min']} Min). Bitte mit „Gesehen“ bestätigen.");
            } elseif ($now === 'active' && $wasAlarm) {
                $out[] = self::msg('kids', 'extended', $prev === 'due' ? 2 : 4, false,
                    $prev === 'due' ? "⏱ $name hat verlängert" : "✅ Entwarnung: $name hat sich gemeldet",
                    'Neue Rückkehrzeit: ca. ' . self::hhmm($deadline) . '.');
                $out[] = self::msg('traveler', 'stop', 1, false, '', '');
            } elseif ($now === 'due') {
                // Mamas Handy klingelt schon durch den eigenen Wecker – das hier ist die Absicherung vom Server.
                $out[] = self::msg('traveler', 'due', 5, true, '⏰ Zeit ist um!', 'Alles in Ordnung? Bitte „Bin zurück“ oder „+15 Min“ drücken.');
                $out[] = self::msg('kids', 'due', 2, false, "⏰ $name: Zeit abgelaufen",
                    "Der Alarm läuft gerade bei $name. Meldet sie sich nicht innerhalb von " . self::ESCALATE_AFTER_MIN . ' Min, kommt ein Alarm.');
            } elseif ($now === 'escalated') {
                $out[] = self::msg('kids', 'escalated', 5, true, "🚨 $name meldet sich nicht!",
                    "{$a['label']}, sollte um " . self::hhmm($deadline) . ' zurück sein. ' . self::locationText($after)
                    . ' Bitte anrufen und „Ich kümmere mich“ drücken.');
            } elseif ($now === 'sos') {
                $out[] = self::msg('kids', 'sos', 5, true, "🆘 $name braucht Hilfe!",
                    ($after['sos_reason'] ?: 'Hilfe-Knopf gedrückt') . '. ' . self::locationText($after));
            } elseif ($now === 'done') {
                $out[] = self::msg('kids', 'done', $wasAlarm ? 4 : 2, false,
                    $wasAlarm ? "✅ $name: alles in Ordnung" : "🏠 $name ist zurück",
                    !empty($after['closed_by']) ? "Beendet von {$after['closed_by']}." : "{$a['label']} beendet.");
                $out[] = self::msg('traveler', 'stop', 1, false, '', '');
            }
        } elseif ($now === 'active' && $before !== null && (int) $before['deadline'] !== $deadline) {
            $out[] = self::msg('kids', 'extended', 2, false, "⏱ $name hat verlängert",
                'Neue Rückkehrzeit: ca. ' . self::hhmm($deadline) . '.');
        }

        if (!empty($after['handled_by']) && empty($before['handled_by'])) {
            $m = self::msg('kidsExcept', 'handled', 4, false, '👉 ' . ($after['handled_by_name'] ?? 'Jemand') . ' kümmert sich', "um $name.");
            $m['except'] = $after['handled_by'];
            $out[] = $m;
            $out[] = self::msg('traveler', 'handled', 4, false, '👉 ' . ($after['handled_by_name'] ?? 'Jemand') . ' kümmert sich um dich', 'Hilfe ist unterwegs.');
        }
        return $out;
    }

    public static function reminder(array $c): array
    {
        return self::msg('kidsUnacked', 'remind', 4, false,
            '🔔 Erinnerung: ' . ($c['traveler_name'] ?? 'Mama') . ' ist unterwegs', 'Bitte kurz mit „Gesehen“ bestätigen.');
    }

    public static function reescalation(array $c): array
    {
        $a = self::activity((string) $c['activity']);
        return self::msg('kids', 'escalated', 5, true,
            '🚨 NOCH IMMER: ' . ($c['traveler_name'] ?? 'Mama') . ' braucht Hilfe!',
            "{$a['label']}. Niemand hat „Ich kümmere mich“ gedrückt. " . self::locationText($c));
    }

    private static function msg(string $to, string $type, int $priority, bool $alarm, string $title, string $body): array
    {
        return compact('to', 'type', 'priority', 'alarm', 'title', 'body');
    }
}
