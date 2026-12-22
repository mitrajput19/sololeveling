import 'package:arise/core/local_date.dart';
import 'package:arise/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  notificationIdScopeTests();
  const start = LocalDate(2026, 11, 28);

  List<DateTime> times(List<ScheduledMessage> m) => [for (final e in m) e.at];
  DateTime at(int h, int mi) => DateTime(2026, 11, 28, h, mi);

  test('5 messages per uncleared day', () {
    final m = planMessages(from: start, days: 7, clearedDates: {});
    expect(m.length, 35);
  });

  test('uncleared normal day: 07:00, 19:30, 21:30, 22:30, 23:30', () {
    final m = planMessages(from: start, days: 1, clearedDates: {});
    expect(times(m), [
      at(7, 0),
      at(19, 30),
      at(21, 30),
      at(22, 30),
      at(23, 30),
    ]);
    expect(m.last.body, '30 minutes remain. The Penalty Zone awaits.');
  });

  test('cleared date plans nothing', () {
    final m = planMessages(from: start, days: 2, clearedDates: {start});
    expect(m.where((e) => e.at.day == 28), isEmpty);
    expect(m.where((e) => e.at.day == 29).length, 5);
  });

  test('walk in progress skips 22:30 and 23:30 only', () {
    final m = planMessages(
      from: start,
      days: 1,
      clearedDates: {},
      walkInProgress: true,
    );
    expect(times(m), [at(7, 0), at(19, 30), at(21, 30)]);
  });

  test('assessment day has no walk slot', () {
    final m = planMessages(
      from: start,
      days: 1,
      clearedDates: {},
      noWalkDates: {start},
    );
    expect(times(m), [at(7, 0), at(19, 30), at(22, 30), at(23, 30)]);
  });

  test('no morning slot today when orders are not ready', () {
    final m = planMessages(
      from: start,
      days: 2,
      clearedDates: {},
      ordersReady: false,
    );
    expect(m.where((e) => e.at.day == 28 && e.at.hour == 7), isEmpty);
    expect(m.where((e) => e.at.day == 29 && e.at.hour == 7).length, 1);
  });

  test('heavy day evening reminder is the short-quest copy at 19:30', () {
    final m = planMessages(
      from: start,
      days: 2,
      clearedDates: {},
      heavyDay: start.addDays(1),
    );
    final today = m.firstWhere((e) => e.at.day == 28 && e.at.hour == 19);
    final heavy = m.firstWhere((e) => e.at.day == 29 && e.at.hour == 19);
    expect(heavy.at, DateTime(2026, 11, 29, 19, 30));
    expect(heavy.body, contains('short'));
    expect(today.body, isNot(contains('short')));
  });

  test('today evening shows what is left; AI warning text wins', () {
    var m = planMessages(
      from: start,
      days: 1,
      clearedDates: {},
      leftToday: '3 sets remain. About 10 min.',
    );
    expect(m[1].body, '3 sets remain. About 10 min.');
    m = planMessages(
      from: start,
      days: 1,
      clearedDates: {},
      leftToday: 'left',
      todayWarnings: {'evening': 'Move.'},
    );
    expect(m[1].body, 'Move.');
  });

  test('ids unique across 7 days and a month boundary, fit int32', () {
    final m = planMessages(
      from: const LocalDate(2026, 12, 29),
      days: 7,
      clearedDates: {},
    );
    expect(m.map((e) => e.id).toSet().length, m.length);
    expect(m.every((e) => e.id > 0 && e.id < 2147483647), isTrue);
  });
}

void notificationIdScopeTests() {
  test('reschedule cancels only day-message ids, not rest-end or water', () {
    final ids = dayMessageIds([
      200000,
      200005,
      NotificationService.restEndId,
      NotificationService.waterBaseId,
      NotificationService.waterBaseId + 3,
    ]);
    expect(ids, [200000, 200005]);
  });
}
