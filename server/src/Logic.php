<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Reine Ablauf-Logik ohne Datenbank (getestet in tests/).
 * Ein Check-in ist ein Array mit den Spalten der Tabelle checkins (+ traveler_name, handled_by_name, acks).
 */
final class Logic
{
    public const ESCALATE_AFTER_MIN = 5;    // so lange (Countdown) nach Ablauf, bevor das Netzwerk alarmiert wird
    public const SOON_BEFORE_MIN = 15;      // Erinnerung an die Person unterwegs: gleich ist das Zeitfenster um
    public const REMIND_UNACKED_MIN = 10;   // hat noch niemand „Gesehen“ gedrückt → Erinnerung ans Netzwerk
    public const NOACK_WARN_MIN = 15;
    public const NUDGE_FIRST_MIN = 3;       // „Nochmal erinnern“ frühestens 3 Min. nach dem Melden …
    public const NUDGE_EVERY_MIN = 5;       // … und dann höchstens alle 5 Min.
       // … und noch immer niemand → Hinweis an die Person unterwegs
    public const REESCALATE_AFTER_MIN = 10; // zweiter Alarm, wenn sich niemand kümmert

    public const ACTIVITIES = [
        'garten'    => ['Garten', '🌷'],
        'einkaufen' => ['Einkaufen', '🛒'],
        'spazieren' => ['Spazieren', '🚶‍♀️'],
        'gassi'     => ['Gassi gehen', '🐕'],
        'arzt'      => ['Arzt', '🩺'],
        'apotheke'  => ['Apotheke', '💊'],
        'friseur'   => ['Friseur', '💇‍♀️'],
        'besuch'    => ['Besuch', '☕'],
        'kirche'    => ['Kirche', '⛪'],
        'friedhof'  => ['Friedhof', '🕯️'],
        'post'      => ['Post & Bank', '🏦'],
        'wandern'   => ['Wandern', '🥾'],
        'rad'       => ['Radfahren', '🚲'],
        'laufen'    => ['Laufen', '🏃'],
        'schwimmen' => ['Schwimmen', '🏊'],
        'ski'       => ['Skifahren', '⛷️'],
        'auto'      => ['Autofahrt', '🚗'],
        'arbeit'    => ['Arbeit', '💼'],
        'reise'     => ['Reise', '🧳'],
        'sonstiges' => ['Unterwegs', '📍'],
    ];

    public const OPEN = ['active', 'due', 'escalated', 'sos'];
    public const ALARM = ['due', 'escalated', 'sos'];

    public static function activity(string $key): array
    {
        [$label, $emoji] = self::ACTIVITIES[$key] ?? self::ACTIVITIES['sonstiges'];
        return ['label' => $label, 'emoji' => $emoji];
    }

    /** Aktivität einer Meldung – auch eine eigene („Auszeit“ 🧘). */
    public static function actOf(array $c): array
    {
        $a = self::activity((string) ($c['activity'] ?? 'sonstiges'));
        if (!empty($c['activity_label'])) $a['label'] = (string) $c['activity_label'];
        if (!empty($c['emoji'])) $a['emoji'] = (string) $c['emoji'];
        return $a;
    }

    /** Aktivitäten, von denen man zurückkommt („Bin zurück“). Sonst – Reise, Besuch, Arbeitsweg, eigene – „Bin angekommen“. */
    public const ROUND_TRIP = [
        'garten', 'einkaufen', 'spazieren', 'gassi', 'arzt', 'apotheke', 'friseur', 'kirche', 'friedhof', 'post',
        'wandern', 'rad', 'laufen', 'schwimmen', 'ski',
    ];

    public static function roundTrip(array $c): bool
    {
        return empty($c['activity_label']) && in_array((string) ($c['activity'] ?? ''), self::ROUND_TRIP, true);
    }

    /** Text des Knopfs zum Beenden: „Bin zurück“ oder „Bin angekommen“. */
    public static function finishLabel(array $c): string
    {
        return self::roundTrip($c) ? 'Bin zurück' : 'Bin angekommen';
    }

    /** Titel einer Meldung: eigener Titel oder die Aktivität. */
    public static function label(array $c): string
    {
        $t = trim((string) ($c['title'] ?? ''));
        return $t !== '' ? $t : self::actOf($c)['label'];
    }

