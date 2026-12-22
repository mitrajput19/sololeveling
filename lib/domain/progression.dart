import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';

const int maxLevel = 100;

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
    QuestKind.assessment => 100,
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
