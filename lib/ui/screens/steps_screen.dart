import 'package:arise/domain/chat.dart';
import 'package:arise/domain/burn.dart';
import 'package:arise/domain/step_history.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/health_range.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/health_connect.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/day_bars.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _gap = SizedBox(height: AriseSpace.lg);

/// Steps, distance and burned calories from Apple Health.
class StepsScreen extends ConsumerWidget {
  const StepsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    final access = ref.watch(healthAccessProvider).value;
    final health = v?.todayHealth;
    return FeaturePage(
      title: SystemCopy.stepsPage,
      ask: ChatPage.steps,
      child: v == null || access == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                await ref.read(gameControllerProvider.notifier).refresh();
                ref.invalidate(healthRangeProvider);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AriseSpace.lg),
                children: [
                  if (!access)
                    const _Connect()
                  else ...[
                    if (health == null)
                      const Text(SystemCopy.stepsNoData)
                    else ...[
                      _Today(view: v, health: health),
                      _gap,
                      _Calories(view: v, health: health),
                    ],
                    _gap,
                    _History(view: v),
                  ],
                ],
              ),
            ),
    );
  }
}

class _Connect extends ConsumerWidget {
  const _Connect();

  @override
  Widget build(BuildContext context, WidgetRef ref) => SystemPanel(
    title: SystemCopy.healthPanel,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(SystemCopy.healthBody),
        _gap,
        FilledButton(
          onPressed: () => connectHealth(context, ref),
          child: const Text(SystemCopy.healthConnect),
        ),
      ],
    ),
  );
}

class _Today extends StatelessWidget {
  const _Today({required this.view, required this.health});
  final GameView view;
  final HealthDay health;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final goal = stepGoal(view.today);
    final m = view.today.movement;
    final left = goal - health.steps;
    return SystemPanel(
      title: SystemCopy.stepsToday,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            left > 0 ? SystemCopy.stepsLeft(left) : SystemCopy.stepsDone,
            style: t.headlineSmall,
          ),
          const SizedBox(height: AriseSpace.sm),
          LinearProgressIndicator(
            value: (health.steps / goal).clamp(0.0, 1.0),
            minHeight: 8,
          ),
          const SizedBox(height: AriseSpace.sm),
          Text(
            SystemCopy.movementProgress(health.steps, goal),
            style: t.bodyLarge,
          ),
          if (m != null && m.steps == null && m.minutes != null) ...[
            const Divider(height: AriseSpace.xl),
            Text(m.label, style: t.bodyLarge),
            Text(
              SystemCopy.movementMinutes(health.workoutMinutes, m.minutes!),
              style: muted,
            ),
          ],
          if (view.today.movementDone)
            Text(SystemCopy.movementDone, style: muted),
          const Divider(height: AriseSpace.xl),
          _Fact(
            SystemCopy.distance,
            health.distanceKm > 0
                ? '${health.distanceKm.toStringAsFixed(1)} km'
                : SystemCopy.notRecorded,
          ),
          for (final w in health.workouts)
            _Fact(
              SystemCopy.workout,
              '${w.type.replaceAll('_', ' ')}, ${w.minutes} min',
            ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AriseSpace.xs),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: AriseSpace.md,
        children: [
          Text(
            label,
            style: t.bodyLarge?.copyWith(color: AriseColors.textSecondary),
          ),
          Text(value, style: t.bodyLarge),
        ],
      ),
    );
  }
}

class _Calories extends StatelessWidget {
  const _Calories({required this.view, required this.health});
  final GameView view;
  final HealthDay health;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final weight = latestWeightKg(view.player.bodyChecks);
    return SystemPanel(
      title: SystemCopy.stepsCalories,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            health.activeKcal > 0
                ? SystemCopy.kcalPlain(health.activeKcal)
                : SystemCopy.notRecorded,
            style: t.headlineSmall,
          ),
          Text(SystemCopy.stepsAppleNote, style: muted),
          if (weight != null && health.steps > 0) ...[
            const SizedBox(height: AriseSpace.md),
            Text(
              SystemCopy.stepsEstimate(
                stepKcal(health.steps, weight),
                inApple: health.activeKcal > 0,
              ),
              style: t.bodyLarge,
            ),
          ],
        ],
      ),
    );
  }
}

class _History extends ConsumerStatefulWidget {
  const _History({required this.view});
  final GameView view;

  @override
  ConsumerState<_History> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<_History> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final today = widget.view.today.date;
    final first = today.addDays(1 - _days);
    final past = ref.watch(healthRangeProvider((first, today.addDays(-1))));
    final read = past.value;
    final s = stepSummary(read ?? const {});
    final now = widget.view.todayHealth?.steps ?? 0;
    int? known(int? steps) => steps == null || steps == 0 ? null : steps;
    return SystemPanel(
      title: SystemCopy.historyPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RangePicker(days: _days, onChanged: (d) => setState(() => _days = d)),
          _gap,
          if (read == null)
            const Center(child: CircularProgressIndicator())
          else ...[
            DayBars(
              unit: SystemCopy.stepsUnit,
              semanticsLabel: s.avgSteps == null
                  ? SystemCopy.stepsNoHistory
                  : SystemCopy.stepsAverage(s.avgSteps!),
              days: [
                for (var d = first; d != today; d = d.addDays(1))
                  DayBar(
                    d,
                    known(read[d]?.steps),
                    widget.view.days[d]?.movement?.steps ?? defaultStepGoal,
                  ),
                DayBar(today, known(now), stepGoal(widget.view.today)),
              ],
            ),
            _gap,
            if (s.avgSteps == null)
              const Text(SystemCopy.stepsNoHistory)
            else ...[
              Text(SystemCopy.stepsAverage(s.avgSteps!), style: t.bodyLarge),
              if (s.avgActiveKcal != null)
                Text(
                  SystemCopy.activeAverage(s.avgActiveKcal!),
                  style: t.bodyLarge,
                ),
              Text(
                SystemCopy.stepsBest(s.best!.date, s.best!.steps),
                style: t.bodyLarge,
              ),
              Text(
                SystemCopy.averageNote,
                style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
