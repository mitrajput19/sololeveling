import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/state/settings.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Body-check prompt, water card and diet card for the Home screen.
List<Widget> wellnessCards(BuildContext context, WidgetRef ref, GameView v) {
  const gap = SizedBox(height: AriseSpace.lg);
  return [
    if (bodyCheckDue(v.player.bodyChecks, v.today.date)) ...[
      gap,
      BodyCheckCard(today: v.today.date),
    ],
    gap,
    WaterCard(view: v),
    gap,
    DietCard(view: v),
  ];
}

class BodyCheckCard extends ConsumerWidget {
  const BodyCheckCard({super.key, required this.today});
  final LocalDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final left = today.daysUntil(fatLossGoalDate);
    return SystemPanel(
      title: SystemCopy.bodyCheckTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(SystemCopy.bodyCheckBody, style: t.bodyMedium),
          const SizedBox(height: AriseSpace.xs),
          Text(
            SystemCopy.daysToGoal(left),
            style: t.labelLarge?.copyWith(color: AriseColors.textSecondary),
          ),
          const SizedBox(height: AriseSpace.md),
          FilledButton(
            onPressed: () => _ask(context, ref),
            child: const Text(SystemCopy.bodyCheckButton),
          ),
        ],
      ),
    );
  }

  Future<void> _ask(BuildContext context, WidgetRef ref) async {
    final waist = TextEditingController();
    final weight = TextEditingController();
    final ctl = ref.read(gameControllerProvider.notifier);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(SystemCopy.bodyCheckTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('waistField'),
              controller: waist,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: SystemCopy.waistField,
              ),
            ),
            const SizedBox(height: AriseSpace.md),
            TextField(
              key: const Key('weightField'),
              controller: weight,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: SystemCopy.weightField,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(SystemCopy.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(SystemCopy.save),
          ),
        ],
      ),
    );
    final w = double.tryParse(waist.text.replaceAll(',', '.'));
    final k = double.tryParse(weight.text.replaceAll(',', '.'));
    if (ok != true || !context.mounted) return;
    if (w == null ||
        k == null ||
        w < minWaistCm ||
        w > maxWaistCm ||
        k < minWeightKg ||
        k > maxWeightKg) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text(SystemCopy.bodyCheckInvalid)),
      );
      return;
    }
    await runAction(context, () => ctl.addBodyCheck(w, k));
  }
}

String _litres(int ml) => (ml / 1000).toStringAsFixed(1);

class WaterCard extends ConsumerWidget {
  const WaterCard({super.key, required this.view});
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final ctl = ref.read(gameControllerProvider.notifier);
    final containers =
        ref.watch(waterContainersProvider).value ?? defaultWaterContainers;
    final logged = waterTotalMl(view.today.water);
    final target = waterTargetMl(
      weightKg: latestWeightKg(view.player.bodyChecks),
      questCleared:
          view.today.outcome != null && view.today.outcome != DayOutcome.missed,
    );
    final a = containers[0];
    final b = containers[1];
    return SystemPanel(
      title: SystemCopy.waterTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${_litres(logged)} / ${_litres(target)} L',
                style: t.headlineSmall,
              ),
              const Spacer(),
              TextButton(
                onPressed: view.today.water.isEmpty
                    ? null
                    : () => runAction(context, ctl.undoWater),
                child: const Text(SystemCopy.undo),
              ),
            ],
          ),
          Text(
            logged >= target
                ? SystemCopy.waterDone
                : SystemCopy.waterLeft(
                    a.name,
                    containersLeft(target, logged, a.ml),
                    b.name,
                    containersLeft(target, logged, b.ml),
                  ),
            style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
          ),
          const SizedBox(height: AriseSpace.md),
          Row(
            children: [
              for (final c in containers) ...[
                Expanded(
                  child: SizedBox(
                    height: 64,
                    child: FilledButton.tonal(
                      onPressed: () =>
                          runAction(context, () => ctl.addWater(c)),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '+ ${c.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text('${c.ml} ml', style: t.labelMedium),
                        ],
                      ),
                    ),
                  ),
                ),
                if (c != containers.last) const SizedBox(width: AriseSpace.md),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class DietCard extends ConsumerWidget {
  const DietCard({super.key, required this.view});
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final ctl = ref.read(gameControllerProvider.notifier);
    final window = ref.watch(eatingWindowProvider).value ?? defaultEatingWindow;
    final diet = view.today.diet ?? const DietCheck();
    final weight = latestWeightKg(view.player.bodyChecks);
    Widget toggle(String label, bool value, DietCheck Function(bool) next) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label, style: t.bodyLarge),
          value: value,
          onChanged: (x) => runAction(context, () => ctl.setDiet(next(x))),
        );
    return SystemPanel(
      title: SystemCopy.dietTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            weight == null
                ? SystemCopy.proteinUnknown
                : SystemCopy.proteinTarget(proteinTargetG(weight)),
            style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
          ),
          toggle(
            SystemCopy.dietProtein,
            diet.protein,
            (x) => diet.copyWith(protein: x),
          ),
          toggle(
            SystemCopy.dietNoSugar,
            diet.noSugar,
            (x) => diet.copyWith(noSugar: x),
          ),
          toggle(
            SystemCopy.dietWindow(window.label),
            diet.window,
            (x) => diet.copyWith(window: x),
          ),
        ],
      ),
    );
  }
}
