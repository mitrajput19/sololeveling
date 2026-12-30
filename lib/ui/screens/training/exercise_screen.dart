import 'package:arise/domain/chat.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/training_history.dart';
import 'package:arise/state/older_days.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/training/older_note.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:arise/ui/widgets/goal_card.dart' show LinesPainter;
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _gap = SizedBox(height: AriseSpace.lg);

/// Every session of one exercise: the best set as a line, all sets as a list.
class ExerciseScreen extends ConsumerWidget {
  const ExerciseScreen({super.key, required this.recordKey});
  final String recordKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final v = ref.watch(gameControllerProvider).value;
    final lib = ref.watch(libraryProvider).value;
    final r = v?.player.records[recordKey];
    if (v == null || lib == null || r == null) {
      return const FeaturePage(
        title: SystemCopy.trainingPage,
        ask: ChatPage.training,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final older = hasOlderDays(v);
    final saved = older ? ref.watch(savedDaysProvider).value?.days : null;
    final read = exerciseSeries(recordKey, allDays(v, saved), lib);
    // The record keeps its last sessions, whatever could not be read.
    final dates = {for (final s in read) s.date};
    final list = [
      ...read,
      for (final s in r.recent)
        if (!dates.contains(s.date) && s.values.isNotEmpty) s,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final unit = SystemCopy.recordUnit(r.unit);
    final best = [for (final s in list) s.best];
    return FeaturePage(
      title: r.name,
      about: r.name,
      ask: ChatPage.training,
      child: ListView(
        padding: const EdgeInsets.all(AriseSpace.lg),
        children: [
          Text(
            SystemCopy.bestEver(r.bestValue, unit),
            style: t.headlineSmall?.copyWith(color: AriseColors.gold),
          ),
          Text(SystemCopy.shortDate(r.bestDate), style: muted),
          _gap,
          if (older) ...[const OlderNote(), _gap],
          SystemPanel(
            title: SystemCopy.bestSetPanel,
            child: list.length < 2
                ? Text(SystemCopy.oneSession, style: muted)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        SystemCopy.recordRange(best.first, best.last, unit),
                        style: t.titleMedium,
                      ),
                      const SizedBox(height: AriseSpace.sm),
                      Semantics(
                        container: true,
                        label: SystemCopy.exerciseSpoken(best, unit),
                        child: SizedBox(
                          height: 120,
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: LinesPainter([
                              (
                                [for (final b in best) b.toDouble()],
                                AriseColors.textPrimary,
                              ),
                            ]),
                          ),
                        ),
                      ),
                      const SizedBox(height: AriseSpace.xs),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(
                            SystemCopy.datedDay(list.first.date, v.today.date),
                            style: muted,
                          ),
                          Text(
                            SystemCopy.datedDay(list.last.date, v.today.date),
                            style: muted,
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
          _gap,
          SystemPanel(
            title: SystemCopy.sessionsPanel,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in list.reversed)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AriseSpace.sm,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: AriseSpace.md,
                      children: [
                        Text(
                          SystemCopy.datedDay(s.date, v.today.date),
                          style: muted,
                        ),
                        Text(
                          '${s.values.join(', ')} $unit',
                          style: t.bodyLarge,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
