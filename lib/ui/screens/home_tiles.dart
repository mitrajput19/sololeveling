import 'package:arise/core/local_date.dart';
import 'package:arise/domain/body_trend.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart' show isClearedOutcome;
import 'package:arise/domain/muscles.dart';
import 'package:arise/domain/step_history.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/health_range.dart';
import 'package:arise/state/older_days.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/state/settings.dart';
import 'package:arise/ui/screens/body/body_screen.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/food/food_screen.dart';
import 'package:arise/ui/screens/steps_screen.dart';
import 'package:arise/ui/screens/training/training_screen.dart';
import 'package:arise/ui/screens/water/water_screen.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Today in numbers; each tile opens its own page.
class HomeTiles extends ConsumerWidget {
  const HomeTiles({super.key, required this.view});
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tiles = [
      _food(),
      if (ref.watch(healthSourceProvider).supported)
        _steps(ref.watch(healthAccessProvider).value),
      _water(context, ref),
      _body(
        ref.watch(healthWeightsProvider(view.today.date)).value ?? const {},
      ),
    ];
    final perRow = MediaQuery.textScalerOf(context).scale(1) >= 1.6 ? 1 : 2;
    const gap = SizedBox.square(dimension: AriseSpace.md);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _training(ref.watch(libraryProvider).value),
        for (var i = 0; i < tiles.length; i += perRow) ...[
          gap,
          if (perRow == 1 || i + 1 == tiles.length)
            tiles[i]
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: tiles[i]),
                  gap,
                  Expanded(child: tiles[i + 1]),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _training(ExerciseLibrary? lib) {
    final week = lib == null
        ? null
        : muscleWeek(allDays(view), view.today.date, view.player.rank, lib);
    return _Tile(
      key: const Key('tile-training'),
      icon: Icons.fitness_center,
      label: SystemCopy.trainingPage,
      value: week == null
          ? SystemCopy.tileNoValue
          : SystemCopy.tileMuscles(week),
      detail: week == null ? '' : SystemCopy.tileMusclesNote(week),
      page: const TrainingScreen(),
    );
  }

  Widget _food() {
    final day = view.today;
    final target = targetOn(view.player, day);
    final eaten = eatenKcal(day.meals);
    final suggestion = view.player.targetSuggestion;
    final note = suggestion != null && !suggestion.answered
        ? SystemCopy.tileTarget
        : day.extraQuest != null && !day.extraDeclined && !day.extraRewarded
        ? SystemCopy.tileExtra
        : null;
    return _Tile(
      key: const Key('tile-food'),
      icon: Icons.restaurant_outlined,
      label: SystemCopy.foodPage,
      value: target == null
          ? SystemCopy.number(eaten)
          : '${SystemCopy.number(eaten)} / ${SystemCopy.number(target)}',
      detail: note ?? SystemCopy.tileKcal,
      highlight: note != null,
      page: const FoodScreen(),
    );
  }

  /// [access] is null while it is being checked.
  Widget _steps(bool? access) {
    final steps = view.todayHealth?.steps;
    final left = stepGoal(view.today) - (steps ?? 0);
    return _Tile(
      key: const Key('tile-steps'),
      icon: Icons.directions_walk,
      label: SystemCopy.stepsPage,
      value: access == false
          ? SystemCopy.tileConnect
          : steps == null
          ? SystemCopy.tileNoValue
          : SystemCopy.number(steps),
      detail: access == false
          ? SystemCopy.tileHealth
          : steps == null
          ? SystemCopy.stepsUnit
          : left > 0
          ? SystemCopy.stepsLeft(left)
          : SystemCopy.stepsDone,
      page: const StepsScreen(),
    );
  }

  Widget _water(BuildContext context, WidgetRef ref) {
    final first =
        (ref.watch(waterContainersProvider).value ?? defaultWaterContainers)
            .first;
    final target = waterTargetMl(
      weightKg: latestWeightKg(view.player.bodyChecks),
      questCleared: isClearedOutcome(view.today.outcome),
    );
    final drunk = waterTotalMl(view.today.water);
    final behind = waterBehindMl(
      loggedMl: drunk,
      targetMl: target,
      at: ref.read(clockProvider).now(),
    );
    return _Tile(
      key: const Key('tile-water'),
      icon: Icons.water_drop_outlined,
      label: SystemCopy.waterPage,
      value: SystemCopy.waterOf(drunk, target),
      detail: drunk >= target
          ? SystemCopy.waterDone
          : behind != null && behind > 0
          ? SystemCopy.waterBehind(behind)
          : SystemCopy.waterToGo(target - drunk),
      page: const WaterScreen(),
      action: IconButton(
        tooltip: SystemCopy.waterAdd(first.name),
        color: AriseColors.accent,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        onPressed: () => runAction(
          context,
          () => ref.read(gameControllerProvider.notifier).addWater(first),
        ),
        icon: const Icon(Icons.add_circle_outline),
      ),
    );
  }

  Widget _body(Map<LocalDate, double> health) {
    final kgs = {
      for (final e in mergedWeights(view.player, health).entries)
        e.key: e.value.kg,
    };
    final average = averageOn(kgs, view.today.date);
    final weight = average ?? kgs.values.lastOrNull;
    final kg = weight == null ? null : SystemCopy.kilos(weight);
    final due = bodyCheckDue(view.player.bodyChecks, view.today.date);
    return _Tile(
      key: const Key('tile-body'),
      icon: Icons.monitor_weight_outlined,
      label: SystemCopy.bodyPage,
      value: due ? SystemCopy.tileCheckDue : kg!,
      detail: due
          ? kg ?? SystemCopy.tileNoWeight
          : average != null
          ? SystemCopy.tileAverage
          : SystemCopy.weightLabel,
      highlight: due,
      page: const BodyScreen(),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
    required this.page,
    this.highlight = false,
    this.action,
  });

  final IconData icon;
  final String label, value, detail;
  final Widget page;

  /// The detail asks for attention.
  final bool highlight;

  /// A button of its own on the tile.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(AriseRadius.sharp);
    void open() => openPage(context, page);
    final button = action;
    return Material(
      color: AriseColors.panelFill,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AriseColors.accentGlow),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Semantics(
            button: true,
            label: '$label: $value, $detail',
            onTap: open,
            excludeSemantics: true,
            child: InkWell(
              onTap: open,
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 104),
                padding: const EdgeInsets.all(AriseSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(right: button == null ? 0 : 40),
                      child: Row(
                        children: [
                          Icon(icon, size: 20, color: AriseColors.accent),
                          const SizedBox(width: AriseSpace.sm),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodyMedium?.copyWith(
                                color: AriseColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AriseSpace.sm),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value, style: t.titleLarge),
                    ),
                    Text(
                      detail,
                      style: t.bodyMedium?.copyWith(
                        color: highlight
                            ? AriseColors.gold
                            : AriseColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (button != null) Positioned(top: 0, right: 0, child: button),
        ],
      ),
    );
  }
}
