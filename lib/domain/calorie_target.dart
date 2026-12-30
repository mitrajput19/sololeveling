import 'package:arise/core/local_date.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/wellness.dart';

/// The most one suggestion may move the target.
const maxTargetStep = 150;

int _round50(num v) => (v / 50).round() * 50;

/// Everyday burn with the usual steps and workout: eating this holds weight.
int maintenanceKcal(BodyProfile p, double weightKg) =>
    _round50(restingKcal(p, weightKg) * 1.2 + usualActivityKcal);

/// Today's target: the one the Player accepted, within its limits, else the
/// formula. Null while height or weight is unknown.
int? currentTarget(PlayerState p, LocalDate today) {
  final weight = latestWeightKg(p.bodyChecks);
  final profile = p.profile;
  final accepted = p.acceptedKcal;
  if (accepted == null || profile == null || weight == null) {
    return kcalTarget(profile: profile, weightKg: weight, today: today);
  }
  return accepted.clamp(
    kcalFloor(profile, weight),
    maintenanceKcal(profile, weight),
  );
}

/// The target [day] was given; for days before it was stored, the formula
/// with the weight known on that day.
int? targetOn(PlayerState p, DayRecord day) =>
    day.targetKcal ??
    kcalTarget(
      profile: p.profile,
      weightKg: weightOn(p.bodyChecks, day.date),
      today: day.date,
    );

/// A new target the System proposes. Nothing changes until the Player accepts.
class TargetSuggestion {
  const TargetSuggestion({
    required this.from,
    required this.kcal,
    required this.reason,
    required this.date,
    this.answered = false,
    this.fromChat = false,
  });

  factory TargetSuggestion.fromJson(Map<String, dynamic> j) => TargetSuggestion(
    from: (j['from'] as num).toInt(),
    kcal: (j['kcal'] as num).toInt(),
    reason: j['reason'] as String,
    date: LocalDate.parse(j['date'] as String),
    answered: (j['answered'] as bool?) ?? false,
    fromChat: (j['fromChat'] as bool?) ?? false,
  );

  final int from, kcal;
  final String reason;

  /// The body check it follows, or the day it was offered in the chat.
  final LocalDate date;
  final bool answered;

  /// Offered in the chat: it rests on no body check.
  final bool fromChat;

  TargetSuggestion asAnswered() => TargetSuggestion(
    from: from,
    kcal: kcal,
    reason: reason,
    date: date,
    answered: true,
    fromChat: fromChat,
  );

  Map<String, dynamic> toJson() => {
    'from': from,
    'kcal': kcal,
    'reason': reason,
    'date': date.toKey(),
    if (answered) 'answered': true,
    if (fromChat) 'fromChat': true,
  };

  @override
  bool operator ==(Object other) =>
      other is TargetSuggestion &&
      other.from == from &&
      other.kcal == kcal &&
      other.reason == reason &&
      other.date == date &&
      other.answered == answered &&
      other.fromChat == fromChat;

  @override
  int get hashCode => Object.hash(from, kcal, reason, date, answered, fromChat);
}

/// Offers eating at maintenance, once the Player has reached the goal. The one
/// suggestion that may move more than [maxTargetStep]. Null when that is the
/// target already, or without one.
TargetSuggestion? maintenanceSuggestion(
  PlayerState p,
  LocalDate today,
  String reason,
) {
  final now = currentTarget(p, today);
  if (now == null) return null;
  final keep = maintenanceKcal(p.profile!, latestWeightKg(p.bodyChecks)!);
  return keep == now
      ? null
      : TargetSuggestion(from: now, kcal: keep, reason: reason, date: today);
}

/// Offers the target from before [accepted], after the answer it rested on was
/// taken back. Null when that is the target already, or without one.
TargetSuggestion? wayBack(
  PlayerState p,
  LocalDate today,
  TargetSuggestion accepted,
  String reason,
) {
  final now = currentTarget(p, today);
  return now == null || now == accepted.from
      ? null
      : TargetSuggestion(
          from: now,
          kcal: accepted.from,
          reason: reason,
          date: today,
        );
}

/// The AI's [proposed] target pulled inside the limits; null when that is no
/// change, or without a target to change.
TargetSuggestion? boundSuggestion({
  required int proposed,
  required String reason,
  required PlayerState player,
  required LocalDate today,
  bool fromChat = false,
}) {
  final now = currentTarget(player, today);
  if (now == null) return null;
  final weight = latestWeightKg(player.bodyChecks)!;
  final kcal =
      _round50(proposed.clamp(now - maxTargetStep, now + maxTargetStep)).clamp(
        kcalFloor(player.profile!, weight),
        maintenanceKcal(player.profile!, weight),
      );
  return kcal == now
      ? null
      : TargetSuggestion(
          from: now,
          kcal: kcal,
          reason: reason,
          date: today,
          fromChat: fromChat,
        );
}
