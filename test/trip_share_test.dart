import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:mom_watch/services/i18n.dart';
import 'package:mom_watch/services/models.dart';
import 'package:mom_watch/services/trip_share.dart';

Checkin _c({String status = 'active', String activity = 'wandern', String title = '', String? link, String travelerId = 'm', String? mapUrl, DateTime? locAt, String? sos}) {
  final now = DateTime(2026, 12, 13, 14, 0);
  return Checkin(
    id: 'x',
    activity: activity,
    traveler: 'Mama',
    travelerPhone: '',
    status: status,
    startedAt: now.subtract(const Duration(hours: 1)),
    deadline: now.add(const Duration(hours: 2)),
    extensions: 0,
    acks: const [],
    title: title,
    link: link,
    travelerId: travelerId,
    mapUrl: mapUrl,
    locAt: locAt,
    sosReason: sos,
    escalateAt: now.add(const Duration(hours: 3)),
  );
}

void main() {
  final now = DateTime(2026, 12, 13, 14, 0);
  setUpAll(() async {
    await initializeDateFormatting('de_AT');
    await initializeDateFormatting('en_GB');
  });
  tearDown(() => I18n.lang.value = 'de');

  test('eigene Tour mit Link', () {
    final t = tripShareText(_c(title: 'Rax-Runde', link: 'https://example.org/tour'), myId: 'm', now: now);
    expect(t, 'Ich bin unterwegs: 🥾 Wandern – Rax-Runde.\nSeit 13:00, zurück um ca. 16:00.\nTour: https://example.org/tour');
  });

  test('Tour von jemand anderem, Ziel statt Rückweg', () {
    final t = tripShareText(_c(activity: 'reise'), myId: 'k', now: now);
    expect(t, startsWith('Mama ist unterwegs: '));
    expect(t, contains('Ankunft ca. 16:00'));
  });

  test('Alarm: Hinweis und letzter Standort', () {
    final t = tripShareText(_c(status: 'escalated', mapUrl: 'https://maps/x', locAt: DateTime(2026, 12, 13, 13, 40)), myId: 'k', now: now);
    expect(t, startsWith('⚠️ Mama wollte um 16:00 zurück sein'));
    expect(t, endsWith('Letzter Standort (13:40): https://maps/x'));
  });

  test('ohne Alarm kein Standort, kein unsicherer Link', () {
    final t = tripShareText(_c(mapUrl: 'https://maps/x', link: 'javascript:alert(1)'), myId: 'm', now: now);
    expect(t, isNot(contains('maps')));
    expect(t, isNot(contains('javascript')));
  });

  test('English', () {
    I18n.lang.value = 'en';
    final t = tripShareText(_c(), own: true, now: now);
    expect(t, startsWith("I'm out: 🥾 "));
    expect(t, contains('back around 16:00'));
  });
}
