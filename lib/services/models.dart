import 'i18n.dart';

class Activity {
  final String key;
  final String de;
  final String emoji;
  /// eigene Aktivität (z. B. „Auszeit“): Name wie eingegeben, nicht übersetzt
  final bool custom;
  const Activity(this.key, this.de, this.emoji, {this.custom = false});
  const Activity.own(String label, this.emoji)
      : key = 'eigen:$label',
        de = label,
        custom = true;
  String get label => custom ? de : tr(de);

  static Activity? fromJson(dynamic j) {
    if (j is! Map) return null;
    final l = '${j['label'] ?? ''}'.trim();
    if (l.isEmpty) return null;
    return Activity.own(l, '${j['emoji'] ?? '📍'}');
  }
}

const activities = <Activity>[
  // Alltag (zuerst, damit sie oben stehen)
  Activity('garten', 'Garten', '🌷'),
  Activity('einkaufen', 'Einkaufen', '🛒'),
  Activity('spazieren', 'Spazieren', '🚶‍♀️'),
  Activity('gassi', 'Gassi gehen', '🐕'),
  Activity('arzt', 'Arzt', '🩺'),
  Activity('apotheke', 'Apotheke', '💊'),
  Activity('friseur', 'Friseur', '💇‍♀️'),
  Activity('besuch', 'Besuch', '☕'),
  Activity('kirche', 'Kirche', '⛪'),
  Activity('friedhof', 'Friedhof', '🕯️'),
  Activity('post', 'Post & Bank', '🏦'),
  // Sport und Freizeit
  Activity('wandern', 'Wandern', '🥾'),
  Activity('rad', 'Radfahren', '🚲'),
  Activity('laufen', 'Laufen', '🏃'),
  Activity('schwimmen', 'Schwimmen', '🏊'),
  Activity('ski', 'Skifahren', '⛷️'),
  // Wege
  Activity('auto', 'Autofahrt', '🚗'),
  Activity('arbeit', 'Arbeit', '💼'),
  Activity('reise', 'Reise', '🧳'),
  Activity('sonstiges', 'Unterwegs', '📍'),
];

/// „Ich bin unterwegs“: drei wischbare Reihen statt eines langen Rasters.
/// Jede eingebaute Aktivität steht in genau einer Reihe; eigene kommen in die letzte.
const activityGroups = <(String, List<String>)>[
  ('Alltag', ['garten', 'einkaufen', 'spazieren', 'gassi', 'arzt', 'apotheke', 'friseur', 'besuch', 'kirche', 'friedhof', 'post']),
  ('Sport & Natur', ['wandern', 'rad', 'laufen', 'schwimmen', 'ski']),
  ('Wege & Eigene', ['auto', 'arbeit', 'reise', 'sonstiges']),
];

/// Was Mama in ihrer großen Ansicht sieht: der Alltag, ohne Sport und Arbeitsweg, damit die Liste kurz bleibt.
const seniorActivityKeys = {
  'garten', 'einkaufen', 'spazieren', 'gassi', 'arzt', 'apotheke', 'friseur', 'besuch',
  'kirche', 'friedhof', 'post', 'wandern', 'reise', 'sonstiges',
};

List<Activity> get seniorActivities => activities.where((a) => seniorActivityKeys.contains(a.key)).toList();

Activity activityByKey(String key) =>
    activities.firstWhere((a) => a.key == key, orElse: () => activities.last);

DateTime _ts(dynamic v) =>
    DateTime.fromMillisecondsSinceEpoch(((v as num?) ?? 0).toInt() * 1000);

class FamilyContact {
  final String name;
  final String phone;
  final String role;
  FamilyContact(this.name, this.phone, this.role);

  factory FamilyContact.fromJson(Map<String, dynamic> j) => FamilyContact(
        j['name'] as String? ?? '?',
        j['phone'] as String? ?? '',
        j['role'] as String? ?? 'kind',
      );
}

class Network {
  final String id;
  final String name;
  final String role; // founder | moderator | member
  final int size;
  Network(this.id, this.name, this.role, this.size);

  factory Network.fromJson(Map<String, dynamic> j) => Network(
        j['id'] as String? ?? '',
        j['name'] as String? ?? '',
        j['role'] as String? ?? 'member',
        (j['size'] as num?)?.toInt() ?? 1,
      );
}

