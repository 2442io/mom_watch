import 'package:cloud_firestore/cloud_firestore.dart';

enum Role { traveler, child }

Role roleFromString(String? s) => s == 'traveler' ? Role.traveler : Role.child;
String roleToString(Role r) => r == Role.traveler ? 'traveler' : 'child';

class Member {
  final String uid;
  final String name;
  final Role role;
  final String phone;

  Member({
    required this.uid,
    required this.name,
    required this.role,
    required this.phone,
  });

  factory Member.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Member(
      uid: d.id,
      name: (m['name'] as String?) ?? '?',
      role: roleFromString(m['role'] as String?),
      phone: (m['phone'] as String?) ?? '',
    );
  }
}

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

/// Status eines Check-ins:
/// active    = unterwegs, Zeit läuft
/// due       = Zeit abgelaufen, Alarm bei der unterwegs-Person
/// escalated = keine Reaktion, Familie wurde alarmiert
/// sos       = Hilfe-Knopf gedrückt
/// done      = wieder zurück
class Checkin {
  final String id;
  final String activity;
  final String travelerUid;
  final String travelerName;
  final String status;
  final DateTime startedAt;
  final DateTime deadline;
  final DateTime? endedAt;
  final double? lat;
  final double? lng;
  final DateTime? locationAt;
  final Map<String, dynamic> acks;
  final String? handledByName;
  final String? handledByUid;
  final String? sosReason;
  final int extensions;

  Checkin({
    required this.id,
    required this.activity,
    required this.travelerUid,
    required this.travelerName,
    required this.status,
    required this.startedAt,
    required this.deadline,
    this.endedAt,
    this.lat,
    this.lng,
    this.locationAt,
    required this.acks,
    this.handledByName,
    this.handledByUid,
    this.sosReason,
    required this.extensions,
  });

  bool get isOpen => status != 'done';
  bool get isAlarm =>
      status == 'due' || status == 'escalated' || status == 'sos';
  bool get hasLocation => lat != null && lng != null;
  String get mapsUrl => 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';

  factory Checkin.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    DateTime ts(dynamic v) =>
        v is Timestamp ? v.toDate() : DateTime.fromMillisecondsSinceEpoch(0);
    final loc = m['location'] as Map<String, dynamic>?;
    final handled = m['handledBy'] as Map<String, dynamic>?;
    return Checkin(
      id: d.id,
      activity: (m['activity'] as String?) ?? 'sonstiges',
      travelerUid: (m['travelerUid'] as String?) ?? '',
      travelerName: (m['travelerName'] as String?) ?? 'Mama',
      status: (m['status'] as String?) ?? 'active',
      startedAt: ts(m['startedAt']),
      deadline: ts(m['deadline']),
      endedAt: m['endedAt'] is Timestamp ? ts(m['endedAt']) : null,
      lat: (loc?['lat'] as num?)?.toDouble(),
      lng: (loc?['lng'] as num?)?.toDouble(),
      locationAt: loc?['at'] is Timestamp ? ts(loc!['at']) : null,
      acks: (m['acks'] as Map<String, dynamic>?) ?? {},
      handledByName: handled?['name'] as String?,
      handledByUid: handled?['uid'] as String?,
      sosReason: m['sosReason'] as String?,
      extensions: (m['extensions'] as num?)?.toInt() ?? 0,
    );
  }
}
