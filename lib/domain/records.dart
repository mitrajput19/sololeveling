import '../core/local_date.dart';
import 'exercise_library.dart';
import 'models.dart';

enum RecordUnit { reps, seconds }

const int _recentCap = 5;

class RecordSession {
  const RecordSession({required this.date, required this.values});

  factory RecordSession.fromJson(Map<String, dynamic> j) => RecordSession(
    date: LocalDate.parse(j['date'] as String),
    values: [for (final v in (j['values'] as List)) (v as num).toInt()],
  );

  final LocalDate date;
  final List<int> values;

  /// Best logged set of the session.
  int get best => values.reduce((a, b) => a > b ? a : b);

  Map<String, dynamic> toJson() => {'date': date.toKey(), 'values': values};

  @override
  bool operator ==(Object other) =>
      other is RecordSession &&
      other.date == date &&
      _intsEq(other.values, values);

  @override
  int get hashCode => Object.hash(date, Object.hashAll(values));
}

class ExerciseRecord {
  const ExerciseRecord({
    required this.key,
    required this.name,
    required this.unit,
    required this.firstDate,
    required this.lastDate,
    required this.bestDate,
    required this.firstValue,
    required this.lastValue,
    required this.bestValue,
    required this.sessions,
    this.recent = const [],
  });

  factory ExerciseRecord.fromJson(Map<String, dynamic> j) {
    final unitName = j['unit'] as String?;
    return ExerciseRecord(
      key: j['key'] as String,
      name: j['name'] as String,
      unit: RecordUnit.values.firstWhere(
        (u) => u.name == unitName,
        orElse: () => RecordUnit.reps,
      ),
      firstDate: LocalDate.parse(j['firstDate'] as String),
      lastDate: LocalDate.parse(j['lastDate'] as String),
      bestDate: LocalDate.parse(j['bestDate'] as String),
      firstValue: (j['firstValue'] as num).toInt(),
      lastValue: (j['lastValue'] as num).toInt(),
      bestValue: (j['bestValue'] as num).toInt(),
      sessions: (j['sessions'] as num?)?.toInt() ?? 1,
      recent: [
        for (final s in (j['recent'] as List? ?? const []))
          RecordSession.fromJson(Map<String, dynamic>.from(s as Map)),
      ],
    );
  }

  final String key;
  final String name;
  final RecordUnit unit;
  final LocalDate firstDate, lastDate, bestDate;
  final int firstValue, lastValue, bestValue, sessions;

  /// Last [_recentCap] sessions, newest last.
  final List<RecordSession> recent;

  ExerciseRecord copyWith({
    String? name,
    RecordUnit? unit,
    LocalDate? firstDate,
    LocalDate? lastDate,
    LocalDate? bestDate,
    int? firstValue,
    int? lastValue,
    int? bestValue,
    int? sessions,
    List<RecordSession>? recent,
  }) => ExerciseRecord(
    key: key,
    name: name ?? this.name,
    unit: unit ?? this.unit,
    firstDate: firstDate ?? this.firstDate,
    lastDate: lastDate ?? this.lastDate,
    bestDate: bestDate ?? this.bestDate,
    firstValue: firstValue ?? this.firstValue,
    lastValue: lastValue ?? this.lastValue,
    bestValue: bestValue ?? this.bestValue,
    sessions: sessions ?? this.sessions,
    recent: recent ?? this.recent,
  );