class NetMember {
  final String id;
  final String name;
  final String role; // founder | moderator | member
  final String kind; // mama | kid
  final String phone;
  final bool me;
  final bool paired;
  NetMember(this.id, this.name, this.role, this.kind, this.phone, this.me, this.paired);

  bool get isMama => kind == 'mama';

  factory NetMember.fromJson(Map<String, dynamic> j) => NetMember(
        j['id'] as String? ?? '',
        j['name'] as String? ?? '?',
        j['role'] as String? ?? 'member',
        j['kind'] as String? ?? 'kid',
        j['phone'] as String? ?? '',
        j['me'] == true,
        j['paired'] == true,
      );
}

class NetworkDetail {
  final String id;
  final String name;
  final String role;
  final bool canManage;
  final int openInvites;
  final List<NetMember> members;
  NetworkDetail(this.id, this.name, this.role, this.canManage, this.openInvites, this.members);

  bool get isFounder => role == 'founder';

  factory NetworkDetail.fromJson(Map<String, dynamic> j) => NetworkDetail(
        j['id'] as String? ?? '',
        j['name'] as String? ?? '',
        j['role'] as String? ?? 'member',
        j['can_manage'] == true,
        (j['open_invites'] as num?)?.toInt() ?? 0,
        ((j['members'] as List?) ?? [])
            .map((e) => NetMember.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

const _roleLabels = {'founder': 'Gründer', 'moderator': 'Moderator', 'member': 'Mitglied'};
String roleLabel(String r) => _roleLabels[r] != null ? tr(_roleLabels[r]!) : r;

/// Neue App am eigenen Server (aus dem Server-ZIP).
class AppUpdate {
  final int build;
  final String release;
  final String url;
  final String? sha256;
  AppUpdate(this.build, this.release, this.url, this.sha256);

  static AppUpdate? fromJson(dynamic j) {
    if (j is! Map) return null;
    final b = (j['build'] as num?)?.toInt() ?? 0;
    final u = j['url'] as String? ?? '';
    if (b <= 0 || u.isEmpty) return null;
    return AppUpdate(b, j['release'] as String? ?? '', u, j['sha256'] as String?);
  }
}

class Ack {
  final String id;
  final String name;
  Ack(this.id, this.name);
}

/// Status: active (unterwegs) · due (Zeit um, Alarm bei Mama) ·
/// escalated (Familie alarmiert) · sos (Hilfe) · done (zurück)
class Checkin {
  final String id;
  final String activity;
  final String traveler;
  final String travelerPhone;
  final String status;
  final DateTime startedAt;
  final DateTime deadline;
  final DateTime? endedAt;
  final int extensions;
  final String? sosReason;
  final String? handledBy;
  final String? handledById;
  final List<Ack> acks;
  String? mapUrl; // bei Ende-zu-Ende erst nach dem Entschlüsseln gesetzt
  final DateTime? locAt;
  /// Standort: 0 = live, N = alle N Minuten, -1 = nicht geteilt.
  final int locEvery;
  /// Ab wann „Nochmal erinnern“ möglich ist (solange niemand bestätigt hat).
  final DateTime? nudgeAt;
  /// Gemeinsame Tour: wer ist mit dabei (id, Name). Alle davon dürfen beenden und verlängern.
  final List<(String id, String name)> companions;
  final String title;
  String? link;
  final String? secret; // Ende-zu-Ende: Umschlag mit Link und Standort
  final String? note;
  final String travelerId;
  final List<String> networks;
  final String? endKind;
  /// Verlauf: Gibt es zu der Tour noch eine gespeicherte Route (Karte, GPX, Weg nachgehen)?
  final bool hasTrack;
  final String? endReason;
  final DateTime escalateAt;
  final String? activityLabel; // eigene Aktivität
  final String? emoji;
  /// Akku in % zu Beginn und zuletzt (Ende), ob zwischendurch geladen wurde; Schritte der Tour (nur Android-App).
  final int? batteryStart, batteryEnd;
  final bool batteryCharged;
  final int? steps;

  /// Verbrauchter Akku in Prozentpunkten (null, wenn unbekannt oder geladen).
  int? get batteryUsed => batteryStart == null || batteryEnd == null || batteryCharged ? null : (batteryStart! - batteryEnd!).clamp(0, 100);

  /// Aktivität der Meldung – auch eine eigene („Auszeit“ 🧘).
  Activity get act {
    final base = activityByKey(activity);
    final l = activityLabel;
    if (l == null || l.isEmpty) return emoji == null || emoji == base.emoji ? base : Activity(base.key, base.de, emoji!);
    return Activity.own(l, emoji ?? base.emoji);
  }

  /// Kommt man von der Aktivität zurück (Garten, Wandern …)? Sonst (Reise, Besuch, Arbeitsweg, eigene) „angekommen“.
  bool get roundTrip => (activityLabel ?? '').isEmpty && roundTripKeys.contains(activity);
  static const roundTripKeys = {
    'garten', 'einkaufen', 'spazieren', 'gassi', 'arzt', 'apotheke', 'friseur', 'kirche', 'friedhof', 'post',
    'wandern', 'rad', 'laufen', 'schwimmen', 'ski',
  };

  /// Text des Knopfs zum Beenden.
  String get finishLabel => roundTrip ? tr('Bin zurück') : tr('Bin angekommen');

  Checkin({
    required this.id,
    required this.activity,
    required this.traveler,
    required this.travelerPhone,
    required this.status,
    required this.startedAt,
    required this.deadline,
    this.endedAt,
    required this.extensions,
    this.sosReason,
    this.handledBy,
    this.handledById,
    required this.acks,
    this.mapUrl,
    this.locAt,
    this.locEvery = 0,
    this.nudgeAt,
    this.companions = const [],
    this.title = '',
    this.link,
    this.secret,
    this.note,
    this.travelerId = '',
    this.networks = const [],
    this.endKind,
    this.hasTrack = false,
    this.endReason,
    required this.escalateAt,
    this.activityLabel,
    this.emoji,
    this.batteryStart,
    this.batteryEnd,
    this.batteryCharged = false,
    this.steps,
  });

  /// Geplant: beginnt erst in der Zukunft.
  bool get isPlanned => startedAt.isAfter(DateTime.now());

  bool get isOpen => status != 'done';

  /// Ende-zu-Ende: Link und Standort aus dem Umschlag übernehmen.
  void applySecret(Map<String, dynamic>? s) {
    if (s == null) return;
    final l = s['link'];
    if (l is String && RegExp(r'^https?://', caseSensitive: false).hasMatch(l)) link = l;
    final lat = s['lat'], lng = s['lng'];
    if (lat is num && lng is num) mapUrl = 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
  }
  /// „Christoph + Brigitte, Anna“ (ich selbst als „du“)
  String whoWith(String myId) => companions.isEmpty
      ? traveler
      : '$traveler + ${companions.map((x) => x.$1 == myId ? tr('du') : x.$2).join(', ')}';
  bool withMe(String myId) => companions.any((x) => x.$1 == myId);

  /// „Standort live“, „Standort alle 15 Min.“, „Standort nicht geteilt“
  String get locLabel => locEvery < 0
      ? tr('Standort nicht geteilt')
      : locEvery == 0
          ? tr('Standort live')
          : tr('Standort alle {n} Min.', {'n': locEvery});

  bool get isAlarm =>
      status == 'due' || status == 'escalated' || status == 'sos';

  factory Checkin.fromJson(Map<String, dynamic> j) => Checkin(
        id: j['id'] as String,
        activity: j['activity'] as String? ?? 'sonstiges',
        traveler: j['traveler'] as String? ?? tr('Mama'),
        travelerPhone: j['traveler_phone'] as String? ?? '',
        status: j['status'] as String? ?? 'active',
        startedAt: _ts(j['started_at']),
        deadline: _ts(j['deadline']),
        endedAt: j['ended_at'] == null ? null : _ts(j['ended_at']),
        extensions: (j['extensions'] as num?)?.toInt() ?? 0,
        sosReason: j['sos_reason'] as String?,
        handledBy: j['handled_by'] as String?,
        handledById: j['handled_by_id'] as String?,
        acks: ((j['acks'] as List?) ?? [])
            .map((a) => Ack(a['id'] as String? ?? '', a['name'] as String? ?? ''))
            .toList(),
        mapUrl: j['map'] as String?,
        locAt: j['loc_at'] == null ? null : _ts(j['loc_at']),
        locEvery: (j['loc_every'] as num?)?.toInt() ?? 0,
        nudgeAt: j['nudge_at'] == null ? null : _ts(j['nudge_at']),
        companions: [
          for (final x in (j['companions'] as List? ?? []))
            if (x is Map) ('${x['id']}', '${x['name']}'),
        ],
        title: j['title'] as String? ?? '',
        link: j['link'] as String?,
        secret: j['secret'] as String?,
        note: j['note'] as String?,
        travelerId: j['traveler_id'] as String? ?? '',
        networks: ((j['networks'] as List?) ?? []).map((e) => '$e').toList(),
        endKind: j['end_kind'] as String?,
        hasTrack: j['has_track'] == true,
        endReason: j['end_reason'] as String?,
        escalateAt: j['escalate_at'] == null
            ? _ts(j['deadline']).add(const Duration(minutes: 5))
            : _ts(j['escalate_at']),
        activityLabel: j['activity_label'] as String?,
        emoji: j['emoji'] as String?,
        batteryStart: (j['battery_start'] as num?)?.toInt(),
        batteryEnd: (j['battery_end'] as num?)?.toInt(),
        batteryCharged: j['battery_charged'] == true,
        steps: (j['steps'] as num?)?.toInt(),
      );
}

/// Öffentliche Firebase-Werte vom Server (damit Push ohne neuen App-Build geht).
class FirebaseCfg {
  final String apiKey, appId, senderId, projectId;
  FirebaseCfg(this.apiKey, this.appId, this.senderId, this.projectId);

  static FirebaseCfg? fromJson(dynamic j) {
    if (j is! Map) return null;
    final c = FirebaseCfg('${j['apiKey'] ?? ''}', '${j['appId'] ?? ''}', '${j['senderId'] ?? ''}', '${j['projectId'] ?? ''}');
    return c.apiKey.isEmpty || c.appId.isEmpty || c.senderId.isEmpty || c.projectId.isEmpty ? null : c;
  }

  Map<String, String> toJson() =>
      {'apiKey': apiKey, 'appId': appId, 'senderId': senderId, 'projectId': projectId};
}

/// Ein Chat: ganzes Netzwerk (kind n) oder eine Person (kind p).
class ChatInfo {
  final String key;
  final String kind;
  final String name;
  final int unread;
  final String? last;
  final String? lastFrom; // '' = ich
  final int? at;
  ChatInfo(this.key, this.kind, this.name, this.unread, this.last, this.lastFrom, this.at);

  bool get isNetwork => kind == 'n';

  factory ChatInfo.fromJson(Map<String, dynamic> j) => ChatInfo(
        j['key'] as String? ?? '',
        j['kind'] as String? ?? 'p',
        j['name'] as String? ?? '',
        (j['unread'] as num?)?.toInt() ?? 0,
        j['last'] as String?,
        j['last_from'] as String?,
        (j['at'] as num?)?.toInt(),
      );
}

/// Bild oder Datei an einer Chat-Nachricht (liegt auf dem Server, Abruf nur mit Anmeldung).
class ChatFile {
  final String id; // = Nachrichten-ID
  String name;
  String mime;
  int size;
  bool image;
  String? key, nonce; // Ende-zu-Ende: Schlüssel der Datei (aus dem Umschlag)
  ChatFile(this.id, this.name, this.mime, this.size, this.image);

  factory ChatFile.fromJson(Map<String, dynamic> j) => ChatFile(
        j['id'] as String? ?? '',
        j['name'] as String? ?? '',
        j['mime'] as String? ?? '',
        (j['size'] as num?)?.toInt() ?? 0,
        j['image'] == true,
      );

  String get sizeLabel => size >= 1024 * 1024
      ? '${(size / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB'
      : '${(size / 1024).ceil()} KB';
}

class ChatMessage {
  final String id;
  final String from;
  final bool mine;
  String text;
  final int at;
  final ChatFile? file;
  final String? e2e; // Umschlag (Ende-zu-Ende)
  bool locked = false; // Umschlag nicht für dieses Handy
  List<Reaction> reactions = const [];
  ChatMessage(this.id, this.from, this.mine, this.text, this.at, [this.file, this.e2e]);

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        j['id'] as String? ?? '',
        j['from'] as String? ?? '',
        j['mine'] == true,
        j['text'] as String? ?? '',
        (j['at'] as num?)?.toInt() ?? 0,
        j['file'] is Map ? ChatFile.fromJson((j['file'] as Map).cast<String, dynamic>()) : null,
        j['e2e'] as String?,
      )..reactions = Reaction.list(j['reactions']);

  static final _emojiOnly = RegExp(r'^(?:\p{Extended_Pictographic}|\u{FE0F}|\u{200D}|\p{Emoji_Modifier}|\s){1,8}$', unicode: true);

  /// Nur ein paar Smileys: groß anzeigen.
  bool get bigEmoji => text.trim().isNotEmpty && _emojiOnly.hasMatch(text.trim());
}

/// Reaktion (Smiley) auf eine Chat-Nachricht, zusammengefasst: wie oft, von wem, ob von mir.
class Reaction {
  final String emoji;
  final int count;
  final bool mine;
  final List<String> names;
  const Reaction(this.emoji, this.count, this.mine, [this.names = const []]);

  static List<Reaction> list(dynamic v) => [
        for (final r in (v as List?) ?? [])
          if (r is Map && r['emoji'] is String)
            Reaction(r['emoji'] as String, (r['count'] as num?)?.toInt() ?? 1, r['mine'] == true,
                [for (final n in (r['names'] as List?) ?? []) '$n']),
      ];

  /// Alle Reaktionen eines Chats: Nachricht → Reaktionen.
  static Map<String, List<Reaction>> map(dynamic v) => v is Map ? {for (final e in v.entries) '${e.key}': list(e.value)} : {};

  /// Eigene Reaktion lokal umschalten (sofort sichtbar, der Server bestätigt danach).
  static List<Reaction> toggle(List<Reaction> rs, String emoji, String myName) {
    final had = rs.where((r) => r.mine).map((r) => r.emoji).firstOrNull;
    final out = <Reaction>[];
    for (final r in rs) {
      if (r.mine) {
        if (r.count > 1) out.add(Reaction(r.emoji, r.count - 1, false, r.names.where((n) => n != myName).toList()));
      } else {
        out.add(r);
      }
    }
    if (had == emoji) return out;
    final i = out.indexWhere((r) => r.emoji == emoji);
    if (i >= 0) {
      out[i] = Reaction(emoji, out[i].count + 1, true, [...out[i].names, myName]);
    } else {
      out.add(Reaction(emoji, 1, true, [myName]));
    }
    return out;
  }
}

/// Persönliche Einladung in ein Netzwerk (per E-Mail oder gemerkter Link).
class PendingInvite {
  final String id;
  final String network;
  final String by;
  PendingInvite(this.id, this.network, this.by);

  factory PendingInvite.fromJson(Map<String, dynamic> j) => PendingInvite(
        j['id'] as String? ?? '',
        j['network'] as String? ?? '',
        j['by'] as String? ?? '',
      );
}

/// Täglicher Check-in: ein Termin (fällig um due) und was gemeldet wurde.
class DailySlot {
  final String id;
  final DateTime due;
  final String status; // open | ok | problem | alarm | missed
  final String? note;
  final DateTime? answeredAt;
  final bool missed; // Netzwerk wurde schon informiert
  final String? handledBy;
  DailySlot(this.id, this.due, this.status, this.note, this.answeredAt, this.missed, this.handledBy);

  static DateTime _t(dynamic v) => DateTime.fromMillisecondsSinceEpoch(((v as num?)?.toInt() ?? 0) * 1000);

  factory DailySlot.fromJson(Map<String, dynamic> j) => DailySlot(
        j['id'] as String? ?? '',
        _t(j['due_at']),
        j['status'] as String? ?? 'open',
        j['note'] as String?,
        j['answered_at'] == null ? null : _t(j['answered_at']),
        j['missed'] == true,
        j['handled_by'] as String?,
      );

  /// Zeitpunkt für die Anzeige: gemeldet um … bzw. fällig um …
  DateTime get when => answeredAt ?? due;
}

/// Mein eigener täglicher Check-in.
class DailyMine {
  final DailySlot? open; // fällig, noch kein Code
  final DateTime? next;
  final List<DateTime> upcoming; // für den lokalen Wecker
  final DailySlot? last;
  final bool hasPlan;
  final List<String> problems; // Vorschläge bei Gelb
  final int graceMin;
  DailyMine({this.open, this.next, this.upcoming = const [], this.last, this.hasPlan = false, this.problems = const [], this.graceMin = 30});

  static DailyMine? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = v.cast<String, dynamic>();
    final plan = j['plan'] is Map ? (j['plan'] as Map).cast<String, dynamic>() : null;
    final open = j['open'] is Map ? (j['open'] as Map).cast<String, dynamic>() : null;
    return DailyMine(
      open: open == null ? null : DailySlot.fromJson(open),
      next: j['next'] is num ? DailySlot._t(j['next']) : null,
      upcoming: [for (final t in (j['upcoming'] as List?) ?? []) if (t is num) DailySlot._t(t)],
      last: j['last'] is Map ? DailySlot.fromJson((j['last'] as Map).cast<String, dynamic>()) : null,
      hasPlan: plan != null,
      problems: [for (final p in (j['problems'] as List?) ?? []) '$p'],
      graceMin: (open?['grace_min'] as num?)?.toInt() ?? (plan?['grace_min'] as num?)?.toInt() ?? 30,
    );
  }
}

/// Eine Person in der Übersicht „Check-in heute“.
class DailyPerson {
  final String id;
  final String name;
  final String phone;
  final bool isMe;
  final bool isMama;
  final List<DailySlot> today;
  final DailySlot? latest;
  final DateTime? next;
  final bool paused;
  final List<(String day, List<String> codes)> week;
  DailyPerson(this.id, this.name, this.phone, this.isMe, this.isMama, this.today, this.latest, this.next, this.paused, this.week);

