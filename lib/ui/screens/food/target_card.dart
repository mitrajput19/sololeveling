import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The System's suggested calorie target. Nothing changes until accepted.
class TargetCard extends ConsumerWidget {
  const TargetCard({super.key, required this.suggestion});
  final TargetSuggestion suggestion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final ctl = ref.read(gameControllerProvider.notifier);
    return SystemPanel(
      title: SystemCopy.targetTitle,
      accent: AriseColors.gold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            SystemCopy.targetChange(suggestion.from, suggestion.kcal),
            style: t.headlineSmall,
          ),
          const SizedBox(height: AriseSpace.xs),
          Text(suggestion.reason, style: t.bodyLarge),
          const SizedBox(height: AriseSpace.md),
          FilledButton(
            onPressed: () => runAction(context, () => ctl.answerTarget(true)),
            child: const Text(SystemCopy.targetAccept),
          ),
          const SizedBox(height: AriseSpace.sm),
          OutlinedButton(
            onPressed: () => runAction(context, () => ctl.answerTarget(false)),
            child: Text(SystemCopy.targetKeep(suggestion.from)),
          ),
        ],
      ),
    );
  }
}
