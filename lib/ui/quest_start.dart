import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/quest_runner_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum QuestAction { start, resume, none }

/// What the main quest's button does now.
class QuestStart {
  const QuestStart(this.action, this.label, {this.kind, this.reason});
  final QuestAction action;
  final String label;

  /// What to start.
  final QuestKind? kind;

  /// Why nothing can start.
  final String? reason;
}

/// Home and Training offer the same thing at the same time.
/// [asking] while new orders are being fetched.
QuestStart questStart(GameView v, {bool asking = false}) {
  final day = v.today;
  final active = v.activeQuest;
  final resumes = active != null && active.kind != QuestKind.penalty;
  final label = !resumes
      ? SystemCopy.begin
      : day.quest?.sets.any((s) => s.done) ?? false
      ? SystemCopy.resumeQuest
      : SystemCopy.continueQuest;
  QuestStart none(String reason) =>
      QuestStart(QuestAction.none, label, reason: reason);

  if (day.outcome == DayOutcome.excused) return none(SystemCopy.restDayBody);
  if (v.player.todayStatus == TodayStatus.penaltyZone && !day.penaltyCleared) {
    return none(SystemCopy.startAfterPenalty);
  }
  if (day.outcome != null) return none(SystemCopy.questCleared.body);
  if (day.walk?.done == false) return none(SystemCopy.startWalkChosen);
  if (asking) return none(SystemCopy.askingSystem);
  if (resumes) return QuestStart(QuestAction.resume, label);
  if (v.awaitingSystem) return none(SystemCopy.awaitingSystem);
  return QuestStart(
    QuestAction.start,
    label,
    kind: day.quest?.kind == QuestKind.assessment
        ? QuestKind.assessment
        : v.player.todayStatus == TodayStatus.returnOfHunter
        ? QuestKind.returnOfHunter
        : QuestKind.normal,
  );
}

/// One start or runner at a time, whichever page it was tapped on. True while
/// the System is asked for new orders, so the buttons can say so.
class QuestGuard extends Notifier<bool> {
  bool _busy = false;

  @override
  bool build() => false;

  Future<void> run(
    Future<void> Function() action, {
    bool asking = false,
  }) async {
    if (_busy) return;
    _busy = true;
    if (asking) state = true;
    try {
      await action();
    } finally {
      _busy = false;
      if (asking && ref.mounted) state = false;
    }
  }
}

final questGuardProvider = NotifierProvider<QuestGuard, bool>(QuestGuard.new);

/// Runs [ask] for new orders; false from it means the System was silent.
Future<void> askNewOrders(
  BuildContext context,
  WidgetRef ref,
  Future<bool> Function() ask,
) => ref.read(questGuardProvider.notifier).run(asking: true, () async {
  // Taken now: the Player may leave the page while the System thinks.
  final messenger = ScaffoldMessenger.maybeOf(context);
  String? problem;
  try {
    if (!await ask()) problem = SystemCopy.rerollSilent;
  } catch (e) {
    debugPrint('New orders failed: $e');
    problem = SystemCopy.errorMessage(e);
  }
  if (problem != null && (messenger?.mounted ?? false)) {
    messenger!.showSnackBar(SnackBar(content: Text(problem)));
  }
});

/// Starts or resumes [s] and opens the runner.
Future<void> runQuest(BuildContext context, WidgetRef ref, QuestStart s) async {
  if (s.action == QuestAction.none) return;
  final kind = s.kind;
  await openQuest(
    context,
    ref,
    kind == null
        ? null
        : () => ref.read(gameControllerProvider.notifier).startQuest(kind),
  );
}

/// Opens the runner, after [start] when given and only if it worked. Taps
/// while one is starting or open are ignored.
Future<void> openQuest(
  BuildContext context,
  WidgetRef ref, [
  Future<void> Function()? start,
]) => ref.read(questGuardProvider.notifier).run(() async {
  if (start != null && !await runAction(context, start)) return;
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => const QuestRunnerScreen(),
    ),
  );
  if (context.mounted) await presentEvents(context, ref);
});