  factory DailyPerson.fromJson(Map<String, dynamic> j) => DailyPerson(
        j['id'] as String? ?? '',
        j['name'] as String? ?? '?',
        j['phone'] as String? ?? '',
        j['me'] == true,
        j['kind'] == 'mama',
        [for (final s in (j['today'] as List?) ?? []) if (s is Map) DailySlot.fromJson(s.cast<String, dynamic>())],
        j['latest'] is Map ? DailySlot.fromJson((j['latest'] as Map).cast<String, dynamic>()) : null,
        j['next'] is num ? DailySlot._t(j['next']) : null,
        j['paused'] == true,
        [
          for (final d in (j['week'] as List?) ?? [])
            if (d is Map) ('${d['day']}', [for (final c in (d['codes'] as List?) ?? []) '$c'])
        ],
      );

  /// Braucht jemand Hilfe? (Rot, Gelb ohne Helfer, oder verpasst)
  bool get needsAttention {
    final l = latest;
    if (l == null) return false;
    if (l.status == 'alarm') return l.handledBy == null;
    if (l.status == 'problem') return l.handledBy == null;
    return l.status == 'open' && l.missed && l.handledBy == null;
  }
}

class AppState {
  final String myId;
  final String myName;
  final String role; // mama | kind
  final List<FamilyContact> family;
  final Checkin? checkin; // eigene offene Meldung
  final List<Network> networks;
  final List<Checkin> open; // offene Meldungen der anderen
  final List<Checkin> recent; // Kinder: Verlauf
  final bool push;
  final AppUpdate? update;
  final String serverVersion; // z. B. „0.5.0 (v21)“
  final bool isAdmin;
  final String myPhone;
  final FirebaseCfg? firebase;
  final List<PendingInvite> invites;
  final List<(String name, int level)> lowBattery; // fast leere Handys im Netzwerk
  final DailyMine? daily; // mein täglicher Check-in
  final List<DailyPerson> dailyBoard; // Check-in heute im Netzwerk
  final List<Activity> myActivities; // eigene Aktivitäten, zuletzt benutzte zuerst
  final ({String url, String text})? donate; // Spenden-Link (vom Verwalter eingetragen) oder null

