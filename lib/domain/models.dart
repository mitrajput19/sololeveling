import 'package:arise/domain/ai_system.dart';
import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/exercise_tag.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/core/local_date.dart';

enum StatType { str, agi, vit, sen }

enum Rank { e, d, c, b, a, s, national, monarch }

enum Focus { push, legs, pull, recovery }

enum QuestKind {
  normal,
  fatigued,
  emergency,
  penalty,
  returnOfHunter,

  /// Legacy: only read from old stored days, never created.
  rankTrial,

  /// Legacy: only read from old stored days, never created.
  jobChange,
  awakening,
  assessment,
}

/// [excused]: the System ruled today a rest day. Not cleared, not missed:
/// no penalty, and the streak neither grows nor breaks.
enum DayOutcome { cleared, clearedFatigued, clearedEmergency, missed, excused }

/// How a day was cleared. [tired], [walk] and [reduced] are the reduced
/// paths: they clear the day for the streak at half XP and share one cap.
enum DayPath { full, tired, walk, reduced, assessment }

/// True when [o] counts as a cleared Daily Quest.
bool isClearedOutcome(DayOutcome? o) =>
    o == DayOutcome.cleared ||
    o == DayOutcome.clearedFatigued ||
    o == DayOutcome.clearedEmergency;

enum TodayStatus { normal, penaltyZone, returnOfHunter }

/// Sentinel so nullable fields can be cleared via copyWith.
class _Unset {
  const _Unset();
}

const Object _unset = _Unset();

T _enum<T extends Enum>(List<T> values, Object? name) => values.firstWhere(
  (e) => e.name == name,
  orElse: () => throw FormatException('Unknown enum value', name),
);

LocalDate? _date(Object? v) => v == null ? null : LocalDate.parse(v as String);
DateTime? _dt(Object? v) => v == null ? null : DateTime.parse(v as String);

bool _listEq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapEq<K, V>(Map<K, V> a, Map<K, V> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (!b.containsKey(e.key) || b[e.key] != e.value) return false;
  }
  return true;
}

class Stats {
  const Stats({
    required this.str,
    required this.agi,
    required this.vit,
    required this.sen,
  });

  factory Stats.fromJson(Map<String, dynamic> j) => Stats(
    str: j['str'] as int,
    agi: j['agi'] as int,
    vit: j['vit'] as int,
    sen: j['sen'] as int,
  );

  final int str, agi, vit, sen;

  Stats add(StatType t, int n) => switch (t) {
    StatType.str => copyWith(str: str + n),
    StatType.agi => copyWith(agi: agi + n),
    StatType.vit => copyWith(vit: vit + n),
    StatType.sen => copyWith(sen: sen + n),
  };

  Stats copyWith({int? str, int? agi, int? vit, int? sen}) => Stats(
    str: str ?? this.str,
    agi: agi ?? this.agi,
    vit: vit ?? this.vit,
    sen: sen ?? this.sen,
  );

  Map<String, dynamic> toJson() => {
    'str': str,
    'agi': agi,
    'vit': vit,
    'sen': sen,
  };

  @override
  bool operator ==(Object other) =>
      other is Stats &&
      other.str == str &&
      other.agi == agi &&
      other.vit == vit &&
      other.sen == sen;

  @override
  int get hashCode => Object.hash(str, agi, vit, sen);

  @override
  String toString() => 'Stats($str, $agi, $vit, $sen)';
}

class ExerciseSet {
  const ExerciseSet({
    required this.exerciseId,
    this.targetReps,
    this.targetSeconds,
    this.loggedReps,
    this.loggedSeconds,
    this.amrap = false,
    this.name,
    this.cue,
    this.startedAt,
    this.finishedAt,
    this.restSeconds,
    this.restTakenSeconds,
    this.morning = false,
    this.kcal,
    this.tag,
  });

  factory ExerciseSet.fromJson(Map<String, dynamic> j) => ExerciseSet(
    exerciseId: j['exerciseId'] as String,
    targetReps: j['targetReps'] as int?,
    targetSeconds: j['targetSeconds'] as int?,
    loggedReps: j['loggedReps'] as int?,
    loggedSeconds: j['loggedSeconds'] as int?,
    amrap: (j['amrap'] as bool?) ?? false,
    name: j['name'] as String?,
    cue: j['cue'] as String?,
    startedAt: _dt(j['startedAt']),
    finishedAt: _dt(j['finishedAt']),
    restSeconds: j['restSeconds'] as int?,
    restTakenSeconds: j['restTakenSeconds'] as int?,
    morning: (j['morning'] as bool?) ?? false,
    kcal: (j['kcal'] as num?)?.toInt(),
    tag: parseTag(j['tag']),
  );

  static DateTime? _dt(Object? v) => v is String ? DateTime.tryParse(v) : null;

  final String exerciseId;

