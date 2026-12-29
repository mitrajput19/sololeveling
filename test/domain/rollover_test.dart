import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/rollover.dart';
import 'package:arise/domain/wellness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = LocalDate(2026, 11, 28);
  final xp = cumulativeXpForLevel(3) + 150; // loss = 100

  PlayerState player({
    LocalDate? lastClosed,
    TodayStatus status = TodayStatus.normal,
    int? totalXp,
    DateTime? createdAt,
  }) => PlayerState.initial(createdAt ?? DateTime(2026, 9, 1)).copyWith(
    totalXp: totalXp ?? xp,
    streak: 5,
    lastClosedDate: lastClosed,
    todayStatus: status,
  );

  DayRecord cleared(LocalDate d, {bool penaltyCleared = false}) => DayRecord(
    date: d,
    outcome: DayOutcome.cleared,
    penaltyCleared: penaltyCleared,
    timeZone: 'Europe/London',
  );

  Map<LocalDate, DayRecord> recs(List<DayRecord> l) => {
    for (final r in l) r.date: r,
  };

  test('a day never opened keeps the accepted calorie target', () {
    final p = player(lastClosed: today.addDays(-2)).copyWith(
      profile: const BodyProfile(heightCm: 172.7, age: 25, sex: Sex.male),
      bodyChecks: [
        BodyCheck(date: today.addDays(-9), waistCm: 94, weightKg: 70.5),
      ],
    );
    int? closed(PlayerState p) => rollover(
      player: p,
      days: const {},
      today: today,
    ).closedDays.single.targetKcal;
    expect(closed(p.copyWith(acceptedKcal: 1900)), 1900);
    expect(closed(p), isNull);
  });

  test('no gap -> unchanged', () {
    final p = player(lastClosed: today.addDays(-1));
    final r = rollover(player: p, days: const {}, today: today);
    expect(r.player, p);
    expect(r.closedDays, isEmpty);
  });

  test('one miss -> penaltyZone, xp loss once, streak 0', () {
    final p = player(lastClosed: today.addDays(-2));
    final r = rollover(player: p, days: const {}, today: today);
    expect(r.player.todayStatus, TodayStatus.penaltyZone);
    expect(r.player.totalXp, xp - 100);
    expect(r.player.streak, 0);
    expect(r.player.lastClosedDate, today.addDays(-1));
    expect(r.closedDays.single.date, today.addDays(-1));
    expect(r.closedDays.single.outcome, DayOutcome.missed);
  });

  test('cleared day keeps status normal and streak', () {
    final p = player(lastClosed: today.addDays(-2));
    final r = rollover(
      player: p,
      days: recs([cleared(today.addDays(-1))]),
      today: today,
    );
    expect(r.player.todayStatus, TodayStatus.normal);
    expect(r.player.totalXp, xp);
    expect(r.player.streak, 5);
    expect(r.closedDays.single, cleared(today.addDays(-1)));
  });

  test('two misses -> returnOfHunter, single xp loss', () {
    final p = player(lastClosed: today.addDays(-3));
    final r = rollover(player: p, days: const {}, today: today);
    expect(r.player.todayStatus, TodayStatus.returnOfHunter);
    expect(r.player.totalXp, xp - 100);
    expect(r.closedDays.length, 2);
    expect(r.closedDays.every((d) => d.outcome == DayOutcome.missed), isTrue);
  });

  test('long gap collapses to single return', () {
    final p = player(lastClosed: today.addDays(-41));
    final r = rollover(player: p, days: const {}, today: today);
    expect(r.player.todayStatus, TodayStatus.returnOfHunter);
    expect(r.player.totalXp, xp - xpLoss(xp));
    expect(r.closedDays.length, 40);
  });

  test('missed penalty day -> returnOfHunter with no additional xp loss', () {
    final d = today.addDays(-1);
    final p = player(
      lastClosed: today.addDays(-2),
      status: TodayStatus.penaltyZone,
    );
    final r = rollover(player: p, days: recs([cleared(d)]), today: today);
    expect(r.player.todayStatus, TodayStatus.returnOfHunter);
    expect(r.player.totalXp, xp);
    expect(r.player.streak, 0);
    expect(r.closedDays.single.outcome, DayOutcome.missed);
  });

  test('penalty day cleared with penaltyCleared -> normal', () {
    final d = today.addDays(-1);
    final p = player(
      lastClosed: today.addDays(-2),
      status: TodayStatus.penaltyZone,
    );
    final r = rollover(
      player: p,
      days: recs([cleared(d, penaltyCleared: true)]),
      today: today,
    );
    expect(r.player.todayStatus, TodayStatus.normal);
    expect(r.player.totalXp, xp);
  });

  test('returnOfHunter day cleared -> normal', () {
    final p = player(
      lastClosed: today.addDays(-2),
      status: TodayStatus.returnOfHunter,
    );
    final r = rollover(
      player: p,
      days: recs([cleared(today.addDays(-1))]),
      today: today,
    );
    expect(r.player.todayStatus, TodayStatus.normal);
    expect(r.player.totalXp, xp);
  });

  test('miss then clear -> normal', () {
    final p = player(lastClosed: today.addDays(-3));
    final r = rollover(
      player: p,
      days: recs([cleared(today.addDays(-1))]),
      today: today,
    );
    // day -2 missed (normal -> penaltyZone); day -1 cleared but not
    // penaltyCleared -> missed penalty day -> returnOfHunter.
    expect(r.player.todayStatus, TodayStatus.returnOfHunter);
    final r2 = rollover(
      player: p,
      days: recs([cleared(today.addDays(-1), penaltyCleared: true)]),
      today: today,
    );
    expect(r2.player.todayStatus, TodayStatus.normal);
    expect(r2.player.totalXp, xp - 100);
    expect(r2.player.streak, 0);
  });

  test('missed day with existing record keeps its fields', () {
    final d = today.addDays(-1);
    final rec = DayRecord(date: d, timeZone: 'Asia/Tokyo', awakeningDone: true);
    final p = player(lastClosed: today.addDays(-2));
    final r = rollover(player: p, days: recs([rec]), today: today);
    expect(r.closedDays.single, rec.copyWith(outcome: DayOutcome.missed));
  });

  test('rollover is idempotent', () {
    final p = player(lastClosed: today.addDays(-6));
    final days = recs([cleared(today.addDays(-4))]);
    final r1 = rollover(player: p, days: days, today: today);
    final r2 = rollover(
      player: r1.player,
      days: {...days, for (final d in r1.closedDays) d.date: d},
      today: today,
    );
    expect(r2.player, r1.player);
    expect(r2.player.totalXp, r1.player.totalXp);
    expect(r2.closedDays, isEmpty);
  });

  test('first day after install is never a miss', () {
    final p = player(createdAt: DateTime(2026, 11, 28, 9));
    final r = rollover(player: p, days: const {}, today: today);
    expect(r.player, p);
    expect(r.closedDays, isEmpty);
  });

  test('install day not cleared is a miss the next day', () {
    final p = player(createdAt: DateTime(2026, 11, 27, 9));
    final r = rollover(player: p, days: const {}, today: today);
    expect(r.player.todayStatus, TodayStatus.penaltyZone);
    expect(r.closedDays.single.date, today.addDays(-1));
    expect(r.closedDays.single.timeZone, 'unknown');
  });

  test('level never decreases', () {
    for (final start in [
      0,
      50,
      cumulativeXpForLevel(5),
      cumulativeXpForLevel(5) + 30,
      xp,
    ]) {
      final p = player(lastClosed: today.addDays(-10), totalXp: start);
      final r = rollover(player: p, days: const {}, today: today);
      expect(levelForXp(r.player.totalXp), levelForXp(start));
      expect(r.player.totalXp, greaterThanOrEqualTo(0));
    }
  });
}