  AppState({
    required this.myId,
    required this.myName,
    required this.role,
    required this.family,
    this.checkin,
    this.networks = const [],
    this.open = const [],
    this.recent = const [],
    this.push = false,
    this.update,
    this.serverVersion = '',
    this.isAdmin = false,
    this.myPhone = '',
    this.firebase,
    this.invites = const [],
    this.lowBattery = const [],
    this.daily,
    this.dailyBoard = const [],
    this.myActivities = const [],
    this.donate,
  });

  bool get isMama => role == 'mama';

  factory AppState.fromJson(Map<String, dynamic> j) {
    final me = j['me'] as Map<String, dynamic>? ?? {};
    List<Checkin> list(dynamic v) => ((v as List?) ?? [])
        .map((e) => Checkin.fromJson(e as Map<String, dynamic>))
        .toList();
    final don = j['donate'] is Map ? (j['donate'] as Map) : null;
    return AppState(
      donate: don != null && '${don['url'] ?? ''}'.startsWith('https://') ? (url: '${don['url']}', text: '${don['text'] ?? ''}') : null,
      myId: me['id'] as String? ?? '',
      myName: me['name'] as String? ?? '',
      role: me['role'] as String? ?? 'kind',
      family: ((j['family'] as List?) ?? [])
          .map((e) => FamilyContact.fromJson(e as Map<String, dynamic>))
          .toList(),
      checkin: j['checkin'] == null
          ? null
          : Checkin.fromJson(j['checkin'] as Map<String, dynamic>),
      networks: ((j['networks'] as List?) ?? [])
          .map((e) => Network.fromJson(e as Map<String, dynamic>))
          .toList(),
      open: list(j['open']),
      recent: list(j['recent']),
      push: j['push'] == true,
      update: AppUpdate.fromJson(j['app']),
      isAdmin: me['is_admin'] == true,
      myPhone: me['phone'] as String? ?? '',
      firebase: FirebaseCfg.fromJson(j['firebase']),
      invites: ((j['invites'] as List?) ?? [])
          .map((e) => PendingInvite.fromJson(e as Map<String, dynamic>))
          .toList(),
      lowBattery: [
        for (final b in (j['low_battery'] as List?) ?? [])
          if (b is Map) ('${b['name'] ?? '?'}', (b['level'] as num?)?.toInt() ?? 0),
      ],
      daily: DailyMine.fromJson(j['daily']),
      dailyBoard: [
        for (final p in (j['daily_board'] as List?) ?? [])
          if (p is Map) DailyPerson.fromJson(p.cast<String, dynamic>()),
      ],
      myActivities: [
        for (final a in (j['my_activities'] as List?) ?? [])
          if (Activity.fromJson(a) case final x?) x,
      ],
      serverVersion: () {
        final sv = j['server'];
        if (sv is! Map) return '';
        final v = '${sv['version'] ?? ''}';
        return '${sv['release'] ?? ''} (${v.isEmpty ? '?' : v})';
      }(),
    );
  }
}

/// Verlauf: ein Zeitraum (Woche, Monat oder Jahr) mit seinen Touren.
class HistoryPeriod {
  final DateTime from;
  final DateTime to;
  final int count;
  final int sos;
  final int cancel;
  final List<Checkin> items;
  HistoryPeriod(this.from, this.to, this.count, this.sos, this.cancel, this.items);

