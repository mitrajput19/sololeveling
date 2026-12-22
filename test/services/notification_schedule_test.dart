import 'package:arise/core/local_date.dart';
import 'package:arise/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  notificationIdScopeTests();
  const start = LocalDate(2026, 11, 28);

  test('6 messages per day with awakening, 5 without', () {
    final on = planMessages(
      from: start,
      days: 7,
      clearedDates: {},
      awakeningEnabled: true,
    );
    final off = planMessages(
      from: start,
      days: 7,
      clearedDates: {},
      awakeningEnabled: false,
    );
    expect(on.length, 42);
    expect(off.length, 35);
  });

  test('exact times and copy for a day', () {
    final m = planMessages(
      from: start,
      days: 1,
      clearedDates: {},
      awakeningEnabled: true,
    );
    expect(m.map((e) => e.at).toList(), [
      DateTime(2026, 11, 28, 7, 20),
      DateTime(2026, 11, 28, 19, 50),
      DateTime(2026, 11, 28, 21, 30),
      DateTime(2026, 11, 28, 22, 0),
      DateTime(2026, 11, 28, 22, 30),
      DateTime(2026, 11, 28, 23, 30),
    ]);
    expect(m.first.title, '[AWAKENING]');
    expect(m.last.body, '30 minutes remain. The Penalty Zone awaits.');
  });

  test('cleared date keeps only 07:20', () {
    final m = planMessages(
      from: start,
      days: 2,
      clearedDates: {start},
      awakeningEnabled: true,
    );
    final first = m.where((e) => e.at.day == 28).toList();
    expect(first.length, 1);
    expect(first.single.at, DateTime(2026, 11, 28, 7, 20));
    expect(m.where((e) => e.at.day == 29).length, 6);
  });

  test('ids unique across 7 days and a month boundary, fit int32', () {
    final m = planMessages(
      from: const LocalDate(2026, 12, 29),
      days: 7,
      clearedDates: {},
      awakeningEnabled: true,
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
