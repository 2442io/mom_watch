<?php
declare(strict_types=1);

namespace MomWatch;

/**
 * Benachrichtigungen: Android-App über Firebase Cloud Messaging, Web-App (PWA, z. B. iPhone vom Home-Bildschirm) über
 * Web-Push, und ntfy (https://ntfy.sh, kostenlos) als Rückfall und bei Alarmen zusätzlich.
 * Jedes Kind hat ein eigenes, zufälliges ntfy-Thema.
 * Die Knöpfe „Gesehen“ und „Ich kümmere mich“ sind signierte Links, die ohne Anmeldung funktionieren.
 */
final class Notify
{
    /** Für Tests: fn(string $url, array $payload): array{ok: bool, detail: string} */
    public static $transport = null;

    /**
     * An eine Person schicken: zuerst an ihre gekoppelten Android-Geräte (FCM). Klappt das nicht oder hat sie keines
     * (z. B. iPhone), dann über ihr ntfy-Thema.
     */
    public static function send(array $member, array $msg, ?array $checkin = null): bool
    {
        $devices = Fcm::enabled()
            ? Db::all("SELECT id, fcm_token FROM {devices} WHERE member_id = ? AND fcm_token IS NOT NULL AND fcm_token <> ''", [$member['id']])
            : [];
        $sent = false;
        foreach ($devices as $d) {
            $r = Fcm::send($d['fcm_token'], [
                'type' => $msg['type'], 'title' => $msg['title'], 'body' => $msg['body'],
                'alarm' => !empty($msg['alarm']) ? '1' : '0', 'priority' => (string) ($msg['priority'] ?? 3),
                'checkinId' => $checkin['id'] ?? '', 'map' => $checkin ? (Logic::mapsUrl($checkin) ?? '') : '',
                'link' => (string) ($checkin['link'] ?? ''), 'deadline' => (string) ($checkin['deadline'] ?? ''),
                'escalateAt' => $checkin ? (string) ((int) $checkin['deadline'] + Logic::ESCALATE_AFTER_MIN * 60) : '',
                'chat' => (string) ($msg['chat'] ?? ''), 'loud' => !empty($msg['loud']) ? '1' : '0',
                'slot' => (string) ($msg['slot'] ?? ''), 'daily' => (string) ($msg['daily'] ?? ''), 'due' => (string) ($msg['due'] ?? ''),
            ]);
            if ($r['gone']) Db::update('devices', ['fcm_token' => null], 'id = ?', [$d['id']]);
            $sent = $sent || $r['ok'];
            self::log($member, $checkin, $msg['type'], $r['ok'], 'fcm: ' . $r['detail']);
        }
        if ($sent || $msg['type'] === 'stop' || $msg['type'] === 'daily_stop' || $member['role'] === 'mama') return $sent;
        // Web-App (PWA): bei normalen Meldungen reicht das, bei Alarmen zur Sicherheit zusätzlich ntfy
        $web = WebPush::has($member['id']) && WebPush::sendTo($member, self::webNote($msg, $checkin) + ['type' => $msg['type'], 'checkin' => $checkin]);
        if ($web && !self::critical($msg)) return true;
        return self::ntfy($member, $msg, $checkin) || $web;
    }

    /** Alarm-artige Meldungen gehen über alle Wege, die jemand eingerichtet hat. */
    public static function critical(array $msg): bool
    {
        return !empty($msg['alarm']) || (int) ($msg['priority'] ?? 3) >= 5
            || in_array($msg['type'], ['escalated', 'sos', 'daily_alarm', 'daily_missed', 'nudge'], true);
    }

