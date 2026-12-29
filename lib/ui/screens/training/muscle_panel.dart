import 'package:arise/domain/muscles.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';

/// Sets per muscle in the last 7 days, furthest behind first.
class MusclePanel extends StatelessWidget {
  const MusclePanel({super.key, required this.week});
  final MuscleWeek week;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    return SystemPanel(
      title: SystemCopy.musclesPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(SystemCopy.musclesNote, style: muted),
          const SizedBox(height: AriseSpace.sm),
          for (final m in week.ranked)
            _MuscleRow(key: ValueKey(m), muscle: m, week: week),
          if (week.conditioningSets > 0 || week.unknown.isNotEmpty)
            const SizedBox(height: AriseSpace.sm),
          if (week.conditioningSets > 0)
            Text(SystemCopy.cardioSets(week.conditioningSets), style: muted),
          for (final e in week.unknown.entries)
            Text(SystemCopy.notCounted(e.key, e.value), style: muted),
        ],
      ),
    );
  }
}

/// One muscle; tapping it shows the exercises behind the number.
class _MuscleRow extends StatefulWidget {
  const _MuscleRow({super.key, required this.muscle, required this.week});
  final Muscle muscle;
  final MuscleWeek week;

  @override
  State<_MuscleRow> createState() => _MuscleRowState();
}

class _MuscleRowState extends State<_MuscleRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final w = widget.week;
    final sets = w.sets[widget.muscle]!;
    final name = SystemCopy.muscleName(widget.muscle);
    final done = w.missing(widget.muscle) == 0;
    void toggle() => setState(() => _open = !_open);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          label: SystemCopy.muscleSpoken(name, sets, w.goal),
          onTap: toggle,
          excludeSemantics: true,
          child: InkWell(
            onTap: toggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(name, style: t.bodyLarge)),
                      const SizedBox(width: AriseSpace.sm),
                      if (done) ...[
                        const Icon(
                          Icons.check,
                          size: 18,
                          color: AriseColors.textPrimary,
                        ),
                        const SizedBox(width: AriseSpace.xs),
                      ],
                      Text(
                        '${SystemCopy.setCount(sets)} / ${w.goal}',
                        style: muted,
                      ),
                    ],
                  ),
                  const SizedBox(height: AriseSpace.xs),
                  LinearProgressIndicator(
                    value: (sets / w.goal).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: AriseColors.background,
                    color: AriseColors.textPrimary,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.only(
              left: AriseSpace.md,
              bottom: AriseSpace.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (w.byExercise[widget.muscle]!.isEmpty)
                  Text(SystemCopy.muscleNone, style: muted),
                for (final e in w.byExercise[widget.muscle]!.entries)
                  Text(SystemCopy.exerciseShare(e.key, e.value), style: muted),
              ],
            ),
          ),
      ],
    );
  }
}