  /// Display name/cue for AI-chosen exercises outside the library.
  final String? name;
  final String? cue;
  final int? targetReps;
  final int? targetSeconds;
  final int? loggedReps;
  final int? loggedSeconds;

  /// When the set was started / logged (local time).
  final DateTime? startedAt, finishedAt;

  /// Planned rest after this set, and the rest actually taken before it.
  final int? restSeconds, restTakenSeconds;

  /// Part of the suggested morning block (AI orders mark these).
  final bool morning;

  /// The AI's calories for this set at its target (null: we estimate).
  final int? kcal;

  /// What it trains, as the AI named it (null: found by its name).
  final ExerciseTag? tag;

  /// Seconds between start and finish, when both were recorded.
  int? get durationSeconds => startedAt == null || finishedAt == null
      ? null
      : finishedAt!.difference(startedAt!).inSeconds;

  /// As many reps as possible (last set of each strength exercise).
  final bool amrap;

  bool get done => loggedReps != null || loggedSeconds != null;

  ExerciseSet copyWith({
    String? exerciseId,
    Object? targetReps = _unset,
    Object? targetSeconds = _unset,
    Object? loggedReps = _unset,
    Object? loggedSeconds = _unset,
    bool? amrap,
    Object? startedAt = _unset,
    Object? finishedAt = _unset,
    Object? restSeconds = _unset,
    Object? restTakenSeconds = _unset,
    bool? morning,
  }) => ExerciseSet(
    morning: morning ?? this.morning,
    // The number belongs to the old target.
    kcal:
        (identical(targetReps, _unset) || targetReps == this.targetReps) &&
            (identical(targetSeconds, _unset) ||
                targetSeconds == this.targetSeconds)
        ? kcal
        : null,
    name: name,
    cue: cue,
    tag: exerciseId == null || exerciseId == this.exerciseId ? tag : null,
    exerciseId: exerciseId ?? this.exerciseId,
    targetReps: identical(targetReps, _unset)
        ? this.targetReps
        : targetReps as int?,
    targetSeconds: identical(targetSeconds, _unset)
        ? this.targetSeconds
        : targetSeconds as int?,
    loggedReps: identical(loggedReps, _unset)
        ? this.loggedReps
        : loggedReps as int?,
    loggedSeconds: identical(loggedSeconds, _unset)
        ? this.loggedSeconds
        : loggedSeconds as int?,
    amrap: amrap ?? this.amrap,
    startedAt: identical(startedAt, _unset)
        ? this.startedAt
        : startedAt as DateTime?,
    finishedAt: identical(finishedAt, _unset)
        ? this.finishedAt
        : finishedAt as DateTime?,
    restSeconds: identical(restSeconds, _unset)
        ? this.restSeconds
        : restSeconds as int?,
    restTakenSeconds: identical(restTakenSeconds, _unset)
        ? this.restTakenSeconds
        : restTakenSeconds as int?,
  );

  Map<String, dynamic> toJson() => {
    'exerciseId': exerciseId,
    'targetReps': targetReps,
    'targetSeconds': targetSeconds,
    'loggedReps': loggedReps,
    'loggedSeconds': loggedSeconds,
    'amrap': amrap,
    if (name != null) 'name': name,
    if (cue != null) 'cue': cue,
    if (startedAt != null) 'startedAt': startedAt!.toIso8601String(),
    if (finishedAt != null) 'finishedAt': finishedAt!.toIso8601String(),
    if (restSeconds != null) 'restSeconds': restSeconds,
    if (restTakenSeconds != null) 'restTakenSeconds': restTakenSeconds,
    if (morning) 'morning': true,
    if (kcal != null) 'kcal': kcal,
    if (tag != null) 'tag': tag!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is ExerciseSet &&
      other.exerciseId == exerciseId &&
      other.targetReps == targetReps &&
      other.targetSeconds == targetSeconds &&
      other.loggedReps == loggedReps &&
      other.loggedSeconds == loggedSeconds &&
      other.amrap == amrap &&
      other.name == name &&
      other.cue == cue &&
      other.startedAt == startedAt &&
      other.finishedAt == finishedAt &&
      other.restSeconds == restSeconds &&
      other.restTakenSeconds == restTakenSeconds &&
      other.morning == morning &&
      other.tag == tag &&
      other.kcal == kcal;

  @override
  int get hashCode => Object.hash(
    morning,
    kcal,
    exerciseId,
    targetReps,
    targetSeconds,
    loggedReps,
    loggedSeconds,
    amrap,
    name,
    cue,
    startedAt,
    finishedAt,
    restSeconds,
    restTakenSeconds,
    tag,
  );
}

class QuestPlan {
  const QuestPlan({
    required this.kind,
    required this.focus,
    required this.sets,
    required this.estimatedMinutes,
    this.xp,
    this.stats,
  });

