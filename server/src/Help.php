<?php
declare(strict_types=1);

namespace MomWatch;

/** Hilfebereich: Fragen an die Verwalter stellen, Antworten kommen als Meldung und stehen in der App. */
final class Help
{
    public const MAX = 2000;

    /** Häufige Fragen für die Web-Hilfe (iPhones). Die App hat ihre eigene Liste (lib/screens/help_screen.dart). */
    public const FAQ = [
        ['Was zeigt eine Tour zu Schritten und Verbrauch?', 'Die Android-App merkt sich beim Start einer Unterwegs-Meldung den Akkustand und den Schrittzähler des Handys (derselbe wie bei Samsung Health) und meldet beides während der Tour alle paar Minuten. Schritte zählen nur, solange du selbst unterwegs bist: Außerhalb einer Tour erfasst Mom Watch keine Schritte. Im Verlauf steht danach bei jeder Tour „Akku −9 %“ und „4.210 Schritte“, während der Tour sieht dein Netzwerk den aktuellen Akkustand. Wurde unterwegs geladen, steht „geladen“ dabei. Am iPhone und im Browser gibt es keine Schritte und keinen Akku.'],
        ['Wo sehe ich die Schritte pro Tag, Woche, Monat und Jahr?', 'In der Android-App Übersicht › „Schritte“, im Web Statistik › „👣 Schritte“. Oben Tag, Woche, Monat oder Jahr wählen, mit den Pfeilen zurückblättern und bei mehreren Netzwerken eines auswählen. Gezählt werden nur Schritte auf Touren. Du siehst deine Schritte, einen Balken pro Tag (beim Jahr pro Monat) und eine Rangliste aller im Netzwerk. Zum Zählen braucht die App die Freigabe „Körperliche Aktivität“; abschalten kannst du es unter Einstellungen › Schritte zählen.'],
        ['Kann ich meine Tour per WhatsApp oder Signal schicken?', 'Ja. Bei jeder Unterwegs-Meldung gibt es den Knopf „Teilen“ (in der App, im Web und im Fokus Mode). Er öffnet das Teilen-Menü des Handys mit einem fertigen Text, z. B. „Ich bin unterwegs: Wandern, zurück um ca. 16:00“ samt Tour-Link. In WhatsApp, Signal, SMS oder E-Mail wählst du selbst, an wen er geht, und siehst den Text vor dem Senden. Das kostet nichts und braucht kein Konto. Bei einem Alarm steht auch der letzte Standort dabei, z. B. für Nachbarn ohne App. Antworten kommen nicht in Mom Watch an.'],
        ['Geht der Fokus Mode auch ohne App?', 'Ja. Im Browser (Tablet, Computer oder iPhone) die Adresse von Mom Watch mit /einfach am Ende öffnen. Dort den Kopplungs-Code eingeben, den du unter Netzwerke bei der Person mit „Code fürs Handy“ bekommst. Danach gibt es große Knöpfe: „Ich gehe weg“, „Bin zurück“, der tägliche Check-in und der Notruf. Der Browser bleibt verbunden, bis man ihn abmeldet oder unter „Handy“ entfernt. Laute Alarme gibt es im Browser nicht, die kommen nur über die App oder ntfy.'],
        ['Was ist der tägliche Check-in?', 'Zu festen Zeiten (z. B. 9:00 und 20:00) meldet eine Person Grün (alles gut), Gelb (Problem) oder Rot (Alarm). Die Erinnerung kommt immer wieder, bis ein Code kommt. Meldet sich jemand nicht, bekommt das Netzwerk nach der eingestellten Frist eine Meldung, nach der doppelten Frist einen Alarm.'],
        ['Gibt es Mom Watch fürs iPhone?', 'Ja, als Web-App mit Push (ab iOS 16.4): Diese Seite in Safari öffnen, unten auf Teilen tippen und „Zum Home-Bildschirm“ wählen. Dann Mom Watch vom Home-Bildschirm öffnen, einmal anmelden und unter „Handy“ auf „Mitteilungen einschalten“ tippen. Danach kommen Erinnerungen, Alarme und Nachrichten als Push, und Einchecken, Unterwegs melden und Chat gehen in der Web-App. Was nicht geht: laute Alarme trotz Lautlos oder „Nicht stören“ und Standort im Hintergrund. Für laute Alarme zusätzlich ntfy einrichten.'],
        ['Wie melde ich mich auf dem iPhone?', 'Die Erinnerung kommt als Push der Web-App oder über ntfy. Tippe darauf, auf „Jetzt melden“ oder oben auf „Check-in“ und wähle Grün, Gelb oder Rot. Melden kannst du dich jederzeit, auch ohne Erinnerung.'],
        ['Wer richtet den Check-in ein?', 'In der Android-App unter „Check-in“ › „Einrichten“. Für sich selbst jede Person, für andere (z. B. Mama) die Gründer und Moderatoren des Netzwerks.'],
        ['Klingelt ein Alarm auch, wenn das Handy lautlos ist?', 'In der Android-App ja: Alarme klingeln wie ein Wecker, auch bei Lautlos. Einmal in der App unter Einstellungen › „Lauter Alarm“ einrichten und testen. Auf dem iPhone (ntfy) geht das leider nicht, solange der Stumm-Schalter an ist. Damit Alarme wenigstens durch einen Fokus („Nicht stören“) kommen: in der ntfy-App Mitteilungen erlauben und „Dringende Mitteilungen“ einschalten, im Fokus ntfy als erlaubte App eintragen.'],
        ['Was mache ich, wenn niemand meine Meldung bestätigt?', 'Bei deiner Tour steht dann „Noch hat niemand bestätigt“ mit dem Knopf „Nochmal erinnern“ (ab 3 Minuten nach dem Melden, danach alle 5 Minuten). Alle, die noch nicht „Gesehen“ getippt haben, bekommen eine Meldung mit Ton. Nach 10 Minuten erinnert Mom Watch sie außerdem von selbst.'],
        ['Wie sage ich Bescheid, dass ich unterwegs bin?', 'Auf der Übersicht „Ich bin unterwegs“ antippen, Aktivität und Rückkehrzeit wählen, Netzwerke auswählen und melden. Zurück? „Bin zurück“ (bzw. „Bin angekommen“ bei Reise, Besuch oder eigener Aktivität) antippen. Beim Verlängern kannst du auch eine eigene Dauer oder „bis Uhrzeit“ wählen.'],
        ['Was passiert, wenn ich mich nicht zurückmelde?', 'Ist die Zeit um, bekommst du zuerst selbst eine Erinnerung. Meldest du dich 5 Minuten lang nicht, bekommen alle in den gewählten Netzwerken einen Alarm. Wer sich kümmert, tippt „Ich kümmere mich“.'],
        ['Wie reagiere ich auf eine Nachricht?', 'Im Chat unter der Nachricht auf „☺︎+“ tippen und einen Smiley wählen. Nochmal antippen nimmt die Reaktion zurück.'],
        ['Kann ich eine eigene Aktivität oder Dauer wählen?', 'Ja. Unter „Unterwegs“ bei „Was?“ „Eigenes …“ wählen und einen Namen eingeben, oder die Dauer selbst einstellen (bis 24 Stunden).'],
        ['Warum bekomme ich keine Meldungen?', 'Prüfe unter „Handy“, ob die Web-App-Mitteilungen oder ntfy eingerichtet sind, und schick dir eine Test-Meldung. Die Web-App muss vom Home-Bildschirm geöffnet sein, nicht in Safari. In den iPhone-Einstellungen müssen Mom Watch bzw. ntfy Mitteilungen senden dürfen.'],
        ['Wie lade ich jemanden ein?', 'Netzwerke › Netzwerk öffnen › Einladen: per E-Mail, als Link oder als QR-Code, den das andere Handy mit der Kamera scannt.'],
        ['Kann ich mit anderen gemeinsam unterwegs sein?', 'Ja. In der App beim Melden unter „Wer ist mit dabei?“ Leute aus dem Netzwerk auswählen. Alle, die dabei sind, können die Meldung beenden oder verlängern, auch hier im Web.'],
        ['Wo sehe ich, wo jemand unterwegs gerade ist?', 'Direkt in der App: Bei der Tour zeigt eine kleine Karte den Weg und den letzten Standort. Antippen öffnet die große Karte mit Route, Weg in km und „Hinfahren“. Mit „Folgen“ bleibt die Karte bei der Person, „Mein Standort“ zeigt dich selbst als blauen Punkt. Auf dem iPhone: in der ntfy-Meldung auf „Karte“ tippen oder die Tour auf der Webseite öffnen. Die Karte kommt von OpenStreetMap, die Route wird 90 Tage nach dem Ende gelöscht.'],
        ['Kann ich den Weg später nachgehen?', 'Ja. Unter Übersicht › Verlauf haben Touren mit Route ein Karten-Symbol. Antippen zeigt den ganzen Weg auf der Karte. „Mein Standort“ zeigt dich als blauen Punkt, so kannst du den Weg direkt in der App abgehen. „Google Maps“ öffnet den Weg als Fußweg-Route (ungefähr, über bis zu 8 Zwischenpunkte), „GPX“ gibt den genauen Weg als Datei für Komoot, OsmAnd, Google My Maps oder Garmin. Routen bleiben 90 Tage nach dem Ende gespeichert.'],
        ['Sieht mein Netzwerk immer, wo ich bin?', 'Nein. Nur während einer Unterwegs-Meldung, und du wählst: live, alle 5, 15 oder 30 Minuten oder gar nicht. Auf der Karte steht, wie der Standort geteilt wird.'],
    ];

