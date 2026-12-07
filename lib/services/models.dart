class Activity {
  final String key;
  final String label;
  final String emoji;
  const Activity(this.key, this.label, this.emoji);
}

const activities = <Activity>[
  Activity('garten', 'Garten', '🌷'),
  Activity('einkaufen', 'Einkaufen', '🛒'),
  Activity('spazieren', 'Spazieren', '🚶‍♀️'),
  Activity('arzt', 'Arzt', '🩺'),
  Activity('besuch', 'Besuch', '☕'),
  Activity('sonstiges', 'Unterwegs', '📍'),
];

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
  final String? mapUrl;
  final DateTime? locAt;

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
  });

  bool get isOpen => status != 'done';
  bool get isAlarm =>
      status == 'due' || status == 'escalated' || status == 'sos';

  factory Checkin.fromJson(Map<String, dynamic> j) => Checkin(
        id: j['id'] as String,
        activity: j['activity'] as String? ?? 'sonstiges',
        traveler: j['traveler'] as String? ?? 'Mama',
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
      );
}

class AppState {
  final String myId;
  final String myName;
  final String role; // mama | kind
  final List<FamilyContact> family;
  final Checkin? checkin; // Mama: ihr offener Check-in
  final List<Checkin> open; // Kinder: offene Check-ins
  final List<Checkin> recent; // Kinder: Verlauf
  final bool push;

  AppState({
    required this.myId,
    required this.myName,
    required this.role,
    required this.family,
    this.checkin,
    this.open = const [],
    this.recent = const [],
    this.push = false,
  });

  bool get isMama => role == 'mama';

  factory AppState.fromJson(Map<String, dynamic> j) {
    final me = j['me'] as Map<String, dynamic>? ?? {};
    List<Checkin> list(dynamic v) => ((v as List?) ?? [])
        .map((e) => Checkin.fromJson(e as Map<String, dynamic>))
        .toList();
    return AppState(
      myId: me['id'] as String? ?? '',
      myName: me['name'] as String? ?? '',
      role: me['role'] as String? ?? 'kind',
      family: ((j['family'] as List?) ?? [])
          .map((e) => FamilyContact.fromJson(e as Map<String, dynamic>))
          .toList(),
      checkin: j['checkin'] == null
          ? null
          : Checkin.fromJson(j['checkin'] as Map<String, dynamic>),
      open: list(j['open']),
      recent: list(j['recent']),
      push: j['push'] == true,
    );
  }
}
