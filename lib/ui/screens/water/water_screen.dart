import 'package:arise/domain/chat.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/water_history.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/older_days.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/state/settings.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/settings_screen.dart';
import 'package:arise/ui/screens/water/water_history_panel.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _gap = SizedBox(height: AriseSpace.lg);

/// Today's pace and drinks, and the days before.
class WaterScreen extends ConsumerWidget {
  const WaterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    if (v == null) {
      return const FeaturePage(
        title: SystemCopy.waterPage,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final containers =
        ref.watch(waterContainersProvider).value ?? defaultWaterContainers;
    final now = ref.read(clockProvider).now();
    final logged = waterTotalMl(v.today.water);
    final target = waterTargetOn(v.today, v.player);
    final behind = waterBehindMl(loggedMl: logged, targetMl: target, at: now);
    final line = logged >= target
        ? SystemCopy.waterDone
        : behind == null
        ? null
        : behind == 0
        ? SystemCopy.waterOnPace
        : SystemCopy.waterCatchUp(behind, nearestContainer(containers, behind));
    return FeaturePage(
      title: SystemCopy.waterPage,
      ask: ChatPage.water,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AriseSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (line != null) ...[
              Text(line, style: Theme.of(context).textTheme.titleMedium),
              _gap,
            ],
            _Progress(
              logged: logged,
              target: target,
              behind: logged >= target ? 0 : behind,
              pace: waterDayFraction(now),
              containers: containers,
            ),
            _gap,
            _Drinks(drinks: v.today.water),
            _gap,
            WaterHistoryPanel(
              days: allDays(v),
              player: v.player,
              today: v.today.date,
            ),
          ],
        ),
      ),
    );
  }
}

class _Progress extends ConsumerWidget {
  const _Progress({
    required this.logged,
    required this.target,
    required this.behind,
    required this.pace,
    required this.containers,
  });
  final int logged, target;
  final int? behind;

  /// How much of the drinking day has passed.
  final double pace;
  final List<WaterContainer> containers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final ctl = ref.read(gameControllerProvider.notifier);
    return SystemPanel(
      title: SystemCopy.waterTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            label: SystemCopy.waterSpoken(logged, target, behind),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  SystemCopy.waterOf(logged, target),
                  style: t.headlineSmall,
                ),
                const SizedBox(height: AriseSpace.sm),
                SizedBox(
                  height: 20,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      LinearProgressIndicator(
                        value: (logged / target).clamp(0.0, 1.0),
                        minHeight: 8,
                        color: AriseColors.textPrimary,
                        backgroundColor: AriseColors.background,
                      ),
                      Align(
                        alignment: Alignment(pace * 2 - 1, 0),
                        child: Container(
                          width: 3,
                          height: 20,
                          color: AriseColors.gold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AriseSpace.xs),
                Text(
                  SystemCopy.waterPaceMark,
                  style: t.bodyMedium?.copyWith(
                    color: AriseColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AriseSpace.md),
          Row(
            children: [
              for (final (i, c) in containers.indexed) ...[
                if (i > 0) const SizedBox(width: AriseSpace.md),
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
              ],
            ],
          ),
          const SizedBox(height: AriseSpace.sm),
          TextButton(
            onPressed: () => openPage(
              context,
              const FeaturePage(
                title: SystemCopy.settingsPage,
                child: SettingsScreen(),
              ),
            ),
            child: const Text(SystemCopy.editContainers),
          ),
        ],
      ),
    );
  }
}

/// Today's drinks, newest first, each removable.
class _Drinks extends ConsumerWidget {
  const _Drinks({required this.drinks});
  final List<WaterEntry> drinks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final ctl = ref.read(gameControllerProvider.notifier);
    return SystemPanel(
      title: SystemCopy.stepsToday,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (drinks.isEmpty) Text(SystemCopy.waterNoDrinks, style: muted),
          for (final d in drinks.reversed)
            Row(
              children: [
                Text(SystemCopy.clock(d.at), style: muted),
                const SizedBox(width: AriseSpace.md),
                Expanded(
                  child: Text('${d.container}, ${d.ml} ml', style: t.bodyLarge),
                ),
                IconButton(
                  tooltip: SystemCopy.waterRemove(
                    d.container,
                    SystemCopy.clock(d.at),
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: () => runAction(context, () => ctl.removeWater(d)),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
