import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'location_service.dart';
import 'models.dart';

/// Lokales Profil auf diesem Gerät.
class Profile {
  final String familyId;
  final Role role;
  final String name;
  Profile(this.familyId, this.role, this.name);
}

class FamilyService {
  FamilyService._();
  static final instance = FamilyService._();

  final _db = FirebaseFirestore.instance;
  String get uid => FirebaseAuth.instance.currentUser!.uid;

  Profile? profile;

  DocumentReference<Map<String, dynamic>> get familyRef =>
      _db.collection('families').doc(profile!.familyId);
  CollectionReference<Map<String, dynamic>> get checkinsRef =>
      familyRef.collection('checkins');
  CollectionReference<Map<String, dynamic>> get membersRef =>
      familyRef.collection('members');

  Future<void> ensureSignedIn() async {
    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
  }

  Future<Profile?> loadProfile() async {
    final p = await SharedPreferences.getInstance();
    final fid = p.getString('familyId');
    if (fid == null) return null;
    // Prüfen, ob die Mitgliedschaft auf dem Server noch existiert.
    try {
      final m = await _db
          .collection('families')
          .doc(fid)
          .collection('members')
          .doc(uid)
          .get();
      if (!m.exists) return null;
      final member = Member.fromDoc(m);
      profile = Profile(fid, member.role, member.name);
      return profile;
    } catch (_) {
      // Offline: lokale Daten verwenden.
      profile = Profile(fid, roleFromString(p.getString('role')),
          p.getString('name') ?? '');
      return profile;
    }
  }

