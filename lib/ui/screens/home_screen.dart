import 'package:arise/domain/wellness.dart';
import 'package:arise/domain/burn.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/day_paths.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/appeal_screen.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/home_tiles.dart';
import 'package:arise/ui/screens/quest_runner_screen.dart';
import 'package:arise/ui/screens/status_window.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:arise/ui/widgets/system_message.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final async = ref.watch(gameControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, st) {
            debugPrint('Home load failed: $e\n$st');
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AriseSpace.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(SystemCopy.loadFailed, textAlign: TextAlign.center),
                    const SizedBox(height: AriseSpace.md),
                    SelectableText(
                      '$e',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: AriseSpace.lg),
                    OutlinedButton(
                      onPressed: () => ref.invalidate(gameControllerProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (v) => RefreshIndicator(
            onRefresh: () =>
                ref.read(gameControllerProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.all(AriseSpace.lg),
              children: [
                StatusWindow(player: v.player),
                const SizedBox(height: AriseSpace.lg),
                _Chips(view: v),
                const SizedBox(height: AriseSpace.lg),
                ..._questCards(context, ref, v),
                if ((v.today.outcome == null &&
                        v.activeQuest?.kind != QuestKind.penalty) ||
                    v.today.outcome == DayOutcome.excused) ...[
                  const SizedBox(height: AriseSpace.sm),
                  TextButton(
                    onPressed: () => openPage(context, const AppealScreen()),
                    child: const Text(SystemCopy.appealPage),
                  ),
                ],
                const SizedBox(height: AriseSpace.lg),
                HomeTiles(view: v),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _questCards(BuildContext context, WidgetRef ref, GameView v) {
    final ctl = ref.read(gameControllerProvider.notifier);
    final p = v.player;
    final today = v.today;
    final now = ref.read(clockProvider).now();
    final inPenalty =
        p.todayStatus == TodayStatus.penaltyZone &&
        !today.penaltyCleared &&
        today.outcome != DayOutcome.excused;
    final cleared = today.outcome != null;
    final excused = today.outcome == DayOutcome.excused;
    final active = v.activeQuest;
    final blocked = inPenalty || cleared;

    Future<void> start(Future<void> Function() action) async {
      // Ignore taps while a start (or the runner it opens) is in flight.
      if (_inFlight) return;
      _inFlight = true;
      try {
        final ok = await runAction(context, action);
        if (ok && context.mounted) await _pushRunner(context, ref);
      } finally {
        _inFlight = false;
      }
    }

    final cards = <Widget>[];
    const gap = SizedBox(height: AriseSpace.lg);

    if (inPenalty) {
      final penaltyActive = active != null && active.kind == QuestKind.penalty;
      cards.addAll([
        SystemPanel(
          title: SystemCopy.penaltyZoneLabel,
          accent: AriseColors.danger,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SystemMessage(
                cleared ? SystemCopy.penaltyStillOwed : SystemCopy.penalty.body,
              ),
              const SizedBox(height: AriseSpace.lg),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AriseColors.danger,
                  foregroundColor: AriseColors.onDanger,
                ),
                onPressed: () => penaltyActive
                    ? openRunner(context, ref)
                    : start(() => ctl.startQuest(QuestKind.penalty)),
                child: Text(
                  penaltyActive
                      ? SystemCopy.continueQuest
                      : SystemCopy.beginPenalty,
                ),
              ),
            ],
          ),
        ),
        gap,
      ]);
    }

    final weak = p.assessments.isEmpty
        ? null
        : weakestLink(
            p.assessments.reduce(
              (a, b) => b.date.compareTo(a.date) >= 0 ? b : a,
            ),
            p.rank,
          );
    final isReturn = p.todayStatus == TodayStatus.returnOfHunter;
    final isAssessment = today.quest?.kind == QuestKind.assessment;
    final emergencyWindow = now.hour >= 22 || now.hour < 1;
    final mainActive = active != null && active.kind != QuestKind.penalty;
    final quest = today.quest;
    final partial = quest != null && !cleared && quest.sets.any((s) => s.done);
    final showMorning =
        quest != null &&
        !cleared &&
        !isAssessment &&
        !inPenalty &&
        !partial &&
        now.hour >= 6 &&
        now.hour < 12;
    final tiredOpen =
        quest != null &&
        !cleared &&
        !isAssessment &&
        !inPenalty &&
        tiredWindowOpen(now) &&
        (today.path == null || today.path == DayPath.full) &&
        quest.kind != QuestKind.fatigued;
    final tiredLeft = reducedAvailable(v.days, today.date);
    final tiredAgain = reducedAvailableAgain(v.days, today.date);
    final walk = today.walk;
    final walkPending = walk != null && !walk.done && !cleared;
    final walkOpen =
        quest != null &&
        !cleared &&
        !isAssessment &&
        !inPenalty &&
        walkWindowOpen(now) &&
        (today.path == null || today.path == DayPath.full);
    final tomorrow = today.date.addDays(1);
    final heavySet = p.heavyDayFor == tomorrow;
    final heavyOpen =
        planAheadWindowOpen(now) &&
        !heavySet &&
        heavyPlansInLast7(p.heavyPlans, tomorrow) < maxHeavyPerWeek;
    cards.add(
      SystemPanel(
        title: excused
            ? SystemCopy.restDayTitle
            : cleared
            ? SystemCopy.questCleared.title
            : isAssessment
            ? SystemCopy.assessmentTitle
            : isReturn
            ? SystemCopy.returnLabel
            : SystemCopy.dailyQuestTitle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              excused
                  ? SystemCopy.restDayBody
                  : cleared
                  ? today.directive?.verdict ?? SystemCopy.questCleared.body
                  : today.directive?.brief ??
                        (isAssessment
                            ? SystemCopy.assessmentBody
                            : isReturn
                            ? SystemCopy.playerReturned.body
                            : SystemCopy.eveningReminder.body),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (!cleared && weak != null) ...[
              const SizedBox(height: AriseSpace.sm),
              Text(
                SystemCopy.weakestLinkLine(weak.test),
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: AriseColors.gold),
              ),
            ],
            if (!cleared && today.quest != null) ...[
              const SizedBox(height: AriseSpace.sm),
              Text(
                partial
                    ? SystemCopy.progressLine(
                        percentDone(today.quest!),
                        minutesLeft(today.quest!),
                      )
                    : SystemCopy.questSummary(
                        today.quest!.sets.length,
                        today.quest!.estimatedMinutes,
                      ),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              if (!v.awaitingSystem)
                _ExerciseList(
                  quest: today.quest!,
                  weightKg: latestWeightKg(p.bodyChecks),
                ),
            ],
            if (showMorning) ...[
              const SizedBox(height: AriseSpace.sm),
              Text(
                SystemCopy.morningBlock(morningBlockMinutesOf(today.quest!)),
                key: const ValueKey('morning-block'),
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(color: AriseColors.gold),
              ),
              Text(
                SystemCopy.morningBlockHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (walkPending) ...[
              const SizedBox(height: AriseSpace.lg),
              Text(
                SystemCopy.walkInProgress(
                  walk.targetSteps ?? defaultWalkSteps,
                  walk.targetMinutes ?? defaultWalkMinutes,
                ),
                key: const ValueKey('walk-progress'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AriseSpace.sm),
              OutlinedButton(
                key: const ValueKey('walk-done'),
                onPressed: () => _askWalkMinutes(context, ctl),
                child: const Text(SystemCopy.walkDoneButton),
              ),
            ] else if (!cleared) ...[
              const SizedBox(height: AriseSpace.lg),
              if (mainActive)
                FilledButton(
                  onPressed: inPenalty ? null : () => openRunner(context, ref),
                  child: Text(
                    partial ? SystemCopy.resumeQuest : SystemCopy.continueQuest,
                  ),
                )
              else ...[
                if (v.awaitingSystem && !blocked) ...[
                  const SystemMessage(SystemCopy.awaitingSystem),
                  const SizedBox(height: AriseSpace.sm),
                  OutlinedButton(
                    onPressed: () => runAction(context, ctl.retrySystem),
                    child: const Text(SystemCopy.retrySystem),
                  ),
                  const SizedBox(height: AriseSpace.sm),
                ],
                FilledButton(
                  onPressed: blocked || v.awaitingSystem
                      ? null
                      : () => start(
                          () => ctl.startQuest(
                            isAssessment
                                ? QuestKind.assessment
                                : isReturn
                                ? QuestKind.returnOfHunter
                                : QuestKind.normal,
                          ),
                        ),
                  child: const Text(SystemCopy.begin),
                ),
                if (!isAssessment) ...[
                  const SizedBox(height: AriseSpace.sm),
                  OutlinedButton(
                    onPressed: blocked
                        ? null
                        : () => start(() => ctl.startQuest(QuestKind.fatigued)),
                    child: const Text(SystemCopy.fatigued),
                  ),
                  if (emergencyWindow) ...[
                    const SizedBox(height: AriseSpace.sm),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AriseColors.gold),
                      ),
                      onPressed: blocked
                          ? null
                          : () => start(
                              () => ctl.startQuest(QuestKind.emergency),
                            ),
                      child: const Text(SystemCopy.emergencyButton),
                    ),
                  ],
                ],
              ],
              if (!inPenalty &&
                  !v.awaitingSystem &&
                  GameController.canReroll(
                    v,
                    now,
                    enabled: ref.read(systemBrainProvider).enabled,
                  )) ...[
                const SizedBox(height: AriseSpace.sm),
                OutlinedButton(
                  key: const ValueKey('reroll'),
                  onPressed: () => _askAgain(context, ctl),
                  child: Text(
                    '${SystemCopy.rerollButton} '
                    '(${GameController.maxRerolls - today.rerolls} left)',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
              if (tiredOpen) ..._tiredButton(ctl, tiredLeft, tiredAgain, start),
              if (walkOpen) ...[
                const SizedBox(height: AriseSpace.sm),
                OutlinedButton(
                  key: const ValueKey('walk'),
                  onPressed: tiredLeft
                      ? () => runAction(context, ctl.chooseWalk)
                      : null,
                  child: Text(
                    tiredLeft || tiredAgain == null
                        ? SystemCopy.walkButton
                        : SystemCopy.walkAgain(tiredAgain.toKey()),
                  ),
                ),
              ],
            ],
            if (heavySet) ...[
              const SizedBox(height: AriseSpace.sm),
              Text(
                SystemCopy.heavySet,
                key: const ValueKey('heavy-set'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ] else if (heavyOpen) ...[
              const SizedBox(height: AriseSpace.sm),
              TextButton(
                key: const ValueKey('heavy'),
                onPressed: () => runAction(context, ctl.planHeavyDay),
                child: const Text(SystemCopy.heavyButton),
              ),
            ],
          ],
        ),
      ),
    );

    return cards;
  }

  Future<void> _askAgain(BuildContext context, GameController ctl) async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      var fresh = false;
      final ok = await runAction(context, () async {
        fresh = await ctl.rerollQuest();
      });
      if (ok && !fresh && context.mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text(SystemCopy.rerollSilent)));
      }
    } finally {
      _inFlight = false;
    }
  }

  List<Widget> _tiredButton(
    GameController ctl,
    bool available,
    LocalDate? again,
    Future<void> Function(Future<void> Function()) start,
  ) => [
    const SizedBox(height: AriseSpace.sm),
    OutlinedButton(
      key: const ValueKey('tired'),
      onPressed: available
          ? () => start(() async {
              await ctl.useTired();
              await ctl.startQuest(QuestKind.fatigued);
            })
          : null,
      child: Text(
        available || again == null
            ? SystemCopy.tiredButton
            : SystemCopy.tiredAgain(again.toKey()),
      ),
    ),
  ];

  Future<void> _askWalkMinutes(BuildContext context, GameController ctl) async {
    final field = TextEditingController();
    final minutes = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: TextField(
          key: const ValueKey('walk-minutes'),
          controller: field,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: SystemCopy.walkMinutesLabel,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(field.text)),
            child: const Text(SystemCopy.walkConfirm),
          ),
        ],
      ),
    );
    field.dispose();
    if (minutes == null || !context.mounted) return;
    await runAction(context, () => ctl.logWalkMinutes(minutes));
  }

  /// True while a quest start or runner route is in progress (double-tap guard).
  bool _inFlight = false;

  Future<void> openRunner(BuildContext context, WidgetRef ref) async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      await _pushRunner(context, ref);
    } finally {
      _inFlight = false;
    }
  }

  Future<void> _pushRunner(BuildContext context, WidgetRef ref) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const QuestRunnerScreen(),
      ),
    );
    if (context.mounted) await presentEvents(context, ref);
  }
}

