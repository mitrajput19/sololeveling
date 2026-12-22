import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Visual + glyph for each heatmap state (never colour alone).
class _Cell {
  const _Cell(this.label, this.glyph, this.color, this.fg);
  final String label, glyph;
  final Color color, fg;
}

const _none = _Cell(
  SystemCopy.legendNone,
  '·',
  AriseColors.panelFill,
  AriseColors.textSecondary,
);
const _cells = {
  DayOutcome.cleared: _Cell(
    SystemCopy.legendCleared,
    'C',
    AriseColors.accent,
    AriseColors.background,
  ),
  DayOutcome.clearedFatigued: _Cell(
    SystemCopy.legendFatigued,
    'F',
    AriseColors.accentGlow,
    AriseColors.textPrimary,
  ),
  DayOutcome.clearedEmergency: _Cell(
    SystemCopy.legendEmergency,
    'E',
    AriseColors.gold,
    AriseColors.background,
  ),
  DayOutcome.excused: _Cell(
    SystemCopy.legendExcused,
    'R',
    AriseColors.panelFill,
    AriseColors.accent,
  ),
  DayOutcome.missed: _Cell(
    SystemCopy.legendMissed,
    'X',
    AriseColors.danger,
    AriseColors.background,
  ),
};

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    final lib = ref.watch(libraryProvider).value;
    final t = Theme.of(context).textTheme;
    if (v == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final titles = v.player.titles.toList()..sort();
    const gap = SizedBox(height: AriseSpace.lg);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AriseSpace.lg),
          children: [
            SystemPanel(
              title: SystemCopy.progressTitle,
              child: _Heatmap(today: v.today.date, days: v.days),
            ),
            gap,
            SystemPanel(
              title: SystemCopy.trialHistoryTitle,
              child: _lines(t, [
                for (final x in titles)
                  if (x.startsWith('Rank') ||
                      x.startsWith('Job') ||
                      x == 'Monarch')
                    x,
              ], empty: SystemCopy.noTrials),
            ),
            gap,
            if (lib != null)
              SystemPanel(
                title: SystemCopy.ladderTitle,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final l in lib.ladders)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AriseSpace.xs,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 110,
                              child: Text(
                                l.family.toUpperCase(),
                                style: t.labelLarge,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                lib
                                    .byId(
                                      l.steps[(v.player.ladders[l.id]?.step ??
                                              (l.id == 'push' ? 2 : 0))
                                          .clamp(0, l.steps.length - 1)],
                                    )
                                    .name,
                                style: t.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            gap,
            SystemPanel(
              title: SystemCopy.titlesTitle,
              child: _lines(t, titles),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lines(
    TextTheme t,
    List<String> items, {
    String empty = SystemCopy.noTitles,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: items.isEmpty
        ? [
            Text(
              empty,
              style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
            ),
          ]
        : [for (final x in items) Text(x, style: t.bodyMedium)],
  );
}

class _Heatmap extends StatelessWidget {
  const _Heatmap({required this.today, required this.days});

  final LocalDate today;
  final Map<LocalDate, DayRecord> days;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // 8 week columns, Monday-first rows; last column is the current week.
    final thisMonday = today.addDays(-(today.weekday - 1));
    final start = thisMonday.addDays(-7 * 7);
    Widget cell(_Cell c, {bool future = false}) => Container(
      width: 28,
      height: 28,
      margin: const EdgeInsets.all(2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: future ? Colors.transparent : c.color,
        borderRadius: BorderRadius.circular(AriseRadius.sharp),
        border: future || c.color != AriseColors.panelFill
            ? null
            : Border.all(color: AriseColors.accent.withValues(alpha: 0.35)),
      ),
      child: future
          ? null
          : Text(
              c.glyph,
              style: t.labelLarge?.copyWith(color: c.fg, fontSize: 12),
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              for (var w = 0; w < 8; w++)
                Column(
                  children: [
                    for (var d = 0; d < 7; d++)
                      Builder(
                        builder: (_) {
                          final date = start.addDays(w * 7 + d);
                          final future = date.compareTo(today) > 0;
                          final rec = days[date];
                          final c = rec?.outcome == null
                              ? _none
                              : _cells[rec!.outcome]!;
                          return Semantics(
                            label: '${date.toKey()} ${c.label}',
                            child: cell(c, future: future),
                          );
                        },
                      ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: AriseSpace.md),
        Wrap(
          spacing: AriseSpace.md,
          runSpacing: AriseSpace.xs,
          children: [
            for (final c in [..._cells.values, _none])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.scale(scale: 0.7, child: cell(c)),
                  Text(c.label, style: t.bodyMedium),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
