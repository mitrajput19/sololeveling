import 'package:arise/domain/burn.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/food/meal_dialog.dart';
import 'package:arise/ui/screens/food/profile_dialog.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Today's meals against the calorie target, and what to eat next.
class FuelCard extends ConsumerStatefulWidget {
  const FuelCard({super.key, required this.view});
  final GameView view;

  @override
  ConsumerState<FuelCard> createState() => _FuelCardState();
}

class _FuelCardState extends ConsumerState<FuelCard> {
  GameController get _ctl => ref.read(gameControllerProvider.notifier);

  Future<void> _write([Meal? meal]) async {
    final text = await showMealDialog(context, initial: meal?.text);
    if (text == null || !mounted) return;
    await runAction(
      context,
      () => meal == null ? _ctl.addMeal(text) : _ctl.editMeal(meal.id, text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final v = widget.view;
    final day = v.today;
    final weight = latestWeightKg(v.player.bodyChecks);
    final target = targetOn(v.player, day);
    final eaten = eatenKcal(day.meals);
    final burn = dayBurn(
      day,
      profile: v.player.profile,
      weightKg: weight,
      health: v.todayHealth,
    );
    return SystemPanel(
      title: SystemCopy.fuelTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(SystemCopy.fuelTotal(eaten, target), style: t.headlineSmall),
          const SizedBox(height: AriseSpace.xs),
          if (target != null) ...[
            LinearProgressIndicator(
              value: (eaten / target).clamp(0.0, 1.0),
              minHeight: 8,
              color: eaten > target ? AriseColors.gold : null,
            ),
            const SizedBox(height: AriseSpace.sm),
            Text(SystemCopy.fuelLeft(eaten, target), style: t.bodyLarge),
          ] else if (v.player.profile == null) ...[
            Text(SystemCopy.fuelNeedsProfile, style: muted),
            const SizedBox(height: AriseSpace.sm),
            OutlinedButton(
              onPressed: () => editProfile(context, ref),
              child: const Text(SystemCopy.profileButton),
            ),
          ] else
            Text(SystemCopy.fuelNeedsWeight, style: muted),
          Text(
            SystemCopy.fuelProtein(
              eatenProteinG(day.meals),
              weight == null ? null : proteinTargetG(weight),
            ),
            style: muted,
          ),
          if (burn != null)
            Text(
              SystemCopy.dayBurn(burn.total, burn.workout, burn.steps),
              style: muted,
            ),
          const SizedBox(height: AriseSpace.md),
          if (day.meals.isEmpty) Text(SystemCopy.fuelEmpty, style: muted),
          for (final m in day.meals)
            _MealRow(
              key: ValueKey(m.id),
              meal: m,
              estimating: v.estimatingMeals.contains(m.id),
              onEdit: () => _write(m),
              onDelete: () => runAction(context, () => _ctl.deleteMeal(m.id)),
            ),
          if (day.fuelAdvice != null) ...[
            const SizedBox(height: AriseSpace.md),
            Text(day.fuelAdvice!, style: t.bodyLarge),
          ],
          if (day.fuelSwaps.isNotEmpty) ...[
            const SizedBox(height: AriseSpace.md),
            Text(SystemCopy.fuelSwapsLabel, style: t.labelLarge),
            for (final s in day.fuelSwaps)
              Padding(
                padding: const EdgeInsets.only(top: AriseSpace.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.product, style: t.bodyLarge),
                    if (s.why.isNotEmpty) Text(s.why, style: muted),
                  ],
                ),
              ),
          ],
          const SizedBox(height: AriseSpace.lg),
          FilledButton(
            onPressed: _write,
            child: const Text(SystemCopy.fuelLog),
          ),
        ],
      ),
    );
  }
}

class _MealRow extends StatelessWidget {
  const _MealRow({
    super.key,
    required this.meal,
    required this.estimating,
    required this.onEdit,
    required this.onDelete,
  });

  final Meal meal;
  final bool estimating;
  final VoidCallback onEdit, onDelete;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final e = meal.estimate;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                meal.text,
                style: t.bodyLarge,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                e != null
                    ? SystemCopy.fuelMeal(e.low, e.high, e.proteinG)
                    : estimating
                    ? SystemCopy.fuelEstimating
                    : SystemCopy.fuelUncounted,
                style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: SystemCopy.fuelEdit,
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined),
        ),
        IconButton(
          tooltip: SystemCopy.fuelDelete,
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    );
  }
}
