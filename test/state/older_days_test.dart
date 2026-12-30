import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/state/older_days.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo extends MemoryRepository {
  bool fail = false;
  @override
  Future<Map<LocalDate, DayRecord>> loadDays({required LocalDate from}) async {
    if (fail) throw Exception('offline');
    return super.loadDays(from: from);
  }
}

void main() {
  final now = DateTime(2026, 12, 29, 10);
  final today = gameDay(now);
  final old = today.addDays(-100);

  test('every saved day, with the loaded ones on top', () async {
    final repo = _Repo()
      ..player = PlayerState.initial(
        now.subtract(const Duration(days: 120)),
      ).copyWith(lastClosedDate: today.addDays(-1))
      ..days[old] = DayRecord(date: old, timeZone: 'IST');
    final c = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now)),
        repositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith(
          (ref) async => ExerciseLibrary.fromJson(
            File('assets/exercises.json').readAsStringSync(),
          ),
        ),
      ],
    );
    addTearDown(c.dispose);
    final v = await c.read(gameControllerProvider.future);
    expect(v.days.containsKey(old), isFalse);
    final sub = c.listen(savedDaysProvider, (_, _) {});
    final read = await c.read(savedDaysProvider.future);
    expect(read.complete, isTrue);
    expect(read.days.containsKey(old), isTrue);

    final stale = {
      ...read.days,
      today: DayRecord(date: today, timeZone: 'old'),
    };
    final all = allDays(v, stale);
    expect(all.containsKey(old), isTrue);
    expect(all[today], v.today);
    expect(allDays(v, null)[today], v.today);

    repo.fail = true;
    c.invalidate(savedDaysProvider);
    await expectLater(c.read(savedDaysProvider.future), throwsException);
    repo.fail = false;
    c.invalidate(savedDaysProvider);
    expect((await c.read(savedDaysProvider.future)).days, contains(old));
    sub.close();
  });
}
