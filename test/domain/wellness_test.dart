import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/wellness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('targets', () {
    test('water target', () {
      expect(waterTargetMl(weightKg: 85, questCleared: false), 3000);
      expect(waterTargetMl(weightKg: 85, questCleared: true), 3500);
      expect(waterTargetMl(weightKg: 60, questCleared: false), 2500);
      expect(waterTargetMl(weightKg: 130, questCleared: false), 4000);
      expect(waterTargetMl(weightKg: null, questCleared: false), 3000);
    });

    test('protein target', () {
      expect(proteinTargetG(85), 136);
    });

    test('containers left', () {
      expect(containersLeft(3000, 1800, 750), 2);
      expect(containersLeft(3000, 1800, 300), 4);
      expect(containersLeft(3000, 3200, 300), 0);
    });
  });

  group('bodyCheckDue', () {
    final d = LocalDate(2026, 12, 1);
    BodyCheck at(LocalDate x) => BodyCheck(date: x, waistCm: 90, weightKg: 85);
    test('none -> due', () => expect(bodyCheckDue(const [], d), isTrue));
    test('6 days -> not due', () {
      expect(bodyCheckDue([at(d)], d.addDays(6)), isFalse);
    });
    test('7 days -> due', () {
      expect(bodyCheckDue([at(d)], d.addDays(7)), isTrue);
    });
    test('uses the latest check', () {
      expect(bodyCheckDue([at(d.addDays(5)), at(d)], d.addDays(8)), isFalse);
    });
  });

  group('water reminders', () {
    final today = LocalDate(2026, 12, 22);
    test('only slots ahead and behind pace', () {
      final now = DateTime(2026, 12, 22, 11);
      final slots = waterReminderTimes(
        today: today,
        now: now,
        loggedMl: 0,
        targetMl: 3000,
      );
      expect(slots.map((s) => s.hour), [13, 16, 19]);
    });

    test('on pace skips the slot', () {
      final now = DateTime(2026, 12, 22, 11);
      final slots = waterReminderTimes(
        today: today,
        now: now,
        loggedMl: 1500,
        targetMl: 3000,
      );
      expect(slots.map((s) => s.hour), [16, 19]);
    });
  });

  group('json', () {
    test('old DayRecord and PlayerState json load', () {
      final day = DayRecord.fromJson({'date': '2026-12-01', 'timeZone': 'UTC'});
      expect(day.diet, isNull);
      expect(day.water, isEmpty);
      final p = PlayerState.initial(DateTime(2026, 12, 1)).toJson()
        ..remove('bodyChecks');
      expect(PlayerState.fromJson(p).bodyChecks, isEmpty);
    });

    test('new fields round trip', () {
      final day = DayRecord(
        date: LocalDate(2026, 12, 1),
        timeZone: 'UTC',
        diet: const DietCheck(protein: true),
        water: [
          WaterEntry(
            container: 'Home glass',
            ml: 300,
            at: DateTime(2026, 12, 1, 9),
          ),
        ],
        dietRewarded: true,
      );
      expect(DayRecord.fromJson(day.toJson()), day);
      final p = PlayerState.initial(DateTime(2026, 12, 1)).copyWith(
        bodyChecks: [
          BodyCheck(date: LocalDate(2026, 12, 1), waistCm: 94, weightKg: 88),
        ],
      );
      expect(PlayerState.fromJson(p.toJson()), p);
    });
  });
}
