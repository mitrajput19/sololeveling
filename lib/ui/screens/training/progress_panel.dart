import 'package:arise/domain/records.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/ui/screens/training/exercise_screen.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';

const _first = 5;

/// First, latest and best of every exercise, most recently trained first.
class ProgressPanel extends StatefulWidget {
  const ProgressPanel({super.key, required this.records});
  final Map<String, ExerciseRecord> records;

  @override
  State<ProgressPanel> createState() => _ProgressPanelState();
}

class _ProgressPanelState extends State<ProgressPanel> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final list = widget.records.values.toList()
      ..sort((a, b) {
        final byDate = b.lastDate.compareTo(a.lastDate);
        return byDate != 0 ? byDate : a.name.compareTo(b.name);
      });
    return SystemPanel(
      title: SystemCopy.progressPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (list.isEmpty) const Text(SystemCopy.noRecords),
          for (final r in _all ? list : list.take(_first))
            OpenRow(
              title: r.name,
              detail: SystemCopy.recordLine(r),
              onTap: () => openPage(context, ExerciseScreen(recordKey: r.key)),
            ),
          if (list.length > _first)
            TextButton(
              onPressed: () => setState(() => _all = !_all),
              child: Text(
                _all ? SystemCopy.fewerExercises : SystemCopy.allExercises,
              ),
            ),
        ],
      ),
    );
  }
}

/// Two lines that open a page.
class OpenRow extends StatelessWidget {
  const OpenRow({
    super.key,
    required this.title,
    required this.detail,
    required this.onTap,
  });
  final String title, detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(vertical: AriseSpace.sm),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: t.bodyLarge),
                      Text(
                        detail,
                        style: t.bodyMedium?.copyWith(
                          color: AriseColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  color: AriseColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
