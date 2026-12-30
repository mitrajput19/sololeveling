import 'package:arise/domain/chat.dart';
import 'package:arise/domain/body_trend.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/health_range.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/body/body_check_dialog.dart';
import 'package:arise/ui/screens/body/entries_panel.dart';
import 'package:arise/ui/screens/body/trend_panels.dart';
import 'package:arise/ui/screens/food/target_card.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _gap = SizedBox(height: AriseSpace.lg);

/// Weight and waist: where they are, how fast they move, where they lead.
class BodyScreen extends ConsumerStatefulWidget {
  const BodyScreen({super.key});

  @override
  ConsumerState<BodyScreen> createState() => _BodyScreenState();
}

class _BodyScreenState extends ConsumerState<BodyScreen> {
  @override
  void initState() {
    super.initState();
    // Something may have been weighed since Home read it.
    Future.microtask(() {
      if (mounted) ref.invalidate(healthWeightsProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(gameControllerProvider).value;
    if (v == null) {
      return const FeaturePage(
        title: SystemCopy.bodyPage,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final p = v.player;
    final today = v.today.date;
    final health = ref.watch(healthWeightsProvider(today)).value ?? const {};
    final trend = bodyTrend(p, health, today);
    final suggestion = p.targetSuggestion;
    return FeaturePage(
      title: SystemCopy.bodyPage,
      ask: ChatPage.body,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AriseSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              SystemCopy.bodyLine(trend),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            _gap,
            if (suggestion != null && !suggestion.answered) ...[
              TargetCard(suggestion: suggestion),
              _gap,
            ],
            WeightPanel(player: p, health: health, today: today),
            _gap,
            WaistPanel(checks: p.bodyChecks, trend: trend, today: today),
            _gap,
            ForecastPanel(player: p, health: health, today: today),
            _gap,
            _Check(view: v, averageKg: trend.averageKg),
            _gap,
            EntriesPanel(player: p, health: health, today: today),
          ],
        ),
      ),
    );
  }
}

class _Check extends ConsumerWidget {
  const _Check({required this.view, required this.averageKg});
  final GameView view;
  final double? averageKg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checks = view.player.bodyChecks;
    final today = view.today.date;
    final due = bodyCheckDue(checks, today);
    return SystemPanel(
      title: SystemCopy.bodyCheckTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            due
                ? SystemCopy.bodyCheckBody
                : SystemCopy.nextCheck(
                    checks
                        .map((c) => c.date)
                        .reduce((a, b) => a.compareTo(b) > 0 ? a : b)
                        .addDays(7),
                    today,
                  ),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: AriseSpace.md),
          FilledButton(
            onPressed: () => recordBodyCheck(
              context,
              ref,
              current: checks.where((c) => c.date == today).firstOrNull,
              averageKg: averageKg,
            ),
            child: const Text(SystemCopy.bodyCheckButton),
          ),
        ],
      ),
    );
  }
}