  factory HistoryPeriod.fromJson(Map<String, dynamic> j) => HistoryPeriod(
        DateTime.fromMillisecondsSinceEpoch((j['from'] as num).toInt() * 1000),
        DateTime.fromMillisecondsSinceEpoch((j['to'] as num).toInt() * 1000),
        (j['count'] as num?)?.toInt() ?? 0,
        (j['sos'] as num?)?.toInt() ?? 0,
        (j['cancel'] as num?)?.toInt() ?? 0,
        [for (final c in (j['items'] as List? ?? [])) Checkin.fromJson(Map<String, dynamic>.from(c as Map))],
      );
}

/// Eine Seite Verlauf vom Server.
class HistoryPage {
  final String group;
  final int page;
  final List<HistoryPeriod> periods;
  final bool more;
  HistoryPage(this.group, this.page, this.periods, this.more);

  factory HistoryPage.fromJson(Map<String, dynamic> j) => HistoryPage(
        j['group'] as String? ?? 'week',
        (j['page'] as num?)?.toInt() ?? 0,
        [for (final p in (j['periods'] as List? ?? [])) HistoryPeriod.fromJson(Map<String, dynamic>.from(p as Map))],
        j['more'] == true,
      );
}


/// Schritt-Statistik (GET /api/steps) für Tag, Woche, Monat oder Jahr, pro Person und gesamt.
class StepStats {
  final String period; // day | week | month | year
  final int offset;
  final String label; // „Diese Woche“, „Dezember 2026“ … (vom Server, deutsch; die App baut ihr eigenes)
  final DateTime from, to; // to = erster Tag danach
  final String scope; // '' = alle, sonst Netzwerk-ID
  final List<(String id, String name)> networks;
  /// Balken: bei Woche/Monat ein Tag pro Balken, beim Jahr ein Monat.
  final List<DateTime> buckets;
  final List<StepPerson> people;
  final bool more; // gibt es ältere Zeiträume mit Daten?