  factory QuestPlan.fromJson(Map<String, dynamic> j) => QuestPlan(
    kind: _enum(QuestKind.values, j['kind']),
    focus: _enum(Focus.values, j['focus']),
    sets: [
      for (final s in j['sets'] as List)
        ExerciseSet.fromJson(Map<String, dynamic>.from(s as Map)),
    ],
    estimatedMinutes: j['estimatedMinutes'] as int,
    xp: j['xp'] as int?,
    stats: j['stats'] is Map
        ? Stats.fromJson(Map<String, dynamic>.from(j['stats'] as Map))
        : null,
  );

  final QuestKind kind;
  final Focus focus;
  final List<ExerciseSet> sets;
  final int estimatedMinutes;

  /// Rewards set by the AI System. Null: rule-based rewards.
  final int? xp;
  final Stats? stats;

  bool get byAi => xp != null;

  QuestPlan copyWith({
    QuestKind? kind,
    Focus? focus,
    List<ExerciseSet>? sets,
    int? estimatedMinutes,
  }) => QuestPlan(
    kind: kind ?? this.kind,
    focus: focus ?? this.focus,
    sets: sets ?? this.sets,
    estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
    xp: xp,
    stats: stats,
  );

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'focus': focus.name,
    'sets': [for (final s in sets) s.toJson()],
    'estimatedMinutes': estimatedMinutes,
    if (xp != null) 'xp': xp,
    if (stats != null) 'stats': stats!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is QuestPlan &&
      other.kind == kind &&
      other.focus == focus &&
      other.estimatedMinutes == estimatedMinutes &&
      other.xp == xp &&
      other.stats == stats &&
      _listEq(other.sets, sets);

  @override
  int get hashCode => Object.hash(
    kind,
    focus,
    estimatedMinutes,
    xp,
    stats,
    Object.hashAll(sets),
  );
}

/// The AI's daily movement side quest: a steps or active-minutes target.
class Movement {
  const Movement({this.steps, this.minutes, required this.label});

  factory Movement.fromJson(Map<String, dynamic> j) => Movement(
    steps: (j['steps'] as num?)?.toInt(),
    minutes: (j['minutes'] as num?)?.toInt(),
    label: (j['label'] as String?) ?? 'Move',
  );

  final int? steps;
  final int? minutes;
  final String label;

  Map<String, dynamic> toJson() => {
    if (steps != null) 'steps': steps,
    if (minutes != null) 'minutes': minutes,
    'label': label,
  };

  @override
  bool operator ==(Object other) =>
      other is Movement &&
      other.steps == steps &&
      other.minutes == minutes &&
      other.label == label;

  @override
  int get hashCode => Object.hash(steps, minutes, label);
}

/// A late "finish with a walk" (chosen 21:30-22:30). Steps count from
/// [chosenAt]; either target ends it.
class WalkState {
  const WalkState({
    required this.chosenAt,
    this.targetSteps,
    this.targetMinutes,
    this.done = false,
  });

  factory WalkState.fromJson(Map<String, dynamic> j) => WalkState(
    chosenAt: DateTime.parse(j['chosenAt'] as String),
    targetSteps: (j['targetSteps'] as num?)?.toInt(),
    targetMinutes: (j['targetMinutes'] as num?)?.toInt(),
    done: (j['done'] as bool?) ?? false,
  );

  final DateTime chosenAt;
  final int? targetSteps;
  final int? targetMinutes;
  final bool done;

  WalkState copyWith({bool? done}) => WalkState(
    chosenAt: chosenAt,
    targetSteps: targetSteps,
    targetMinutes: targetMinutes,
    done: done ?? this.done,
  );

  Map<String, dynamic> toJson() => {
    'chosenAt': chosenAt.toIso8601String(),
    if (targetSteps != null) 'targetSteps': targetSteps,
    if (targetMinutes != null) 'targetMinutes': targetMinutes,
    'done': done,
  };

  @override
  bool operator ==(Object other) =>
      other is WalkState &&
      other.chosenAt == chosenAt &&
      other.targetSteps == targetSteps &&
      other.targetMinutes == targetMinutes &&
      other.done == done;

  @override
  int get hashCode => Object.hash(chosenAt, targetSteps, targetMinutes, done);
}

class DayRecord {
  const DayRecord({
    required this.date,
    this.outcome,
    this.quest,
    this.penaltyQuest,
    this.penaltyCleared = false,
    this.startedAt,
    this.finishedAt,
    required this.timeZone,
    this.awakeningDone = false,
    this.restCheckIn = false,
    this.directive,
    this.awakeningQuest,
    this.diet,
    this.water = const [],
    this.dietRewarded = false,
    this.waterRewarded = false,
    this.appeal,
    this.movement,
    this.movementDone = false,
    this.path,
    this.walk,
    this.rerolls = 0,
    this.meals = const [],
    this.fuelAdvice,
    this.fuelSwaps = const [],
    this.extraQuest,
    this.extraDeclined = false,
    this.extraRewarded = false,
    this.targetKcal,
    this.chat = const [],
  });

