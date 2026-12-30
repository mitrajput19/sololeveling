import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/ui/screens/appeal_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

class _AppealBrain extends NoopSystemBrain {
  _AppealBrain(this.outcome);
  final AppealOutcome outcome;
  @override
  bool get enabled => true;
  @override
  Future<AppealReply?> appeal(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async => AppealReply(outcome: outcome, reply: 'Rest today.');
}

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('appeal: a reply, then one follow-up', (tester) async {
    await pumpPage(
      tester,
      const AppealScreen(),
      lib: lib,
      brain: _AppealBrain(AppealOutcome.denied),
    );
    await tester.enterText(find.byType(TextField), 'Busy.');
    await tapOn(tester, find.text(SystemCopy.appealSend));
    expect(find.text('Rest today.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Very busy.');
    await tapOn(tester, find.text(SystemCopy.appealFollowUpButton));
    expect(find.text('Very busy.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('appeal: the ruling stays after an excused day', (tester) async {
    final repo = await pumpPage(
      tester,
      const AppealScreen(),
      lib: lib,
      brain: _AppealBrain(AppealOutcome.excused),
    );
    await tester.enterText(find.byType(TextField), 'Fever.');
    await tapOn(tester, find.text(SystemCopy.appealSend));
    expect(repo.days[pageToday]!.outcome, DayOutcome.excused);
    expect(find.text('Rest today.'), findsOneWidget);
  });
}