    /**
     * Inhalt für Web-Push: Titel, Text und wohin ein Tippen führt (relativ zur Web-App, damit es in der installierten
     * App aufgeht und nicht im Browser).
     */
    public static function webNote(array $msg, ?array $checkin): array
    {
        $type = $msg['type'];
        $url = str_starts_with($type, 'daily_') ? 'taeglich'
            : (!empty($msg['chat']) ? 'nachrichten/' . $msg['chat'] : ($checkin ? 'm/' . $checkin['id'] : ''));
        $tag = !empty($msg['chat']) ? 'chat-' . $msg['chat'] : ($checkin ? 'trip-' . $checkin['id'] : (!empty($msg['slot']) ? 'daily-' . $msg['slot'] : $type));
        return ['title' => (string) $msg['title'], 'body' => (string) $msg['body'], 'url' => $url,
            'tag' => substr((string) preg_replace('/[^A-Za-z0-9_-]/', '', $tag), 0, 32), 'alarm' => self::critical($msg)];
    }

    public static function logPublic(array $member, ?array $checkin, string $type, bool $ok, string $detail): void
    {
        self::log($member, $checkin, $type, $ok, $detail);
    }

    private static function log(array $member, ?array $checkin, string $type, bool $ok, string $detail): void
    {
        try {
            Db::insert('notify_log', ['id' => Db::id(), 'at' => time(), 'member_id' => $member['id'], 'checkin_id' => $checkin['id'] ?? null,
                'type' => $type, 'ok' => $ok ? 1 : 0, 'detail' => mb_substr($detail, 0, 250)]);
        } catch (\Throwable) {
            // Protokoll ist nicht wichtig genug, um eine Meldung scheitern zu lassen
        }
    }

    public static function ntfy(array $member, array $msg, ?array $checkin = null): bool
    {
        $actions = [];
        if ($checkin) {
            $cid = $checkin['id'];
            if (in_array($msg['type'], ['checkin', 'remind', 'nudge'], true)) {
                $actions[] = ['action' => 'http', 'label' => '👍 Gesehen', 'url' => Auth::actionUrl($member['id'], $cid, 'ack'),
                    'method' => 'POST', 'clear' => true];
            }
            if (in_array($msg['type'], ['escalated', 'sos'], true)) {
                $actions[] = ['action' => 'http', 'label' => '🏃 Ich kümmere mich', 'url' => Auth::actionUrl($member['id'], $cid, 'care'),
                    'method' => 'POST', 'clear' => true];
            }
            if (in_array($msg['type'], ['soon', 'due', 'noack'], true)) {
                $actions[] = ['action' => 'view', 'label' => 'Verlängern / beenden', 'url' => Config::appUrl() . '/m/' . $cid];
            }
            // Karte mit Route auf der Seite der Meldung (OpenStreetMap; bei Ende-zu-Ende entschlüsselt dort der Browser)
            $map = Logic::mapsUrl($checkin);
            if ($map || !empty($checkin['secret'])) $actions[] = ['action' => 'view', 'label' => '📍 Karte', 'url' => Config::appUrl() . '/m/' . $cid . '#karte'];
            if (!empty($checkin['link'])) $actions[] = ['action' => 'view', 'label' => 'Tour', 'url' => $checkin['link']];
        }
        // Täglicher Check-in: melden über die Webseite, „Ich kümmere mich“ als Knopf, anrufen
        $daily = str_starts_with($msg['type'], 'daily_');
        if ($daily && $msg['type'] === 'daily_due') {
            $actions[] = ['action' => 'view', 'label' => '🟢🟡🔴 Jetzt melden', 'url' => Config::appUrl() . '/taeglich', 'clear' => true];
        } elseif ($daily && !empty($msg['slot']) && in_array($msg['type'], ['daily_problem', 'daily_missed', 'daily_alarm'], true)) {
            $actions[] = ['action' => 'http', 'label' => '🏃 Ich kümmere mich', 'url' => Auth::actionUrl($member['id'], (string) $msg['slot'], 'dcare'),
                'method' => 'POST', 'clear' => true];
            $who = !empty($msg['daily']) ? Members::get((string) $msg['daily']) : null;
            if ($who && $who['phone'] !== '') $actions[] = ['action' => 'view', 'label' => '📞 Anrufen', 'url' => 'tel:' . $who['phone']];
        }
        if (!empty($msg['chat'])) $actions[] = ['action' => 'view', 'label' => 'Antworten', 'url' => Config::appUrl() . '/nachrichten/' . $msg['chat']];
        if (count($actions) < 3) $actions[] = ['action' => 'view', 'label' => 'App öffnen', 'url' => Config::appUrl() . ($checkin ? '/m/' . $checkin['id'] : '/')];

        $tags = ['escalated' => ['rotating_light'], 'sos' => ['sos'], 'due' => ['alarm_clock'], 'done' => ['white_check_mark'],
            'checkin' => ['walking'], 'handled' => ['point_right'], 'remind' => ['bell'], 'nudge' => ['bell'], 'test' => ['test_tube'], 'soon' => ['hourglass_flowing_sand'], 'acked' => ['+1'], 'noack' => ['warning'], 'chat' => ['speech_balloon'], 'invite' => ['envelope'], 'battery' => ['battery'], 'help' => ['question'],
            'daily_due' => ['green_circle'], 'daily_problem' => ['yellow_circle'], 'daily_missed' => ['alarm_clock'], 'daily_alarm' => ['rotating_light'],
            'daily_ok' => ['white_check_mark'], 'daily_handled' => ['point_right'], 'daily_info' => ['green_circle']][$msg['type']] ?? [];

        $payload = [
            'topic' => $member['ntfy_topic'],
            'title' => $msg['title'],
            'message' => $msg['body'],
            'priority' => (int) ($msg['priority'] ?? 3),
            'tags' => $tags,
            'click' => $daily ? Config::appUrl() . '/taeglich' : (!empty($msg['chat']) ? Config::appUrl() . '/nachrichten/' . $msg['chat'] : (($checkin ? Logic::mapsUrl($checkin) : null) ?? Config::appUrl() . '/')),
            'actions' => array_slice($actions, 0, 3),
        ];
        $res = self::post(Config::ntfyServer(), $payload);
        self::log($member, $checkin, $msg['type'], $res['ok'], 'ntfy: ' . $res['detail']);
        return $res['ok'];
    }

