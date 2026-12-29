import 'package:arise/domain/burn.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/fuel_history.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/extra_quest_card.dart';
import 'package:arise/ui/screens/food/meal_dialog.dart';
import 'package:arise/ui/screens/food/profile_dialog.dart';
import 'package:arise/ui/screens/food/target_card.dart';
import 'package:arise/ui/screens/wellness_cards.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/day_bars.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _gap = SizedBox(height: AriseSpace.lg);

/// Everything about today's food and the days before it.
class FoodDetails extends ConsumerWidget {
  const FoodDetails({super.key, required this.view});
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestion = view.player.targetSuggestion;
    final day = view.today;
    return ListView(
      padding: const EdgeInsets.all(AriseSpace.lg),
      children: [
        FoodSummary(view: view),
        if (suggestion != null && !suggestion.answered) ...[
          _gap,
          TargetCard(suggestion: suggestion),
        ],
        _gap,
        _Meals(view: view),
        if (day.extraQuest != null && !day.extraDeclined) ...[
          _gap,
          ExtraQuestCard(view: view),
        ],
        _gap,
        _History(view: view),
        _gap,
        DietCard(view: view),
      ],
    );
  }
}

/// Should eat, eaten and left, side by side.
class FoodNumbers extends StatelessWidget {
  const FoodNumbers({super.key, required this.eaten, required this.target});
  final int eaten, target;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final left = target - eaten;
    Widget cell(String label, int value) => Expanded(
      child: MergeSemantics(
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(SystemCopy.number(value), style: t.headlineSmall),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
            ),
          ],
        ),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cell(SystemCopy.foodShouldEat, target),
        cell(SystemCopy.foodEaten, eaten),
        left >= 0
            ? cell(SystemCopy.foodLeft, left)
            : cell(SystemCopy.foodOver, -left),
      ],
    );
  }
}

class FoodSummary extends ConsumerWidget {
  const FoodSummary({super.key, required this.view});
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final day = view.today;
    final weight = latestWeightKg(view.player.bodyChecks);
    final target = targetOn(view.player, day);
    final eaten = eatenKcal(day.meals);
    final burn = dayBurn(
      day,
      profile: view.player.profile,
      weightKg: weight,
      health: view.todayHealth,
    );
    return SystemPanel(
      title: SystemCopy.foodToday,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (target != null) ...[
            FoodNumbers(eaten: eaten, target: target),
            const SizedBox(height: AriseSpace.md),
            LinearProgressIndicator(
              value: (eaten / target).clamp(0.0, 1.0),
              minHeight: 8,
              color: eaten > target ? AriseColors.gold : null,
            ),
            const SizedBox(height: AriseSpace.sm),
            if (eaten > target)
              Text(SystemCopy.foodOverNote, style: t.bodyLarge),
          ] else if (view.player.profile == null) ...[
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
        ],
      ),
    );
  }
}

class _Meals extends ConsumerWidget {
  const _Meals({required this.view});
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final ctl = ref.read(gameControllerProvider.notifier);
    final meals = view.today.meals;
    Future<void> write([Meal? meal]) async {
      final text = await showMealDialog(context, initial: meal?.text);
      if (text == null || !context.mounted) return;
      await runAction(
        context,
        () => meal == null ? ctl.addMeal(text) : ctl.editMeal(meal.id, text),
      );
    }

    return SystemPanel(
      title: SystemCopy.mealsToday,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (meals.isEmpty)
            Text(
              SystemCopy.fuelEmpty,
              style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
            ),
          for (final m in meals)
            _MealRow(
              key: ValueKey(m.id),
              meal: m,
              estimating: view.estimatingMeals.contains(m.id),
              onEdit: () => write(m),
              onDelete: () => runAction(context, () => ctl.deleteMeal(m.id)),
            ),
          // Without the AI there is no chat to log in.
          if (!ref.watch(systemBrainProvider).enabled) ...[
            const SizedBox(height: AriseSpace.md),
            FilledButton(
              onPressed: write,
              child: const Text(SystemCopy.fuelLog),
            ),
          ],
        ],
      ),
    );
  }
}

/// A meal; tapping it shows the foods the System counted.
class _MealRow extends StatefulWidget {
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
  State<_MealRow> createState() => _MealRowState();
}

class _MealRowState extends State<_MealRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final e = widget.meal.estimate;
    final items = e?.items ?? const <MealItem>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                button: items.isNotEmpty,
                expanded: items.isEmpty ? null : _open,
                child: InkWell(
                  onTap: items.isEmpty
                      ? null
                      : () => setState(() => _open = !_open),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.meal.text,
                          style: t.bodyLarge,
                          maxLines: _open ? null : 2,
                          overflow: _open ? null : TextOverflow.ellipsis,
                        ),
                        Text(
                          e != null
                              ? SystemCopy.fuelMeal(e.low, e.high, e.proteinG)
                              : widget.estimating
                              ? SystemCopy.fuelEstimating
                              : SystemCopy.fuelUncounted,
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: SystemCopy.fuelEdit,
              onPressed: widget.onEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: SystemCopy.fuelDelete,
              onPressed: widget.onDelete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        if (_open)
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(
                left: AriseSpace.md,
                bottom: AriseSpace.xs,
              ),
              child: Text(
                SystemCopy.mealItem(i.name, i.portion, i.kcal, i.proteinG),
                style: muted,
              ),
            ),
      ],
    );
  }
}

class _History extends StatefulWidget {
  const _History({required this.view});
  final GameView view;

  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  int _count = 7;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = widget.view;
    final days = fuelDays(v.player, v.days, v.today.date, _count);
    final avg = fuelAverage(days);
    final summary = avg == null
        ? SystemCopy.foodNoHistory
        : SystemCopy.foodAverage(avg.eaten, avg.target, avg.used);
    return SystemPanel(
      title: SystemCopy.historyPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RangePicker(
            days: _count,
            onChanged: (d) => setState(() => _count = d),
          ),
          _gap,
          DayBars(
            unit: 'kcal',
            semanticsLabel: summary,
            days: [for (final d in days) DayBar(d.date, d.eaten, d.target)],
          ),
          _gap,
          Text(summary, style: t.bodyLarge),
          Text(
            SystemCopy.foodAverageNote,
            style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