  factory DayRecord.fromJson(Map<String, dynamic> j) => DayRecord(
    date: LocalDate.parse(j['date'] as String),
    outcome: j['outcome'] == null
        ? null
        : _enum(DayOutcome.values, j['outcome']),
    quest: j['quest'] == null
        ? null
        : QuestPlan.fromJson(Map<String, dynamic>.from(j['quest'] as Map)),
    penaltyQuest: j['penaltyQuest'] == null
        ? null
        : QuestPlan.fromJson(
            Map<String, dynamic>.from(j['penaltyQuest'] as Map),
          ),
    penaltyCleared: (j['penaltyCleared'] as bool?) ?? false,
    startedAt: _dt(j['startedAt']),
    finishedAt: _dt(j['finishedAt']),
    timeZone: j['timeZone'] as String,
    awakeningDone: (j['awakeningDone'] as bool?) ?? false,
    restCheckIn: (j['restCheckIn'] as bool?) ?? false,
    directive: j['directive'] is Map
        ? SystemDirective.fromJson(
            Map<String, dynamic>.from(j['directive'] as Map),
          )
        : null,
    awakeningQuest: j['awakeningQuest'] is Map
        ? QuestPlan.fromJson(
            Map<String, dynamic>.from(j['awakeningQuest'] as Map),
          )
        : null,
    diet: j['diet'] is Map
        ? DietCheck.fromJson(Map<String, dynamic>.from(j['diet'] as Map))
        : null,
    water: j['water'] is List
        ? [
            for (final e in j['water'] as List)
              WaterEntry.fromJson(Map<String, dynamic>.from(e as Map)),
          ]
        : const [],
    dietRewarded: (j['dietRewarded'] as bool?) ?? false,
    waterRewarded: (j['waterRewarded'] as bool?) ?? false,
    appeal: j['appeal'] is Map
        ? Appeal.fromJson(Map<String, dynamic>.from(j['appeal'] as Map))
        : null,
    movement: j['movement'] is Map
        ? Movement.fromJson(Map<String, dynamic>.from(j['movement'] as Map))
        : null,
    movementDone: (j['movementDone'] as bool?) ?? false,
    path: DayPath.values.where((x) => x.name == j['path']).firstOrNull,
    walk: j['walk'] is Map
        ? WalkState.fromJson(Map<String, dynamic>.from(j['walk'] as Map))
        : null,
    rerolls: (j['rerolls'] as num?)?.toInt() ?? 0,
    meals: [
      if (j['meals'] case final List list)
        for (final e in list)
          Meal.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    fuelAdvice: j['fuelAdvice'] as String?,
    fuelSwaps: [
      if (j['fuelSwaps'] case final List list)
        for (final e in list)
          FoodSwap.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    extraQuest: j['extraQuest'] is Map
        ? QuestPlan.fromJson(Map<String, dynamic>.from(j['extraQuest'] as Map))
        : null,
    extraDeclined: (j['extraDeclined'] as bool?) ?? false,
    extraRewarded: (j['extraRewarded'] as bool?) ?? false,
    targetKcal: (j['targetKcal'] as num?)?.toInt(),
    chat: [
      if (j['chat'] case final List list)
        for (final e in list)
          ChatMessage.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
  );

  final LocalDate date;
  final DayOutcome? outcome;
  final QuestPlan? quest;
  final QuestPlan? penaltyQuest;
  final bool penaltyCleared;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final String timeZone;
  final bool awakeningDone;
  final bool restCheckIn;

  /// The AI System's orders for this day (null: rule-based day).
  final SystemDirective? directive;

  /// The System's chosen morning Awakening (null: built-in template).
  final QuestPlan? awakeningQuest;

  /// Today's diet check-in (null: not answered).
  final DietCheck? diet;
  final List<WaterEntry> water;

  /// Reward flags so XP and VIT are granted once per day.
  final bool dietRewarded;
  final bool waterRewarded;

  /// What the Player told the System today, and its ruling.
  final Appeal? appeal;

  /// The System's movement side quest (null: none, or no Health data).
  final Movement? movement;

  /// Paid out once per day (20 XP, AGI 1).
  final bool movementDone;

  /// How the day was (or is being) cleared; null on old records.
  final DayPath? path;

  /// The late walk, if chosen today.
  final WalkState? walk;

  /// Times the Player asked the System for fresh orders today.
  final int rerolls;

  /// What the Player ate, oldest first.
  final List<Meal> meals;

  /// The System's latest advice for the next meal, and lighter products.
  final String? fuelAdvice;
  final List<FoodSwap> fuelSwaps;

  /// Optional extra work offered when over the calorie target; one per day.
  final QuestPlan? extraQuest;
  final bool extraDeclined, extraRewarded;

  /// The calorie target this day was given (null: unknown, or an old day).
  final int? targetKcal;

  /// The conversation with the System, oldest first.
  final List<ChatMessage> chat;

  DayRecord copyWith({
    LocalDate? date,
    Object? outcome = _unset,
    Object? quest = _unset,
    Object? penaltyQuest = _unset,
    bool? penaltyCleared,
    Object? startedAt = _unset,
    Object? finishedAt = _unset,
    String? timeZone,
    bool? awakeningDone,
    bool? restCheckIn,
    Object? directive = _unset,
    Object? awakeningQuest = _unset,
    Object? diet = _unset,
    List<WaterEntry>? water,
    bool? dietRewarded,
    bool? waterRewarded,
    Object? appeal = _unset,
    Object? movement = _unset,
    bool? movementDone,
    Object? path = _unset,
    Object? walk = _unset,
    int? rerolls,
    List<Meal>? meals,
    Object? fuelAdvice = _unset,
    List<FoodSwap>? fuelSwaps,
    Object? extraQuest = _unset,
    bool? extraDeclined,
    bool? extraRewarded,
    Object? targetKcal = _unset,
    List<ChatMessage>? chat,
  }) => DayRecord(
    chat: chat ?? this.chat,
    targetKcal: identical(targetKcal, _unset)
        ? this.targetKcal
        : targetKcal as int?,
    extraQuest: identical(extraQuest, _unset)
        ? this.extraQuest
        : extraQuest as QuestPlan?,
    extraDeclined: extraDeclined ?? this.extraDeclined,
    extraRewarded: extraRewarded ?? this.extraRewarded,
    meals: meals ?? this.meals,
    fuelAdvice: identical(fuelAdvice, _unset)
        ? this.fuelAdvice
        : fuelAdvice as String?,
    fuelSwaps: fuelSwaps ?? this.fuelSwaps,
    rerolls: rerolls ?? this.rerolls,
    walk: identical(walk, _unset) ? this.walk : walk as WalkState?,
    path: identical(path, _unset) ? this.path : path as DayPath?,
    movement: identical(movement, _unset)
        ? this.movement
        : movement as Movement?,
    movementDone: movementDone ?? this.movementDone,
    appeal: identical(appeal, _unset) ? this.appeal : appeal as Appeal?,
    diet: identical(diet, _unset) ? this.diet : diet as DietCheck?,
    water: water ?? this.water,
    dietRewarded: dietRewarded ?? this.dietRewarded,
    waterRewarded: waterRewarded ?? this.waterRewarded,
    date: date ?? this.date,
    outcome: identical(outcome, _unset) ? this.outcome : outcome as DayOutcome?,
    quest: identical(quest, _unset) ? this.quest : quest as QuestPlan?,
    penaltyQuest: identical(penaltyQuest, _unset)
        ? this.penaltyQuest
        : penaltyQuest as QuestPlan?,
    penaltyCleared: penaltyCleared ?? this.penaltyCleared,
    startedAt: identical(startedAt, _unset)
        ? this.startedAt
        : startedAt as DateTime?,
    finishedAt: identical(finishedAt, _unset)
        ? this.finishedAt
        : finishedAt as DateTime?,
    timeZone: timeZone ?? this.timeZone,
    awakeningDone: awakeningDone ?? this.awakeningDone,
    restCheckIn: restCheckIn ?? this.restCheckIn,
    directive: identical(directive, _unset)
        ? this.directive
        : directive as SystemDirective?,
    awakeningQuest: identical(awakeningQuest, _unset)
        ? this.awakeningQuest
        : awakeningQuest as QuestPlan?,
  );

  Map<String, dynamic> toJson() => {
    'date': date.toKey(),
    'outcome': outcome?.name,
    'quest': quest?.toJson(),
    'penaltyQuest': penaltyQuest?.toJson(),
    'penaltyCleared': penaltyCleared,
    'startedAt': startedAt?.toIso8601String(),
    'finishedAt': finishedAt?.toIso8601String(),
    'timeZone': timeZone,
    'awakeningDone': awakeningDone,
    'restCheckIn': restCheckIn,
    'directive': directive?.toJson(),
    'awakeningQuest': awakeningQuest?.toJson(),
    'diet': diet?.toJson(),
    'water': [for (final w in water) w.toJson()],
    'dietRewarded': dietRewarded,
    'waterRewarded': waterRewarded,
    if (appeal != null) 'appeal': appeal!.toJson(),
    if (movement != null) 'movement': movement!.toJson(),
    if (movementDone) 'movementDone': true,
    if (path != null) 'path': path!.name,
    if (walk != null) 'walk': walk!.toJson(),
    if (rerolls > 0) 'rerolls': rerolls,
    if (meals.isNotEmpty) 'meals': [for (final m in meals) m.toJson()],
    if (fuelAdvice != null) 'fuelAdvice': fuelAdvice,
    if (fuelSwaps.isNotEmpty)
      'fuelSwaps': [for (final x in fuelSwaps) x.toJson()],
    if (extraQuest != null) 'extraQuest': extraQuest!.toJson(),
    if (extraDeclined) 'extraDeclined': true,
    if (extraRewarded) 'extraRewarded': true,
    if (targetKcal != null) 'targetKcal': targetKcal,
    if (chat.isNotEmpty) 'chat': [for (final m in chat) m.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is DayRecord &&
      other.rerolls == rerolls &&
      _listEq(other.meals, meals) &&
      other.fuelAdvice == fuelAdvice &&
      _listEq(other.fuelSwaps, fuelSwaps) &&
      other.extraQuest == extraQuest &&
      other.extraDeclined == extraDeclined &&
      other.extraRewarded == extraRewarded &&
      other.targetKcal == targetKcal &&
      _listEq(other.chat, chat) &&
      other.date == date &&
      other.outcome == outcome &&
      other.quest == quest &&
      other.penaltyQuest == penaltyQuest &&
      other.penaltyCleared == penaltyCleared &&
      other.startedAt == startedAt &&
      other.finishedAt == finishedAt &&
      other.timeZone == timeZone &&
      other.awakeningDone == awakeningDone &&
      other.restCheckIn == restCheckIn &&
      other.directive == directive &&
      other.awakeningQuest == awakeningQuest &&
      other.diet == diet &&
      other.dietRewarded == dietRewarded &&
      other.waterRewarded == waterRewarded &&
      other.appeal == appeal &&
      other.movement == movement &&
      other.movementDone == movementDone &&
      other.path == path &&
      other.walk == walk &&
      _listEq(other.water, water);

  @override
  int get hashCode => Object.hashAll([
    rerolls,
    Object.hashAll(meals),
    fuelAdvice,
    Object.hashAll(fuelSwaps),
    extraQuest,
    extraDeclined,
    extraRewarded,
    targetKcal,
    Object.hashAll(chat),
    diet,
    Object.hashAll(water),
    dietRewarded,
    waterRewarded,
    appeal,
    movement,
    movementDone,
    path,
    walk,
    directive,
    awakeningQuest,
    date,
    outcome,
    quest,
    penaltyQuest,
    penaltyCleared,
    startedAt,
    finishedAt,
    timeZone,
    awakeningDone,
    restCheckIn,
  ]);
}

class LadderPosition {
  const LadderPosition({
    required this.step,
    required this.reps,
    required this.hitStreak,
  });

  factory LadderPosition.fromJson(Map<String, dynamic> j) => LadderPosition(
    step: j['step'] as int,
    reps: j['reps'] as int,
    hitStreak: j['hitStreak'] as int,
  );

  final int step;
  final int reps;
  final int hitStreak;

  LadderPosition copyWith({int? step, int? reps, int? hitStreak}) =>
      LadderPosition(
        step: step ?? this.step,
        reps: reps ?? this.reps,
        hitStreak: hitStreak ?? this.hitStreak,
      );

  Map<String, dynamic> toJson() => {
    'step': step,
    'reps': reps,
    'hitStreak': hitStreak,
  };

  @override
  bool operator ==(Object other) =>
      other is LadderPosition &&
      other.step == step &&
      other.reps == reps &&
      other.hitStreak == hitStreak;

  @override
  int get hashCode => Object.hash(step, reps, hitStreak);
}

class PlayerState {
  const PlayerState({
    required this.totalXp,
    required this.stats,
    required this.unspentPoints,
    required this.rank,
    required this.streak,
    required this.totalClears,
    required this.rotationIndex,
    required this.ladders,
    required this.titles,
    this.lastClosedDate,
    required this.todayStatus,
    required this.createdAt,
    this.memory = const SystemMemory(),
    this.records = const {},
    this.schemaVersion = 1,
    this.bodyChecks = const [],
    this.weighIns = const [],
    this.assessments = const [],
    this.heavyDayFor,
    this.heavyPlans = const [],
    this.profile,
    this.acceptedKcal,
    this.targetAcceptedOn,
    this.targetSuggestion,
  });

  factory PlayerState.initial(DateTime createdAt) => PlayerState(
    totalXp: 0,
    stats: const Stats(str: 5, agi: 5, vit: 5, sen: 5),
    unspentPoints: 0,
    rank: Rank.e,
    streak: 0,
    totalClears: 0,
    rotationIndex: 0,
    ladders: const {},
    titles: const {},
    lastClosedDate: null,
    todayStatus: TodayStatus.normal,
    createdAt: createdAt,
    schemaVersion: currentSchemaVersion,
  );

  factory PlayerState.fromJson(Map<String, dynamic> j) => PlayerState(
    totalXp: j['totalXp'] as int,
    stats: Stats.fromJson(Map<String, dynamic>.from(j['stats'] as Map)),
    unspentPoints: j['unspentPoints'] as int,
    rank: _enum(Rank.values, j['rank']),
    streak: j['streak'] as int,
    totalClears: j['totalClears'] as int,
    rotationIndex: j['rotationIndex'] as int,
    ladders: {
      for (final e in (j['ladders'] as Map).entries)
        e.key as String: LadderPosition.fromJson(
          Map<String, dynamic>.from(e.value as Map),
        ),
    },
    titles: {for (final t in j['titles'] as List) t as String},
    lastClosedDate: _date(j['lastClosedDate']),
    todayStatus: _enum(TodayStatus.values, j['todayStatus']),
    createdAt: DateTime.parse(j['createdAt'] as String),
    memory: j['memory'] is Map
        ? SystemMemory.fromJson(Map<String, dynamic>.from(j['memory'] as Map))
        : const SystemMemory(),
    records: j['records'] is Map
        ? {
            for (final e in (j['records'] as Map).entries)
              e.key as String: ExerciseRecord.fromJson(
                Map<String, dynamic>.from(e.value as Map),
              ),
          }
        : const {},
    schemaVersion: (j['schemaVersion'] as num?)?.toInt() ?? 1,
    bodyChecks: j['bodyChecks'] is List
        ? [
            for (final e in j['bodyChecks'] as List)
              BodyCheck.fromJson(Map<String, dynamic>.from(e as Map)),
          ]
        : const [],
    weighIns: j['weighIns'] is List
        ? [
            for (final e in j['weighIns'] as List)
              WeighIn.fromJson(Map<String, dynamic>.from(e as Map)),
          ]
        : const [],
    assessments: j['assessments'] is List
        ? [
            for (final e in j['assessments'] as List)
              AssessmentResult.fromJson(Map<String, dynamic>.from(e as Map)),
          ]
        : const [],
    heavyDayFor: _date(j['heavyDayFor']),
    heavyPlans: j['heavyPlans'] is List
        ? [
            for (final e in j['heavyPlans'] as List)
              if (_date(e) case final d?) d,
          ]
        : const [],
    profile: j['profile'] is Map
        ? BodyProfile.fromJson(Map<String, dynamic>.from(j['profile'] as Map))
        : null,
    acceptedKcal: (j['acceptedKcal'] as num?)?.toInt(),
    targetAcceptedOn: _date(j['targetAcceptedOn']),
    targetSuggestion: j['targetSuggestion'] is Map
        ? TargetSuggestion.fromJson(
            Map<String, dynamic>.from(j['targetSuggestion'] as Map),
          )
        : null,
  );

  /// Version written by this build; older players are migrated on load.
  static const currentSchemaVersion = 3;

  final int totalXp;
  final Stats stats;
  final int unspentPoints;
  final Rank rank;
  final int streak;
  final int totalClears;
  final int rotationIndex;
  final Map<String, LadderPosition> ladders;
  final Set<String> titles;
  final LocalDate? lastClosedDate;
  final TodayStatus todayStatus;
  final DateTime createdAt;

  /// The AI System's rulebook and past rank verdicts.
  final SystemMemory memory;

  /// Personal bests and history per exercise, keyed by [exerciseKey].
  final Map<String, ExerciseRecord> records;
  final int schemaVersion;

  /// Weekly waist/weight checks, oldest first.
  final List<BodyCheck> bodyChecks;

  /// Weights between the checks, one per day, oldest first.
  final List<WeighIn> weighIns;

  /// Hunter Assessment results, oldest first.
  final List<AssessmentResult> assessments;

  /// The day the Player flagged as heavy ("Tomorrow is heavy").
  final LocalDate? heavyDayFor;

  /// Dates flagged heavy, newest last; feeds the 2-per-7-days cap.
  final List<LocalDate> heavyPlans;

  /// Height, age and sex for the calorie target (null: not set).
  final BodyProfile? profile;

  /// The calorie target the Player accepted (null: the formula).
  final int? acceptedKcal;

  /// When a target was last accepted.
  final LocalDate? targetAcceptedOn;

  /// The System's latest suggestion, answered or not.
  final TargetSuggestion? targetSuggestion;

  PlayerState copyWith({
    int? totalXp,
    Stats? stats,
    int? unspentPoints,
    Rank? rank,
    int? streak,
    int? totalClears,
    int? rotationIndex,
    Map<String, LadderPosition>? ladders,
    Set<String>? titles,
    Object? lastClosedDate = _unset,
    TodayStatus? todayStatus,
    DateTime? createdAt,
    SystemMemory? memory,
    Map<String, ExerciseRecord>? records,
    int? schemaVersion,
    List<BodyCheck>? bodyChecks,
    List<WeighIn>? weighIns,
    List<AssessmentResult>? assessments,
    Object? heavyDayFor = _unset,
    List<LocalDate>? heavyPlans,
    BodyProfile? profile,
    int? acceptedKcal,
    LocalDate? targetAcceptedOn,
    Object? targetSuggestion = _unset,
  }) => PlayerState(
    acceptedKcal: acceptedKcal ?? this.acceptedKcal,
    targetAcceptedOn: targetAcceptedOn ?? this.targetAcceptedOn,
    targetSuggestion: identical(targetSuggestion, _unset)
        ? this.targetSuggestion
        : targetSuggestion as TargetSuggestion?,
    profile: profile ?? this.profile,
    heavyDayFor: identical(heavyDayFor, _unset)
        ? this.heavyDayFor
        : heavyDayFor as LocalDate?,
    heavyPlans: heavyPlans ?? this.heavyPlans,
    assessments: assessments ?? this.assessments,
    bodyChecks: bodyChecks ?? this.bodyChecks,
    weighIns: weighIns ?? this.weighIns,
    memory: memory ?? this.memory,
    records: records ?? this.records,
    schemaVersion: schemaVersion ?? this.schemaVersion,
    totalXp: totalXp ?? this.totalXp,
    stats: stats ?? this.stats,
    unspentPoints: unspentPoints ?? this.unspentPoints,
    rank: rank ?? this.rank,
    streak: streak ?? this.streak,
    totalClears: totalClears ?? this.totalClears,
    rotationIndex: rotationIndex ?? this.rotationIndex,
    ladders: ladders ?? this.ladders,
    titles: titles ?? this.titles,
    lastClosedDate: identical(lastClosedDate, _unset)
        ? this.lastClosedDate
        : lastClosedDate as LocalDate?,
    todayStatus: todayStatus ?? this.todayStatus,
    createdAt: createdAt ?? this.createdAt,
  );

  Map<String, dynamic> toJson() => {
    'totalXp': totalXp,
    'stats': stats.toJson(),
    'unspentPoints': unspentPoints,
    'rank': rank.name,
    'streak': streak,
    'totalClears': totalClears,
    'rotationIndex': rotationIndex,
    'ladders': {for (final e in ladders.entries) e.key: e.value.toJson()},
    'titles': titles.toList()..sort(),
    'lastClosedDate': lastClosedDate?.toKey(),
    'todayStatus': todayStatus.name,
    'createdAt': createdAt.toIso8601String(),
    'memory': memory.toJson(),
    'records': {for (final e in records.entries) e.key: e.value.toJson()},
    'schemaVersion': schemaVersion,
    'bodyChecks': [for (final b in bodyChecks) b.toJson()],
    if (weighIns.isNotEmpty) 'weighIns': [for (final w in weighIns) w.toJson()],
    'assessments': [for (final a in assessments) a.toJson()],
    if (heavyDayFor != null) 'heavyDayFor': heavyDayFor!.toKey(),
    if (heavyPlans.isNotEmpty)
      'heavyPlans': [for (final d in heavyPlans) d.toKey()],
    if (profile != null) 'profile': profile!.toJson(),
    if (acceptedKcal != null) 'acceptedKcal': acceptedKcal,
    if (targetAcceptedOn != null) 'targetAcceptedOn': targetAcceptedOn!.toKey(),
    if (targetSuggestion != null)
      'targetSuggestion': targetSuggestion!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is PlayerState &&
      other.totalXp == totalXp &&
      other.stats == stats &&
      other.unspentPoints == unspentPoints &&
      other.rank == rank &&
      other.streak == streak &&
      other.totalClears == totalClears &&
      other.rotationIndex == rotationIndex &&
      _mapEq(other.ladders, ladders) &&
      other.titles.length == titles.length &&
      other.titles.containsAll(titles) &&
      other.lastClosedDate == lastClosedDate &&
      other.todayStatus == todayStatus &&
      other.createdAt == createdAt &&
      other.memory == memory &&
      other.schemaVersion == schemaVersion &&
      _listEq(other.bodyChecks, bodyChecks) &&
      _listEq(other.weighIns, weighIns) &&
      _listEq(other.assessments, assessments) &&
      other.heavyDayFor == heavyDayFor &&
      _listEq(other.heavyPlans, heavyPlans) &&
      other.profile == profile &&
      other.acceptedKcal == acceptedKcal &&
      other.targetAcceptedOn == targetAcceptedOn &&
      other.targetSuggestion == targetSuggestion &&
      _mapEq(other.records, records);

  @override
  int get hashCode => Object.hashAll([
    totalXp,
    stats,
    unspentPoints,
    rank,
    streak,
    totalClears,
    rotationIndex,
    Object.hashAllUnordered(
      ladders.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAllUnordered(titles),
    lastClosedDate,
    todayStatus,
    createdAt,
    memory,
    schemaVersion,
    Object.hashAll(bodyChecks),
    Object.hashAll(weighIns),
    Object.hashAll(assessments),
    heavyDayFor,
    Object.hashAll(heavyPlans),
    profile,
    acceptedKcal,
    targetAcceptedOn,
    targetSuggestion,
    Object.hashAllUnordered(
      records.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  ]);
}