  StepStats({
    required this.period,
    required this.offset,
    this.label = '',
    required this.from,
    required this.to,
    this.scope = '',
    this.networks = const [],
    this.buckets = const [],
    this.people = const [],
    this.more = false,
  });

  /// Summe aller Personen pro Balken.
  List<int> get sum => [for (var i = 0; i < buckets.length; i++) people.fold(0, (a, p) => a + (i < p.series.length ? p.series[i] : 0))];
  int get total => people.fold(0, (a, p) => a + p.total);
  bool get empty => people.every((p) => p.total == 0);

  static DateTime _day(dynamic s) {
    final p = '$s'.split('-').map(int.parse).toList();
    return DateTime(p[0], p.length > 1 ? p[1] : 1, p.length > 2 ? p[2] : 1);
  }

  factory StepStats.fromJson(Map<String, dynamic> j) => StepStats(
        period: '${j['period'] ?? 'week'}',
        offset: (j['offset'] as num?)?.toInt() ?? 0,
        label: '${j['label'] ?? ''}',
        from: _day(j['from']),
        to: _day(j['to']),
        scope: '${j['network'] ?? ''}',
        networks: [
          for (final n in (j['networks'] as List? ?? []))
            if (n is Map) ('${n['id']}', '${n['name']}'),
        ],
        buckets: [for (final b in (j['buckets'] as List? ?? [])) _day(b)],
        people: [
          for (final p in (j['people'] as List? ?? []))
            if (p is Map) StepPerson.fromJson(p.cast<String, dynamic>()),
        ],
        more: j['more'] == true,
      );
}

class StepPerson {
  final String id, name;
  final bool me;
  final List<int> series;
  final int total;
  /// Durchschnitt pro Tag mit Daten; [days] = Tage mit Daten im Zeitraum.
  final int avg, days;
  /// Bester Tag im Zeitraum (beim Jahr: bester Tag im ganzen Jahr).
  final DateTime? bestDay;
  final int best;
  /// Beim Tag: Durchschnitt der 7 Tage davor (zum Vergleich).
  final int? avg7;
  /// Zählt die Person überhaupt Schritte (Android-App mit Schrittzähler)? Sonst „keine Daten“.
  final bool counts;

  StepPerson({
    required this.id,
    required this.name,
    this.me = false,
    this.series = const [],
    this.total = 0,
    this.avg = 0,
    this.days = 0,
    this.bestDay,
    this.best = 0,
    this.avg7,
    this.counts = true,
  });

  factory StepPerson.fromJson(Map<String, dynamic> j) => StepPerson(
        id: '${j['id']}',
        name: '${j['name']}',
        me: j['me'] == true,
        series: [for (final v in (j['series'] as List? ?? [])) (v as num).toInt()],
        total: (j['total'] as num?)?.toInt() ?? 0,
        avg: (j['avg'] as num?)?.toInt() ?? 0,
        days: (j['days'] as num?)?.toInt() ?? 0,
        bestDay: j['best_day'] == null ? null : StepStats._day(j['best_day']),
        best: (j['best'] as num?)?.toInt() ?? 0,
        avg7: (j['avg7'] as num?)?.toInt(),
        counts: j['counts'] != false,
      );
}