    /**
     * Teilen-Knopf: fertiger Text für WhatsApp, Signal, SMS … (wie in der App, lib/services/trip_share.dart).
     * Tour-Link nur, wenn er nicht Ende-zu-Ende verschlüsselt ist (sonst hängt ihn der Browser an),
     * Standort nur im Alarmfall.
     */
    public static function shareText(array $c, string $meId, ?int $now = null): string
    {
        $now ??= time();
        $tz = new \DateTimeZone('Europe/Vienna');
        $day = static fn(int $ts) => (new \DateTimeImmutable('@' . $ts))->setTimezone($tz)->format('Y-m-d');
        $at = static fn(int $ts) => ($day($ts) !== $day($now) ? (new \DateTimeImmutable('@' . $ts))->setTimezone($tz)->format('j.n. ') : '') . self::hhmm($ts);
        $a = self::actOf($c);
        $title = trim((string) ($c['title'] ?? ''));
        $what = $a['emoji'] . ' ' . $a['label'] . ($title !== '' && $title !== $a['label'] ? ' – ' . $title : '');
        $own = ($c['member_id'] ?? '') === $meId;
        $name = (string) ($c['traveler_name'] ?? '');
        $with = implode(', ', array_column(array_filter($c['companions'] ?? [], static fn($x) => $x['id'] !== $meId), 'name'));
        $start = (int) $c['started_at'];
        $back = $at((int) $c['deadline']);
        $planned = $start > $now;
        $status = (string) ($c['status'] ?? 'active');
        $lines = [];
        if ($status === 'sos') {
            $r = (string) ($c['sos_reason'] ?? '') ?: 'Notfall';
            $lines[] = $own ? "🆘 Ich brauche Hilfe: $r" : "🆘 $name hat Hilfe gerufen: $r";
            $lines[] = $what;
        } elseif (in_array($status, ['due', 'escalated'], true) && !$own) {
            $lines[] = "⚠️ $name wollte um $back zurück sein und hat sich noch nicht gemeldet.";
            $lines[] = $what;
        } else {
            $subj = $own ? 'Ich bin' : "$name ist";
            $lines[] = $subj . ($planned ? ' ab ' . $at($start) : '') . ($with !== '' ? " mit $with" : '') . " unterwegs: $what.";
            $end = self::roundTrip($c) ? "zurück um ca. $back" : "Ankunft ca. $back";
            $lines[] = $planned ? ucfirst($end) . '.' : 'Seit ' . $at($start) . ", $end.";
        }
        $link = (string) ($c['link'] ?? '');
        if ($link !== '' && preg_match('~^https?://~i', $link)) $lines[] = "Tour: $link";
        if (in_array($status, self::ALARM, true) && ($map = self::mapsUrl($c))) {
            $lines[] = 'Letzter Standort' . (!empty($c['loc_at']) ? ' (' . $at((int) $c['loc_at']) . ')' : '') . ": $map";
        }
        return implode("\n", $lines);
    }

