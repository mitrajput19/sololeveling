import 'package:flutter_test/flutter_test.dart';
import 'package:arise/core/local_date.dart';

void main() {
  test('addDays crosses month/year and DST safely', () {
    expect(LocalDate(2026, 12, 31).addDays(1), LocalDate(2027, 1, 1));
    expect(LocalDate(2026, 3, 7).addDays(2), LocalDate(2026, 3, 9));
  });
  test('daysUntil', () {
    expect(LocalDate(2026, 11, 28).daysUntil(LocalDate(2026, 12, 3)), 5);
  });
  test('parse/toKey/toString/weekday/toDateTime/compare', () {
    final d = LocalDate.parse('2026-11-28');
    expect(d, LocalDate(2026, 11, 28));
    expect(d.toKey(), '2026-11-28');
    expect(d.toString(), '2026-11-28');
    expect(LocalDate(2026, 1, 5).toKey(), '2026-01-05');
    expect(d.weekday, DateTime.saturday);
    expect(d.toDateTime(), DateTime(2026, 11, 28));
    expect(d.hashCode, LocalDate(2026, 11, 28).hashCode);
    expect(d.compareTo(LocalDate(2026, 11, 29)), lessThan(0));
    expect(LocalDate.fromDateTime(DateTime(2026, 11, 28, 23, 59)), d);
  });
  test('midnight grace', () {
    final s = DateTime(2026, 11, 28, 23, 50);
    expect(
      questDateFor(startedAt: s, finishedAt: DateTime(2026, 11, 29, 0, 40)),
      LocalDate(2026, 11, 28),
    );
    expect(
      questDateFor(startedAt: s, finishedAt: DateTime(2026, 11, 29, 1, 0)),
      LocalDate(2026, 11, 28),
    );
    expect(
      questDateFor(startedAt: s, finishedAt: DateTime(2026, 11, 29, 1, 5)),
      LocalDate(2026, 11, 29),
    );
    expect(
      questDateFor(
        startedAt: DateTime(2026, 11, 29, 0, 10),
        finishedAt: DateTime(2026, 11, 29, 0, 30),
      ),
      LocalDate(2026, 11, 29),
    );
  });
  test('gameDay ends at 01:00', () {
    expect(gameDay(DateTime(2026, 11, 29, 0, 40)), LocalDate(2026, 11, 28));
    expect(gameDay(DateTime(2026, 11, 29, 0, 59)), LocalDate(2026, 11, 28));
    expect(gameDay(DateTime(2026, 11, 29, 1, 0)), LocalDate(2026, 11, 29));
    expect(gameDay(DateTime(2026, 11, 28, 23, 50)), LocalDate(2026, 11, 28));
    expect(gameDay(DateTime(2027, 1, 1, 0, 10)), LocalDate(2026, 12, 31));
  });
}
