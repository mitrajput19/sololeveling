import 'dart:convert';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/records.dart';
import 'package:flutter_test/flutter_test.dart';

String _name(ExerciseSet s) => s.name ?? s.exerciseId;

ExerciseSet _reps(String name, int? logged) =>
    ExerciseSet(exerciseId: 'x', name: name, loggedReps: logged);

ExerciseSet _secs(String name, int? logged) =>
    ExerciseSet(exerciseId: 'x', name: name, loggedSeconds: logged);

QuestPlan _quest(List<ExerciseSet> sets) => QuestPlan(
  kind: QuestKind.normal,
  focus: Focus.push,
  sets: sets,
  estimatedMinutes: 20,
);

const _d1 = LocalDate(2026, 12, 1);
LocalDate _day(int n) => _d1.addDays(n);

Map<String, ExerciseRecord> _pushDays(List<int> values) {
  var r = <String, ExerciseRecord>{};
  for (var i = 0; i < values.length; i++) {
    r = applyQuest(r, _quest([_reps('Push-ups', values[i])]), _day(i), _name);
  }
  return r;
}

void main() {
  test('key merges naming variants', () {
    expect(exerciseKey('Push-ups'), exerciseKey('Push-Up'));
    expect(exerciseKey('Goblet Squat (25 lb)'), 'goblet-squat-25-lb');
    expect(
      exerciseKey('Goblet Squat (25 lb)'),
      isNot(exerciseKey('Goblet Squat (5 kg)')),
    );
    expect(exerciseKey('Press'), 'press');
  });

  test('session value is best logged set; unlogged sets ignored', () {
    final r = applyQuest(
      {},
      _quest([
        _reps('Push-ups', 12),
        _reps('Push-ups', 15),
        _reps('Push-ups', null),
      ]),
      _d1,
      _name,
    );
    final rec = r[exerciseKey('Push-ups')]!;
    expect(rec.name, 'Push-ups');
    expect(rec.unit, RecordUnit.reps);
    expect(rec.firstValue, 15);
    expect(rec.lastValue, 15);
    expect(rec.bestValue, 15);
    expect(rec.sessions, 1);
    expect(rec.recent.single.values, [12, 15]);
    expect(rec.recent.single.date, _d1);
  });

  test('quest with no logged sets changes nothing', () {
    final r = applyQuest({}, _quest([_reps('Push-ups', null)]), _d1, _name);
    expect(r, isEmpty);
  });

  test('first, last, best and sessions update across days', () {
    final rec = _pushDays([12, 18, 16])['push-up']!;
    expect(rec.firstValue, 12);
    expect(rec.firstDate, _day(0));
    expect(rec.lastValue, 16);
    expect(rec.lastDate, _day(2));
    expect(rec.bestValue, 18);
    expect(rec.bestDate, _day(1));
    expect(rec.sessions, 3);
  });

  test('recent keeps last 5 sessions', () {
    final rec = _pushDays([1, 2, 3, 4, 5, 6, 7])['push-up']!;
    expect(rec.sessions, 7);
    expect(rec.recent.length, 5);
    expect([for (final s in rec.recent) s.best], [3, 4, 5, 6, 7]);
    expect(rec.recent.last.date, _day(6));
  });

  test('seconds sets record in seconds unit', () {
    final r = applyQuest(
      {},
      _quest([_secs('Plank', 30), _secs('Plank', 45)]),
      _d1,
      _name,
    );
    final rec = r['plank']!;
    expect(rec.unit, RecordUnit.seconds);
    expect(rec.bestValue, 45);
    expect(rec.recent.single.values, [30, 45]);
  });

  test('same day applied twice merges into one session', () {
    var r = applyQuest({}, _quest([_reps('Push-ups', 10)]), _d1, _name);
    r = applyQuest(r, _quest([_reps('Push-ups', 14)]), _d1, _name);
    final rec = r['push-up']!;
    expect(rec.sessions, 1);
    expect(rec.recent.single.values, [10, 14]);
    expect(rec.lastValue, 14);
    expect(rec.bestValue, 14);
  });

  test('applyQuest does not mutate the input map', () {
    final before = _pushDays([12]);
    final copy = Map.of(before);
    applyQuest(before, _quest([_reps('Push-ups', 20)]), _day(5), _name);
    expect(before, copy);
    expect(before['push-up']!.bestValue, 12);
  });

  test('events: first clear and new record with previous', () {
    final before = _pushDays([16]);
    final after = applyQuest(
      before,
      _quest([_reps('Push-ups', 18), _reps('Burpees', 10)]),
      _day(1),
      _name,
    );
    expect(recordEvents(before, after), [
      const RecordEvent(
        kind: RecordEventKind.newRecord,
        name: 'Push-ups',
        unit: RecordUnit.reps,
        value: 18,
        previous: 16,
      ),
      const RecordEvent(
        kind: RecordEventKind.firstClear,
        name: 'Burpees',
        unit: RecordUnit.reps,
        value: 10,
      ),
    ]);
  });

  test('equal to best is not a new record', () {
    final before = _pushDays([16]);
    final after = applyQuest(
      before,
      _quest([_reps('Push-ups', 16)]),
      _day(1),
      _name,
    );
    expect(recordEvents(before, after), isEmpty);
  });

  test('rebuildRecords equals applying days in order', () {
    final q1 = _quest([_reps('Push-ups', 12)]);
    final q2 = _quest([_reps('Push-ups', 18), _reps('Burpees', 8)]);
    final pen = _quest([_reps('Push-ups', 20)]);
    final days = {
      _day(1): DayRecord(date: _day(1), timeZone: 'UTC', quest: q2),
      _day(0): DayRecord(date: _day(0), timeZone: 'UTC', quest: q1),
      _day(2): DayRecord(
        date: _day(2),
        timeZone: 'UTC',
        penaltyQuest: pen,
      ),
    };
    var expected = applyQuest({}, q1, _day(0), _name);
    expected = applyQuest(expected, q2, _day(1), _name);
    expected = applyQuest(expected, pen, _day(2), _name);
    final rebuilt = rebuildRecords(days, _name);
    expect(rebuilt, expected);
    expect(rebuilt['push-up']!.bestValue, 20);
    expect(rebuilt['push-up']!.sessions, 3);
  });

  test('json round trip', () {
    final r = _pushDays([12, 18, 16]);
    final rec = r['push-up']!;
    final decoded = ExerciseRecord.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(rec.toJson())) as Map),
    );
    expect(decoded, rec);
    expect(decoded.hashCode, rec.hashCode);
    expect(decoded.recent.length, 3);
  });
}