    /** „9:00–15:30“ bzw. mit Tag, wenn nicht heute. */
    public static function window(array $c): string
    {
        $tz = new \DateTimeZone('Europe/Vienna');
        $a = (new \DateTimeImmutable('@' . (int) $c['started_at']))->setTimezone($tz);
        $b = (new \DateTimeImmutable('@' . (int) $c['deadline']))->setTimezone($tz);
        $today = (new \DateTimeImmutable('now', $tz))->format('Y-m-d');
        $fmt = static fn(\DateTimeImmutable $d) => ($d->format('Y-m-d') !== $today ? $d->format('j.n. ') : '') . $d->format('H:i');
        return $fmt($a) . '–' . ($a->format('Y-m-d') === $b->format('Y-m-d') ? $b->format('H:i') : $fmt($b));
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
        if (!$url && !empty($c['secret']) && !empty($c['loc_at'])) {
            return 'Standort von ' . self::hhmm((int) $c['loc_at']) . ' ist verschlüsselt: in der App oder über „Karte“ öffnen.';
        }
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
            // 15 Minuten vor Ende: Person unterwegs erinnern (verlängern, beenden, abbrechen). Mama hat ihren eigenen Wecker.
            $left = (int) $c['deadline'] - $now;
            if (!(int) ($c['soon_sent'] ?? 0) && ($c['traveler_role'] ?? 'kind') !== 'mama' && $left <= self::SOON_BEFORE_MIN * 60
                && (int) $c['deadline'] - (int) $c['started_at'] > self::SOON_BEFORE_MIN * 60 && $now >= (int) $c['started_at']) {
                return ['update' => ['soon_sent' => 1], 'soon' => true];
            }
            // Ein „Gesehen“ reicht. Solange es fehlt: erst das Netzwerk erinnern, dann die Person selbst informieren.
            if (empty($c['acks'])) {
                $since = $now - (int) ($c['created_at'] ?? 0 ?: $c['started_at']);
                $r = (int) ($c['reminder_sent'] ?? 0);
                if ($r === 0 && $since >= self::REMIND_UNACKED_MIN * 60) return ['update' => ['reminder_sent' => 1], 'remind' => true];
                if ($r === 1 && $since >= self::NOACK_WARN_MIN * 60) return ['update' => ['reminder_sent' => 2], 'noack' => true];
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
        // gemeinsame Tour: „Christoph + Brigitte, Anna“
        if (!empty($after['companions'])) $name .= ' + ' . implode(', ', array_column($after['companions'], 'name'));
        $a = self::actOf($after);
        $a['label'] = self::label($after);
        $reason = trim((string) ($after['event_reason'] ?? ''));
        $deadline = (int) $after['deadline'];
        $prev = $before['status'] ?? null;
        $now = $after['status'];
        $wasAlarm = in_array($prev, self::ALARM, true);

        if ($prev !== $now) {
            if ($now === 'active' && $prev === null) {
                $planned = (int) $after['started_at'] > (int) ($after['created_at'] ?? 0 ?: $after['started_at']) + 120;
                $out[] = self::msg('kids', 'checkin', 4, false, "{$a['emoji']} $name: {$a['label']}",
                    ($planned ? 'Geplant ' . self::window($after) . '. ' : (self::roundTrip($after) ? 'Zurück' : 'Angekommen') . ' bis ca. ' . self::hhmm($deadline) . '. ')
                    . (!empty($after['link']) ? $after['link'] . ' ' : (!empty($after['secret']) ? 'Details (verschlüsselt) in der App. ' : '')) . 'Bitte mit „Gesehen“ bestätigen.');
            } elseif ($now === 'active' && $wasAlarm) {
                $out[] = self::msg('kids', 'extended', $prev === 'due' ? 2 : 4, false,
                    $prev === 'due' ? "⏱ $name hat verlängert" : "✅ Entwarnung: $name hat sich gemeldet",
                    'Neue Rückkehrzeit: ca. ' . self::hhmm($deadline) . '.' . ($reason !== '' ? " Grund: $reason" : ''));
                $out[] = self::msg('traveler', 'stop', 1, false, '', '');
            } elseif ($now === 'due') {
                // Mamas Handy klingelt schon durch den eigenen Wecker – das hier ist die Absicherung vom Server.
                $out[] = self::msg('traveler', 'due', 5, true, '⏰ Zeit ist um!', 'Alles in Ordnung? Bitte „' . self::finishLabel($after) . '“ oder „+15 Min“ drücken.');
                $out[] = self::msg('kids', 'due', 2, false, "⏰ $name: Zeit abgelaufen",
                    "Der Alarm läuft gerade bei $name. Meldet sie sich nicht innerhalb von " . self::ESCALATE_AFTER_MIN . ' Min, kommt ein Alarm.');
            } elseif ($now === 'escalated') {
                $out[] = self::msg('kids', 'escalated', 5, true, "🚨 $name meldet sich nicht!",
                    "{$a['label']}, sollte um " . self::hhmm($deadline) . ' zurück sein. ' . self::locationText($after)
                    . ' Bitte anrufen und „Ich kümmere mich“ drücken.');
            } elseif ($now === 'sos') {
                $out[] = self::msg('kids', 'sos', 5, true, "🆘 $name braucht Hilfe!",
                    ($after['sos_reason'] ?: 'Hilfe-Knopf gedrückt') . '. ' . self::locationText($after));
            } elseif ($now === 'done' && ($after['end_kind'] ?? '') === 'cancel') {
                $out[] = self::msg('kids', 'done', $wasAlarm ? 4 : 2, false, "✖️ $name hat abgebrochen: {$a['label']}",
                    $reason !== '' ? "Grund: $reason" : 'Ohne Angabe von Gründen.');
                $out[] = self::msg('traveler', 'stop', 1, false, '', '');
            } elseif ($now === 'done') {
                $out[] = self::msg('kids', 'done', $wasAlarm ? 4 : 2, false,
                    $wasAlarm ? "✅ $name: alles in Ordnung" : (self::roundTrip($after) ? "🏠 $name ist zurück" : "📍 $name ist angekommen"),
                    !empty($after['closed_by']) ? "Beendet von {$after['closed_by']}." : "{$a['label']} beendet.");
                $out[] = self::msg('traveler', 'stop', 1, false, '', '');
            }
        } elseif ($now === 'active' && $before !== null && (int) $before['deadline'] !== $deadline) {
            $out[] = self::msg('kids', 'extended', 2, false, "⏱ $name hat verlängert",
                'Neue Rückkehrzeit: ca. ' . self::hhmm($deadline) . '.' . ($reason !== '' ? " Grund: $reason" : ''));
        }

        if (!empty($after['handled_by']) && empty($before['handled_by'])) {
            $m = self::msg('kidsExcept', 'handled', 4, false, '👉 ' . ($after['handled_by_name'] ?? 'Jemand') . ' kümmert sich', "um $name.");
            $m['except'] = $after['handled_by'];
            $out[] = $m;
            $out[] = self::msg('traveler', 'handled', 4, false, '👉 ' . ($after['handled_by_name'] ?? 'Jemand') . ' kümmert sich um dich', 'Hilfe ist unterwegs.');
        }
        return $out;
    }

    /** Ab wann darf die Person unterwegs ihr Netzwerk von Hand erinnern? $last = letzte Erinnerung. */
    public static function nudgeAt(array $c, ?int $last): int
    {
        $from = (int) ($c['created_at'] ?? 0 ?: $c['started_at']) + self::NUDGE_FIRST_MIN * 60;
        return max($from, $last !== null ? $last + self::NUDGE_EVERY_MIN * 60 : 0);
    }

    /** „Nochmal erinnern“ von der Person unterwegs: an alle, die noch nicht bestätigt haben, mit Ton (auch bei Lautlos). */
    public static function nudge(array $c): array
    {
        $m = self::msg('kidsUnacked', 'nudge', 5, false,
            '🔔 ' . ($c['traveler_name'] ?? 'Jemand') . ' bittet um Bestätigung',
            self::label($c) . ', zurück bis ' . self::hhmm((int) $c['deadline']) . '. Bitte kurz „Gesehen“ tippen, einer reicht.');
        $m['loud'] = true;
        return $m;
    }

    public static function reminder(array $c): array
    {
        return self::msg('kids', 'remind', 4, false,
            '🔔 Noch niemand hat bestätigt: ' . ($c['traveler_name'] ?? 'Mama') . ' – ' . self::label($c), 'Bitte kurz mit „Gesehen“ bestätigen. Einer reicht.');
    }

    /** 15 Minuten vor Ende, an die Person unterwegs. */
    public static function soon(array $c): array
    {
        return self::msg('traveler', 'soon', 4, false, '⏳ Noch ' . self::SOON_BEFORE_MIN . ' Minuten: ' . self::label($c),
            'Zurück bis ' . self::hhmm((int) $c['deadline']) . '. Verlängern, beenden oder abbrechen?');
    }

    /** Niemand hat bestätigt – die Person unterwegs soll es wissen. */
    public static function noAck(array $c): array
    {
        return self::msg('traveler', 'noack', 3, false, '⚠️ Noch niemand hat deine Meldung gesehen',
            self::label($c) . ': Ruf zur Sicherheit kurz jemanden an.');
    }

    /** Erstes „Gesehen“: die anderen wissen, dass jemand dran ist. */
    public static function acked(array $c, string $byName): array
    {
        return self::msg('kids', 'acked', 2, false, "👍 $byName hat bestätigt",
            ($c['traveler_name'] ?? '') . ': ' . self::label($c) . ', zurück bis ' . self::hhmm((int) $c['deadline']) . '.');
    }

    public static function reescalation(array $c): array
    {
        $a = self::actOf($c);
        return self::msg('kids', 'escalated', 5, true,
            '🚨 NOCH IMMER: ' . ($c['traveler_name'] ?? 'Mama') . ' braucht Hilfe!',
            "{$a['label']}. Niemand hat „Ich kümmere mich“ gedrückt. " . self::locationText($c));
    }

    private static function msg(string $to, string $type, int $priority, bool $alarm, string $title, string $body): array
    {
        return compact('to', 'type', 'priority', 'alarm', 'title', 'body');
    }
}