class _Chips extends ConsumerWidget {
  const _Chips({required this.view});

  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctl = ref.read(gameControllerProvider.notifier);
    final now = ref.read(clockProvider).now();
    final restWindow = (now.hour == 23 && now.minute >= 30) || now.hour < 1;
    final chips = <Widget>[
      if (restWindow && !view.today.restCheckIn)
        ActionChip(
          avatar: const Icon(Icons.bedtime_outlined, size: 18),
          label: const Text(SystemCopy.restChip),
          onPressed: () async {
            if (await runAction(context, ctl.restCheckIn) && context.mounted) {
              await presentEvents(context, ref);
            }
          },
        ),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: AriseSpace.sm,
      runSpacing: AriseSpace.sm,
      children: chips,
    );
  }
}

/// Today's exercises with the calories each one burns.
class _ExerciseList extends ConsumerWidget {
  const _ExerciseList({required this.quest, required this.weightKg});
  final QuestPlan quest;
  final double? weightKg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider).value;
    if (lib == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final burns = exerciseBurns(
      quest,
      (s) => lib.describe(s).name,
      weightKg: weightKg,
    );
    return Column(
      children: [
        for (final b in burns)
          Padding(
            padding: const EdgeInsets.only(top: AriseSpace.xs),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    SystemCopy.exerciseSets(b.name, b.sets),
                    style: t.bodyMedium,
                  ),
                ),
                const SizedBox(width: AriseSpace.sm),
                Text(
                  SystemCopy.kcal(b.kcal),
                  style: t.bodyMedium?.copyWith(
                    color: AriseColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