  Map<String, dynamic> toJson() => {
    'key': key,
    'name': name,
    'unit': unit.name,
    'firstDate': firstDate.toKey(),
    'lastDate': lastDate.toKey(),
    'bestDate': bestDate.toKey(),
    'firstValue': firstValue,
    'lastValue': lastValue,
    'bestValue': bestValue,
    'sessions': sessions,
    'recent': [for (final s in recent) s.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is ExerciseRecord &&
      other.key == key &&
      other.name == name &&
      other.unit == unit &&
      other.firstDate == firstDate &&
      other.lastDate == lastDate &&
      other.bestDate == bestDate &&
      other.firstValue == firstValue &&
      other.lastValue == lastValue &&
      other.bestValue == bestValue &&
      other.sessions == sessions &&
      _listEq(other.recent, recent);

  @override
  int get hashCode => Object.hash(
    key,
    name,
    unit,
    firstDate,
    lastDate,
    bestDate,
    firstValue,
    lastValue,
    bestValue,
    sessions,
    Object.hashAll(recent),
  );
}

/// Normalised key so naming variants of one exercise share a record.
String exerciseKey(String name) {
  final cleaned = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  if (cleaned.isEmpty) return '';
  final words = <String>[];
  for (final w in cleaned.split(' ')) {
    // "ups" -> "up", "squats" -> "squat"; "press" and "lb" stay as they are.
    if (w.length >= 3 && w.endsWith('s') && !w.endsWith('ss')) {
      words.add(w.substring(0, w.length - 1));
    } else {
      words.add(w);
    }
  }
  return words.join('-');
}

/// Folds one finished quest into [records]. Unlogged sets are ignored.
Map<String, ExerciseRecord> applyQuest(
  Map<String, ExerciseRecord> records,
  QuestPlan quest,
  LocalDate date,
  String Function(ExerciseSet) nameOf,
) {
  final grouped = <String, List<ExerciseSet>>{};
  final names = <String, String>{};
  for (final s in quest.sets) {
    if (!s.done) continue;
    final name = nameOf(s);
    final key = exerciseKey(name);
    if (key.isEmpty) continue;
    (grouped[key] ??= []).add(s);
    names.putIfAbsent(key, () => name);
  }

  final out = Map<String, ExerciseRecord>.of(records);
  grouped.forEach((key, sets) {
    final unit = sets.first.loggedReps != null
        ? RecordUnit.reps
        : RecordUnit.seconds;
    final values = [for (final s in sets) (s.loggedReps ?? s.loggedSeconds)!];
    final existing = out[key];
    out[key] = existing == null
        ? _first(key, names[key]!, unit, date, values)
        : _update(existing, date, values);
  });
  return out;
}

int _max(List<int> v) => v.reduce((a, b) => a > b ? a : b);

ExerciseRecord _first(
  String key,
  String name,
  RecordUnit unit,
  LocalDate date,
  List<int> values,
) {
  final v = _max(values);
  return ExerciseRecord(
    key: key,
    name: name,
    unit: unit,
    firstDate: date,
    lastDate: date,
    bestDate: date,
    firstValue: v,
    lastValue: v,
    bestValue: v,
    sessions: 1,
    recent: [RecordSession(date: date, values: values)],
  );
}

ExerciseRecord _update(ExerciseRecord r, LocalDate date, List<int> values) {
  var recent = List<RecordSession>.of(r.recent);
  var sessions = r.sessions;
  var sessionValues = values;
  if (recent.isNotEmpty && recent.last.date == date) {
    // Same day again (e.g. penalty quest): same session, more sets.
    sessionValues = [...recent.last.values, ...values];
    recent[recent.length - 1] = RecordSession(
      date: date,
      values: sessionValues,
    );
  } else {
    recent.add(RecordSession(date: date, values: values));
    if (recent.length > _recentCap) {
      recent = recent.sublist(recent.length - _recentCap);
    }
    sessions += 1;
  }
  final v = _max(sessionValues);
  final isBest = v > r.bestValue;
  return r.copyWith(
    lastDate: date,
    lastValue: v,
    bestValue: isBest ? v : null,
    bestDate: isBest ? date : null,
    sessions: sessions,
    recent: recent,
  );
}

/// Rebuilds all records from history: each day's quest, then penalty quest.
Map<String, ExerciseRecord> rebuildRecords(
  Map<LocalDate, DayRecord> days,
  String Function(ExerciseSet) nameOf,
) {
  final dates = days.keys.toList()..sort();
  var records = <String, ExerciseRecord>{};
  for (final d in dates) {
    final day = days[d]!;
    if (day.quest != null) {
      records = applyQuest(records, day.quest!, d, nameOf);
    }
    if (day.penaltyQuest != null) {
      records = applyQuest(records, day.penaltyQuest!, d, nameOf);
    }
  }
  return records;
}

enum RecordEventKind { newRecord, firstClear }

class RecordEvent {
  const RecordEvent({
    required this.kind,
    required this.name,
    required this.unit,
    required this.value,
    this.previous,
  });

  final RecordEventKind kind;
  final String name;
  final RecordUnit unit;
  final int value;
  final int? previous;

  @override
  bool operator ==(Object other) =>
      other is RecordEvent &&
      other.kind == kind &&
      other.name == name &&
      other.unit == unit &&
      other.value == value &&
      other.previous == previous;

  @override
  int get hashCode => Object.hash(kind, name, unit, value, previous);

  @override
  String toString() => 'RecordEvent($kind, $name, $value, prev: $previous)';
}

List<RecordEvent> recordEvents(
  Map<String, ExerciseRecord> before,
  Map<String, ExerciseRecord> after,
) {
  final events = <RecordEvent>[];
  after.forEach((key, a) {
    final b = before[key];
    if (b == null) {
      events.add(
        RecordEvent(
          kind: RecordEventKind.firstClear,
          name: a.name,
          unit: a.unit,
          value: a.bestValue,
        ),
      );
    } else if (a.bestValue > b.bestValue) {
      events.add(
        RecordEvent(
          kind: RecordEventKind.newRecord,
          name: a.name,
          unit: a.unit,
          value: a.bestValue,
          previous: b.bestValue,
        ),
      );
    }
  });
  return events;
}

bool _intsEq(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Display name of a logged exercise: the AI-given name, else the library's.
String exerciseName(ExerciseSet s, ExerciseLibrary lib) =>
    s.name ?? lib.tryById(s.exerciseId)?.name ?? s.exerciseId;
