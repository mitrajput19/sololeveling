import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/food/food_details.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How much to eat, how much was eaten, and what next.
class FoodScreen extends ConsumerWidget {
  const FoodScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    return FeaturePage(
      title: SystemCopy.foodPage,
      child: v == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AriseSpace.lg,
                  ),
                  child: Text(
                    foodLine(v),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Expanded(child: FoodDetails(view: v)),
              ],
            ),
    );
  }
}

/// Today's food in one line.
String foodLine(GameView v) {
  final weight = latestWeightKg(v.player.bodyChecks);
  return SystemCopy.foodLine(
    eatenKcal(v.today.meals),
    targetOn(v.player, v.today),
    eatenProteinG(v.today.meals),
    weight == null ? null : proteinTargetG(weight),
  );
}
