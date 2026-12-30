import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final pageNow = DateTime(2026, 12, 28, 13);
const pageToday = LocalDate(2026, 12, 28);
const pageProfile = BodyProfile(heightCm: 172.7, age: 25, sex: Sex.male);

ExerciseLibrary loadLibrary() =>
    ExerciseLibrary.fromJson(File('assets/exercises.json').readAsStringSync());

/// Health with the given days; [access] false means not connected.
class PageHealth extends NoHealthSource {
  PageHealth(this.days, {this.access = true, this.supported = true});
  final Map<LocalDate, HealthDay> days;
  bool access;
  @override
  final bool supported;
  final reads = <LocalDate>[];
  @override
  Future<bool> hasAccess() async => access;
  @override
  Future<bool> requestAccess() async => access = true;
  @override
  Future<HealthDay?> day(LocalDate d) async {
    reads.add(d);
    return access ? days[d] : null;
  }
}

/// A Player with a profile and weight, on a normal training day.
PlayerState pagePlayer() =>
    PlayerState.initial(DateTime(2026, 11, 1, 12)).copyWith(
      lastClosedDate: pageToday.addDays(-1),
      profile: pageProfile,
      bodyChecks: const [
        BodyCheck(date: pageToday, waistCm: 94, weightKg: 70.5),
      ],
      assessments: [
        AssessmentResult(
          date: pageToday.addDays(-1),
          pushUps: 10,
          gobletSquats: 10,
          burpees3min: 10,
          sen: 0,
          rankAfter: Rank.e,
          passed: true,
        ),
      ],
    );

/// Pumps [page] over a full app; returns its repository.
Future<MemoryRepository> pumpPage(
  WidgetTester tester,
  Widget page, {
  required ExerciseLibrary lib,
  PlayerState? player,
  DayRecord? day,
  List<DayRecord> past = const [],
  HealthSource? health,
  SystemBrain brain = const NoopSystemBrain(),
  MemoryRepository? repository,
  Size size = const Size(400, 1600),
  double textScale = 1,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final repo = repository ?? MemoryRepository();
  repo.player = player ?? pagePlayer();
  for (final d in [...past, ?day]) {
    repo.days[d.date] = d;
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(pageNow)),
        repositoryProvider.overrideWithValue(repo),
        accountLabelProvider.overrideWithValue(null),
        libraryProvider.overrideWith((ref) async => lib),
        systemBrainProvider.overrideWithValue(brain),
        healthSourceProvider.overrideWithValue(
          health ?? const NoHealthSource(),
        ),
      ],
      child: MaterialApp(theme: ariseTheme(useGoogleFonts: false), home: page),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return repo;
}

Future<void> tapOn(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}
