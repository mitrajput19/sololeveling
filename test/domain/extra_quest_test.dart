import 'package:arise/core/local_date.dart';
import 'package:arise/domain/extra_quest.dart';
import 'package:arise/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> raw(String name, {int reps = 12, int minutes = 10}) => {
    'sets': [
      {'name': name, 'reps': reps, 'kcal': 7},
      {'name': name, 'reps': reps, 'kcal': 7},
    ],
    'minutes': minutes,
    'xp': 5,
  };

  test('AI quest: kept up to 30 minutes, no core work, junk refused', () {
    expect(parseExtraQuest(raw('Goblet Squat (5 kg)'))!.sets, hasLength(2));
    expect(parseExtraQuest(raw('Squat', minutes: 30)), isNotNull);
    expect(parseExtraQuest(raw('Squat', minutes: 31)), isNull);
    expect(parseExtraQuest(raw('Plank')), isNull);
    expect(parseExtraQuest(null), isNull);
    expect(parseExtraQuest('x'), isNull);
    expect(extraWalk().estimatedMinutes, lessThanOrEqualTo(maxExtraMinutes));
  });

  test('when it may be offered', () {
    const day = DayRecord(date: LocalDate(2026, 12, 28), timeZone: 'IST');
    bool ok(DayRecord d, int hour, {bool penalty = false}) => extraOfferable(
      d,
      now: DateTime(2026, 12, 28, hour, 59),
      inPenalty: penalty,
    );
    expect(ok(day, 21), isTrue);
    expect(ok(day, 22), isFalse);
    expect(ok(day, 0), isFalse);
    expect(ok(day, 15, penalty: true), isFalse);
    expect(ok(day.copyWith(outcome: DayOutcome.excused), 15), isFalse);
    expect(ok(day.copyWith(outcome: DayOutcome.cleared), 15), isTrue);
    expect(ok(day.copyWith(extraQuest: extraWalk()), 15), isFalse);
  });

  test('saved with the day; old days load', () {
    final d = DayRecord(
      date: const LocalDate(2026, 12, 28),
      timeZone: 'IST',
      extraQuest: extraWalk(),
      extraDeclined: true,
      extraRewarded: true,
    );
    expect(DayRecord.fromJson(d.toJson()), d);
    final old = d.toJson()
      ..remove('extraQuest')
      ..remove('extraDeclined')
      ..remove('extraRewarded');
    expect(DayRecord.fromJson(old).extraQuest, isNull);
  });
}
