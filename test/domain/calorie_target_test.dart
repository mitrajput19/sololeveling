import 'package:arise/core/local_date.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/day_paths.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/wellness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = LocalDate(2026, 12, 29);
  const profile = BodyProfile(heightCm: 172.7, age: 25, sex: Sex.male);
  const checks = [
    BodyCheck(date: LocalDate(2026, 12, 14), waistCm: 95, weightKg: 72),
    BodyCheck(date: LocalDate(2026, 12, 28), waistCm: 94, weightKg: 70.5),
  ];
  PlayerState player({int? accepted, bool body = true}) =>
      PlayerState.initial(DateTime(2026)).copyWith(
        profile: body ? profile : null,
        bodyChecks: checks,
        acceptedKcal: accepted,
      );
  final formula = kcalTarget(profile: profile, weightKg: 70.5, today: today)!;
  TargetSuggestion? bound(int proposed, {int? accepted}) => boundSuggestion(
    proposed: proposed,
    reason: 'Flat.',
    player: player(accepted: accepted),
    today: today,
  );

  test('current target: accepted within limits, else the formula', () {
    expect(maintenanceKcal(profile, 70.5), 2400);
    expect(currentTarget(player(), today), formula);
    expect(currentTarget(player(accepted: 1900), today), 1900);
    expect(
      currentTarget(player(accepted: 900), today),
      kcalFloor(profile, 70.5),
    );
    expect(currentTarget(player(accepted: 5000), today), 2400);
    expect(currentTarget(player(accepted: 1900, body: false), today), isNull);
  });

  test('suggestion moves at most 150 and stays inside the limits', () {
    expect(bound(1000, accepted: 2000)!.kcal, 1850);
    expect(bound(9000, accepted: 2000)!.kcal, 2150);
    expect(bound(9000, accepted: 2350)!.kcal, 2400);
    expect(bound(1000, accepted: 1700)!.kcal, kcalFloor(profile, 70.5));
    expect(bound(1930, accepted: 2000)!.kcal, 1950);
    expect(bound(2010, accepted: 2000), isNull);
    final s = bound(1900, accepted: 2000)!;
    expect(
      (s.from, s.reason, s.date, s.answered),
      (2000, 'Flat.', today, false),
    );
  });

  test('a past day keeps its target; older days use the weight then', () {
    DayRecord day(LocalDate d, [int? kcal]) =>
        DayRecord(date: d, timeZone: 'IST', targetKcal: kcal);
    const mid = LocalDate(2026, 12, 20);
    expect(targetOn(player(accepted: 1900), day(mid, 1950)), 1950);
    expect(
      targetOn(player(accepted: 1900), day(mid)),
      kcalTarget(profile: profile, weightKg: 72, today: mid),
    );
    expect(targetOn(player(), day(const LocalDate(2026, 12, 1))), isNull);
    expect(weightOn(checks, const LocalDate(2026, 12, 14)), 72);
    expect(weightOn(checks, const LocalDate(2026, 12, 13)), isNull);
  });

  test('new fields survive JSON; old records load without them', () {
    final p = player(
      accepted: 1900,
    ).copyWith(targetSuggestion: bound(1800, accepted: 1900));
    expect(PlayerState.fromJson(p.toJson()), p);
    final old = PlayerState.fromJson(player().toJson());
    expect((old.acceptedKcal, old.targetSuggestion), (null, null));
    const d = DayRecord(date: today, timeZone: 'IST', targetKcal: 1900);
    expect(DayRecord.fromJson(d.toJson()), d);
    expect(d.copyWith(targetKcal: null).targetKcal, isNull);
  });

  test('chat targets open 7 days after one was accepted', () {
    expect(chatTargetOpen(null, today), isTrue);
    expect(chatTargetOpen(today.addDays(-6), today), isFalse);
    expect(chatTargetOpen(today.addDays(-7), today), isTrue);
  });
}