    /** @return array{ok: bool, detail: string} */
    public static function post(string $url, array $payload): array
    {
        if (self::$transport) return (self::$transport)($url, $payload);
        $headers = ['Content-Type: application/json'];
        $token = Config::get('NTFY_TOKEN');
        if ($token !== '') $headers[] = 'Authorization: Bearer ' . $token;
        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_POST => true,
            CURLOPT_POSTFIELDS => json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES),
            CURLOPT_HTTPHEADER => $headers,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_CONNECTTIMEOUT => 5,
            CURLOPT_TIMEOUT => 10,
        ]);
        $body = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $err = curl_error($ch);
        curl_close($ch);
        if ($body === false) return ['ok' => false, 'detail' => 'curl: ' . $err];
        return ['ok' => $code >= 200 && $code < 300, 'detail' => "HTTP $code"];
    }

    /** Ausgehende Verbindung prüfen (für health.php und die Verwaltung). */
    public static function probe(): array
    {
        if (self::$transport) return ['ok' => true, 'detail' => 'test'];
        if (!function_exists('curl_init')) return ['ok' => false, 'detail' => 'PHP-Erweiterung curl fehlt'];
        $ch = curl_init(Config::ntfyServer() . '/v1/health');
        curl_setopt_array($ch, [CURLOPT_RETURNTRANSFER => true, CURLOPT_CONNECTTIMEOUT => 5, CURLOPT_TIMEOUT => 8]);
        $body = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $err = curl_error($ch);
        curl_close($ch);
        if ($body === false) return ['ok' => false, 'detail' => $err ?: 'keine Verbindung'];
        $ok = $code === 200 && str_contains((string) $body, 'true');
        return ['ok' => $ok, 'detail' => "HTTP $code"];
    }
}
