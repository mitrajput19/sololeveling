import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('curve', () {
    expect(cumulativeXpForLevel(1), 0);
    expect(cumulativeXpForLevel(2), 202);
    expect(levelForXp(201), 1);
    expect(levelForXp(202), 2);
    expect(levelForXp(9999999), 100);
    expect(xpIntoLevel(210), 8);
  });
  test('pacing hits spec rank windows at ~110 xp/clear, 5.5 clears/week', () {
    double week(int lvl) => cumulativeXpForLevel(lvl) / 110 / 5.5;
    expect(week(10), inInclusiveRange(3, 4.5));
    expect(week(21), inInclusiveRange(7, 9.5));
    expect(week(35), inInclusiveRange(12, 14.5));
    expect(week(47), inInclusiveRange(17, 19.5));
    expect(week(60), inInclusiveRange(22, 26));
    expect(week(78), inInclusiveRange(33, 39));
    expect(week(92), inInclusiveRange(42, 47));
    expect(week(100), inInclusiveRange(47, 52));
  });
  test('recovery weeks', () {
    expect(
      [
        for (var w = 1; w <= 18; w++)
          if (isRecoveryWeek(w)) w,
      ],
      [6, 12, 18],
    );
  });
  test('programWeek', () {
    final p = PlayerState.initial(DateTime(2026, 1, 1, 15));
    expect(programWeek(p, const LocalDate(2026, 1, 1)), 1);
    expect(programWeek(p, const LocalDate(2026, 1, 7)), 1);
    expect(programWeek(p, const LocalDate(2026, 1, 8)), 2);
  });
  test('nextRankEligible', () {
    final p = PlayerState.initial(DateTime(2026, 1, 1));
    expect(nextRankEligible(p), isNull);
    final at10 = p.copyWith(totalXp: cumulativeXpForLevel(10));
    expect(nextRankEligible(at10), Rank.d);
    // no skipping
    final high = p.copyWith(totalXp: cumulativeXpForLevel(70));
    expect(nextRankEligible(high), Rank.d);
    expect(nextRankEligible(high.copyWith(rank: Rank.a)), Rank.s);
    expect(nextRankEligible(high.copyWith(rank: Rank.b)), Rank.a);
  });
  test('nextRankEligible monarch', () {
    final p = PlayerState.initial(
      DateTime(2026, 1, 1),
    ).copyWith(rank: Rank.monarch, totalXp: cumulativeXpForLevel(100));
    expect(nextRankEligible(p), isNull);
  });
  test('reward with streak bonus caps at +20%', () {
    expect(rewardXp(QuestKind.normal, streak: 0), 100);
    expect(rewardXp(QuestKind.normal, streak: 30), 120);
    expect(rewardXp(QuestKind.penalty, streak: 30), 20);
    expect(rewardXp(QuestKind.awakening, streak: 30), 10);
    expect(rewardXp(QuestKind.rankTrial, streak: 0), 150);
  });
  test('xp loss never de-levels', () {
    final xp = cumulativeXpForLevel(5) + 40;
    expect(xpLoss(xp), 40);
    expect(levelForXp(xp - xpLoss(xp)), 5);
    expect(xpLoss(cumulativeXpForLevel(5) + 150), 100);
  });
  test('statGainsFor', () {
    expect(
      statGainsFor(QuestKind.normal, Focus.push),
      const Stats(str: 1, agi: 0, vit: 0, sen: 0),
    );
    expect(
      statGainsFor(QuestKind.normal, Focus.legs),
      const Stats(str: 1, agi: 1, vit: 0, sen: 0),
    );
    expect(
      statGainsFor(QuestKind.normal, Focus.recovery),
      const Stats(str: 0, agi: 0, vit: 1, sen: 1),
    );
    expect(
      statGainsFor(QuestKind.emergency, Focus.legs),
      const Stats(str: 1, agi: 0, vit: 0, sen: 0),
    );
    expect(
      statGainsFor(QuestKind.fatigued, Focus.recovery),
      const Stats(str: 0, agi: 0, vit: 1, sen: 0),
    );
    expect(
      statGainsFor(QuestKind.penalty, Focus.push),
      const Stats(str: 0, agi: 0, vit: 1, sen: 0),
    );
    expect(
      statGainsFor(QuestKind.awakening, Focus.push),
      const Stats(str: 0, agi: 0, vit: 0, sen: 1),
    );
    expect(
      statGainsFor(QuestKind.rankTrial, Focus.pull),
      const Stats(str: 1, agi: 0, vit: 0, sen: 0),
    );
    expect(pointsPerLevel, 3);
  });
}
