import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/wellness_cards.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:arise/ui/widgets/goal_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Weight and waist, and the way to the goal.
class BodyScreen extends ConsumerWidget {
  const BodyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    return FeaturePage(
      title: SystemCopy.bodyPage,
      child: v == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AriseSpace.lg),
              children: [
                BodyCheckCard(
                  today: v.today.date,
                  due: bodyCheckDue(v.player.bodyChecks, v.today.date),
                  healthWeightKg: v.todayHealth?.weightKg,
                ),
                const SizedBox(height: AriseSpace.lg),
                GoalCard(today: v.today.date, checks: v.player.bodyChecks),
              ],
            ),
    );
  }
}
