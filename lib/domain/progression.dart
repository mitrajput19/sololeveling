import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';

const int maxLevel = 100;
const int pointsPerLevel = 3;

const Map<Rank, int> rankLevelGates = {
  Rank.d: 10,
  Rank.c: 21,
  Rank.b: 35,
  Rank.a: 47,
  Rank.s: 60,
  Rank.national: 78,
  Rank.monarch: 92,
};

/// XP required to go from [level] to level + 1.
int xpToNext(int level) => 200 + 2 * level;

/// Total XP needed to reach [level] from level 1 (level 1 = 0).
int cumulativeXpForLevel(int level) {
  final n = level - 1;
  if (n <= 0) return 0;
  return 200 * n + n * (n + 1);
}

int levelForXp(int totalXp) {
  var level = 1;
  while (level < maxLevel && totalXp >= cumulativeXpForLevel(level + 1)) {
    level++;
  }
  return level;
}

int xpIntoLevel(int totalXp) =>
    totalXp - cumulativeXpForLevel(levelForXp(totalXp));

/// 1-based program week (days 0-6 since creation = week 1).
int programWeek(PlayerState p, LocalDate today) {
  final start = LocalDate.fromDateTime(p.createdAt);
  return start.daysUntil(today) ~/ 7 + 1;
}

bool isRecoveryWeek(int week) => week % 6 == 0;

/// The rank immediately after the current one, if its level gate is met.
/// (A rank trial is still required to actually promote.)
Rank? nextRankEligible(PlayerState p) {
  final idx = p.rank.index + 1;
  if (idx >= Rank.values.length) return null;
  final next = Rank.values[idx];
  final gate = rankLevelGates[next];
  if (gate == null) return null;
  return levelForXp(p.totalXp) >= gate ? next : null;
}

int rewardXp(QuestKind kind, {required int streak}) {
  final base = switch (kind) {
    QuestKind.normal => 100,
    QuestKind.fatigued => 70,
    QuestKind.emergency => 30,
    QuestKind.penalty => 20,
    QuestKind.returnOfHunter => 60,
    QuestKind.rankTrial => 150,
    QuestKind.jobChange => 200,
    QuestKind.awakening => 10,
  };
  if (kind == QuestKind.penalty || kind == QuestKind.awakening) return base;
  final capped = streak < 10 ? streak : 10;
  return (base * (1 + capped * 0.02)).round();
}

/// XP lost on a miss; never drops below the current level's floor.
int xpLoss(int totalXp) {
  final into = xpIntoLevel(totalXp);
  return into < 100 ? into : 100;
}

StatType _primary(Focus f) =>
    f == Focus.recovery ? StatType.vit : StatType.str;

Stats statGainsFor(QuestKind kind, Focus focus) {
  const zero = Stats(str: 0, agi: 0, vit: 0, sen: 0);
  switch (kind) {
    case QuestKind.penalty:
      return zero.add(StatType.vit, 1);
    case QuestKind.awakening:
      return zero.add(StatType.sen, 1);
    case QuestKind.emergency:
    case QuestKind.fatigued:
      return zero.add(_primary(focus), 1);
    case QuestKind.normal:
    case QuestKind.returnOfHunter:
    case QuestKind.rankTrial:
    case QuestKind.jobChange:
      return switch (focus) {
        Focus.push || Focus.pull => zero.add(StatType.str, 1),
        Focus.legs => zero.add(StatType.str, 1).add(StatType.agi, 1),
        Focus.recovery => zero.add(StatType.vit, 1).add(StatType.sen, 1),
      };
  }
}
