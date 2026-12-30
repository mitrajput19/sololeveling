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