  Future<void> _saveLocal() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('familyId', profile!.familyId);
    await p.setString('role', roleToString(profile!.role));
    await p.setString('name', profile!.name);
  }

  Future<void> leave() async {
    final p = await SharedPreferences.getInstance();
    await p.clear();
    profile = null;
  }

  static String _randomCode(int len, String alphabet) {
    final r = Random.secure();
    return List.generate(len, (_) => alphabet[r.nextInt(alphabet.length)])
        .join();
  }

  /// Neue Familie anlegen. Gibt den Beitritts-Code zurück.
  Future<String> createFamily({
    required String familyName,
    required String name,
    required String phone,
    required Role role,
  }) async {
    final code = _randomCode(6, 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789');
    final ntfyTopic =
        'momwatch-${_randomCode(20, 'abcdefghijklmnopqrstuvwxyz0123456789')}';
    final fam = _db.collection('families').doc();
    final batch = _db.batch();
    batch.set(fam, {
      'name': familyName,
      'code': code,
      'ntfyTopic': ntfyTopic,
      'createdBy': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('joinCodes').doc(code), {'familyId': fam.id});
    batch.set(fam.collection('members').doc(uid), {
      'name': name,
      'phone': phone,
      'role': roleToString(role),
      'joinCode': code,
      'joinedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
    profile = Profile(fam.id, role, name);
    await _saveLocal();
    return code;
  }

  /// Einer Familie per Code beitreten.
  Future<void> joinFamily({
    required String code,
    required String name,
    required String phone,
    required Role role,
  }) async {
    final c = code.trim().toUpperCase();
    final jc = await _db.collection('joinCodes').doc(c).get();
    if (!jc.exists) {
      throw Exception('Diesen Code gibt es nicht.');
    }
    final fid = jc.data()!['familyId'] as String;
    await _db
        .collection('families')
        .doc(fid)
        .collection('members')
        .doc(uid)
        .set({
      'name': name,
      'phone': phone,
      'role': roleToString(role),
      'joinCode': c,
      'joinedAt': FieldValue.serverTimestamp(),
    });
    profile = Profile(fid, role, name);
    await _saveLocal();
  }

  Future<void> updateMe(Map<String, dynamic> data) =>
      membersRef.doc(uid).set(data, SetOptions(merge: true));

  Future<void> saveToken(String token, {required bool web}) => membersRef
      .doc(uid)
      .set({
        web ? 'webTokens' : 'androidTokens': FieldValue.arrayUnion([token])
      }, SetOptions(merge: true));

  Stream<List<Member>> members() => membersRef
      .snapshots()
      .map((s) => s.docs.map(Member.fromDoc).toList());

  Stream<Map<String, dynamic>> family() =>
      familyRef.snapshots().map((s) => s.data() ?? {});

  /// Offener Check-in der unterwegs-Person (dieses Gerät).
  Stream<Checkin?> myOpenCheckin() => checkinsRef
      .where('travelerUid', isEqualTo: uid)
      .where('status', whereIn: ['active', 'due', 'escalated', 'sos'])
      .snapshots()
      .map((s) {
        if (s.docs.isEmpty) return null;
        final list = s.docs.map(Checkin.fromDoc).toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
        return list.first;
      });

  Stream<List<Checkin>> recentCheckins() => checkinsRef
      .orderBy('startedAt', descending: true)
      .limit(20)
      .snapshots()
      .map((s) => s.docs.map(Checkin.fromDoc).toList());

  Future<Map<String, dynamic>?> _locationMap() async {
    final pos = await LocationService.current();
    if (pos == null) return null;
    return {
      'lat': pos.latitude,
      'lng': pos.longitude,
      'acc': pos.accuracy,
      'at': FieldValue.serverTimestamp(),
    };
  }

  Future<String> startCheckin(String activity, int minutes) async {
    final now = DateTime.now();
    final ref = checkinsRef.doc();
    await ref.set({
      'activity': activity,
      'durationMin': minutes,
      'travelerUid': uid,
      'travelerName': profile!.name,
      'status': 'active',
      'startedAt': Timestamp.fromDate(now),
      'deadline': Timestamp.fromDate(now.add(Duration(minutes: minutes))),
      'acks': <String, dynamic>{},
      'extensions': 0,
    });
    // Standort nachreichen (kann ein paar Sekunden dauern).
    updateLocation(ref.id);
    return ref.id;
  }

  Future<void> updateLocation(String checkinId) async {
    final loc = await _locationMap();
    if (loc == null) return;
    await checkinsRef.doc(checkinId).update({'location': loc});
  }

  Future<DateTime> extend(Checkin c, int minutes) async {
    final now = DateTime.now();
    final base = c.deadline.isAfter(now) ? c.deadline : now;
    final nd = base.add(Duration(minutes: minutes));
    await checkinsRef.doc(c.id).update({
      'status': 'active',
      'deadline': Timestamp.fromDate(nd),
      'dueAt': null,
      'extensions': FieldValue.increment(1),
    });
    updateLocation(c.id);
    return nd;
  }

  Future<void> finish(Checkin c) => checkinsRef.doc(c.id).update({
        'status': 'done',
        'endedAt': FieldValue.serverTimestamp(),
      });

  /// Hilfe/SOS: bestehenden Check-in auf SOS setzen oder neuen anlegen.
  Future<void> sos({Checkin? open, String reason = 'Hilfe-Knopf'}) async {
    final loc = await _locationMap();
    if (open != null) {
      await checkinsRef.doc(open.id).update({
        'status': 'sos',
        'sosReason': reason,
        'sosAt': FieldValue.serverTimestamp(),
        if (loc != null) 'location': loc,
      });
      return;
    }
    final now = DateTime.now();
    await checkinsRef.doc().set({
      'activity': 'sonstiges',
      'durationMin': 0,
      'travelerUid': uid,
      'travelerName': profile!.name,
      'status': 'sos',
      'sosReason': reason,
      'sosAt': FieldValue.serverTimestamp(),
      'startedAt': Timestamp.fromDate(now),
      'deadline': Timestamp.fromDate(now),
      'acks': <String, dynamic>{},
      'extensions': 0,
      if (loc != null) 'location': loc,
    });
  }

  Future<void> ack(Checkin c) => checkinsRef.doc(c.id).update({
        'acks.$uid': {
          'name': profile!.name,
          'at': FieldValue.serverTimestamp(),
        }
      });

  Future<void> takeCare(Checkin c) => checkinsRef.doc(c.id).update({
        'handledBy': {
          'uid': uid,
          'name': profile!.name,
          'at': FieldValue.serverTimestamp(),
        },
        'acks.$uid': {
          'name': profile!.name,
          'at': FieldValue.serverTimestamp(),
        },
      });

  /// Von Kindern: Check-in als erledigt markieren (z. B. nach Anruf).
  Future<void> closeByChild(Checkin c) => checkinsRef.doc(c.id).update({
        'status': 'done',
        'endedAt': FieldValue.serverTimestamp(),
        'closedBy': profile!.name,
      });
}
