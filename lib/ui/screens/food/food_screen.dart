import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/chat/system_chat.dart';
import 'package:arise/ui/screens/food/food_details.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How much to eat, how much was eaten, and what next.
class FoodScreen extends ConsumerStatefulWidget {
  const FoodScreen({super.key});

  @override
  ConsumerState<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends ConsumerState<FoodScreen> {
  final _draft = TextEditingController();
  bool _details = false;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(gameControllerProvider).value;
    final canChat = ref.watch(systemBrainProvider).enabled;
    // Read here: inside the Scaffold the keyboard is already subtracted.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return FeaturePage(
      title: SystemCopy.foodPage,
      ask: canChat && !_details ? null : ChatPage.food,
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
                    maxLines:
                        typing ||
                            MediaQuery.textScalerOf(context).scale(1) > 2.2
                        ? 1
                        : 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (canChat && !typing)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AriseSpace.lg,
                      AriseSpace.sm,
                      AriseSpace.lg,
                      0,
                    ),
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: false,
                          label: Text(SystemCopy.foodChatTab),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(SystemCopy.foodDetailsTab),
                        ),
                      ],
                      selected: {_details},
                      onSelectionChanged: (s) => _show(details: s.first),
                    ),
                  ),
                Expanded(
                  child: canChat && !_details
                      ? _chat(v, typing: typing)
                      : FoodDetails(view: v),
                ),
              ],
            ),
    );
  }

  void _show({required bool details}) => setState(() => _details = details);

  Widget _chat(GameView v, {required bool typing}) {
    final target = targetOn(v.player, v.today);
    final suggestion = v.player.targetSuggestion;
    final day = v.today;
    Widget notice(String text) => TextButton.icon(
      onPressed: () => _show(details: true),
      icon: const Icon(Icons.chevron_right, color: AriseColors.gold),
      iconAlignment: IconAlignment.end,
      label: Text(
        text,
        maxLines: MediaQuery.textScalerOf(context).scale(1) > 1.4 ? 1 : 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!typing) ...[
              if (target != null && box.maxHeight > 480 * scale)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AriseSpace.lg,
                    AriseSpace.md,
                    AriseSpace.lg,
                    0,
                  ),
                  child: FoodNumbers(
                    eaten: eatenKcal(day.meals),
                    target: target,
                  ),
                ),
              if (suggestion != null && !suggestion.answered)
                notice(SystemCopy.targetWaiting),
              if (day.extraQuest != null &&
                  !day.extraRewarded &&
                  !day.extraDeclined)
                notice(SystemCopy.extraWaiting),
              if (target == null)
                notice(
                  v.player.profile == null
                      ? SystemCopy.fuelNeedsProfile
                      : SystemCopy.fuelNeedsWeight,
                ),
            ],
            Expanded(
              child: SystemChat(view: v, draft: _draft, page: ChatPage.food),
            ),
          ],
        );
      },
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