    /** Synonyme für die Suche in der Hilfe (gleiche Datei nutzt die App, siehe test/faq_search_test.dart). */
    public static function synonyms(): array
    {
        $j = json_decode((string) @file_get_contents(__DIR__ . '/faq_synonyms.json'), true);
        return is_array($j) ? $j : [];
    }

    public static function ask(array $me, string $q): ?string
    {
        $q = trim(str_replace("\r\n", "\n", $q));
        if (mb_strlen($q) < 3) return 'Bitte schreib deine Frage.';
        if (mb_strlen($q) > self::MAX) return 'Die Frage ist zu lang.';
        if (!RateLimit::hit('help:' . $me['id'], 5, 3600)) return 'Bitte warte etwas, bevor du die nächste Frage stellst.';
        Db::insert('help_questions', ['id' => Db::id(), 'member_id' => $me['id'], 'question' => Vault::seal($q), 'created_at' => time()]);
        foreach (Db::all('SELECT * FROM {members} WHERE is_admin = 1 AND role = \'kind\'') as $a) {
            if ($a['id'] === $me['id']) continue;
            try {
                Notify::send($a, ['type' => 'help', 'priority' => 3, 'title' => '❓ Frage von ' . $me['name'], 'body' => 'In der App unter Einstellungen › Admin › Fragen beantworten.']);
            } catch (\Throwable) {}
        }
        return null;
    }

    public static function answer(array $admin, string $id, string $a): ?string
    {
        if (!Members::isAdmin($admin)) return 'Nur für Admins.';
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
