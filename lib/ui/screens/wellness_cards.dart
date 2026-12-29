import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart' show isClearedOutcome;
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

class BodyCheckCard extends ConsumerWidget {
  const BodyCheckCard({
    super.key,
    required this.today,
    required this.due,
    this.healthWeightKg,
  });
  final LocalDate today;

  /// A week has passed since the last check.
  final bool due;

  /// Today's Apple Health body mass, pre-filled in the form.
  final double? healthWeightKg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final left = today.daysUntil(fatLossGoalDate);
    return SystemPanel(
      title: SystemCopy.bodyCheckTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            due ? SystemCopy.bodyCheckBody : SystemCopy.bodyCheckNotDue,
            style: t.bodyMedium,
          ),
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
    final ctl = ref.read(gameControllerProvider.notifier);
    final res = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _BodyCheckDialog(initialWeightKg: healthWeightKg),
    );
    if (res == null || !context.mounted) return;
    final w = double.tryParse(res.$1.replaceAll(',', '.'));
    final k = double.tryParse(res.$2.replaceAll(',', '.'));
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
      questCleared: isClearedOutcome(view.today.outcome),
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
              Expanded(
                child: Text(
                  SystemCopy.waterOf(logged, target),
                  style: t.headlineSmall,
                ),
              ),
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
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 64),
                    child: FilledButton.tonal(
                      onPressed: () =>
                          runAction(context, () => ctl.addWater(c)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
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

/// Owns its text controllers so they are disposed with the dialog route.
class _BodyCheckDialog extends StatefulWidget {
  const _BodyCheckDialog({this.initialWeightKg});
  final double? initialWeightKg;

  @override
  State<_BodyCheckDialog> createState() => _BodyCheckDialogState();
}

class _BodyCheckDialogState extends State<_BodyCheckDialog> {
  final _waist = TextEditingController();
  late final _weight = TextEditingController(
    text: widget.initialWeightKg?.toStringAsFixed(1) ?? '',
  );

  @override
  void dispose() {
    _waist.dispose();
    _weight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const numeric = TextInputType.numberWithOptions(decimal: true);
    return AlertDialog(
      title: const Text(SystemCopy.bodyCheckTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('waistField'),
            controller: _waist,
            keyboardType: numeric,
            decoration: const InputDecoration(labelText: SystemCopy.waistField),
          ),
          const SizedBox(height: AriseSpace.md),
          TextField(
            key: const Key('weightField'),
            controller: _weight,
            keyboardType: numeric,
            decoration: const InputDecoration(
              labelText: SystemCopy.weightField,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(SystemCopy.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, (_waist.text, _weight.text)),
          child: const Text(SystemCopy.save),
        ),
      ],
    );
  }
}
