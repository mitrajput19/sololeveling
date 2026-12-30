import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _first = 10, _more = 20;

typedef _Row = ({
  LocalDate date,
  String text,
  String source,
  Future<void> Function()? remove,
  bool latestCheck,
});

/// Everything that was entered, newest first, so a mistake can be removed.
class EntriesPanel extends ConsumerStatefulWidget {
  const EntriesPanel({
    super.key,
    required this.player,
    required this.health,
    required this.today,
  });
  final PlayerState player;
  final Map<LocalDate, double> health;
  final LocalDate today;

  @override
  ConsumerState<EntriesPanel> createState() => _EntriesPanelState();
}

class _EntriesPanelState extends ConsumerState<EntriesPanel> {
  int _shown = _first;

  Future<void> _remove(_Row row) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(SystemCopy.removeEntryTitle),
        content: Text(
          row.latestCheck
              ? '${row.text}\n\n${SystemCopy.latestCheckUsed}'
              : row.text,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(SystemCopy.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(SystemCopy.removeEntry),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await runAction(context, row.remove!);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final ctl = ref.read(gameControllerProvider.notifier);
    String day(LocalDate d) => SystemCopy.datedDay(d, widget.today);
    final latest = widget.player.bodyChecks.lastOrNull;
    final rows = <_Row>[
      for (final c in widget.player.bodyChecks)
        (
          date: c.date,
          text: SystemCopy.checkEntry(day(c.date), c),
          source: SystemCopy.fromCheck,
          remove: () => ctl.removeBodyCheck(c.date),
          latestCheck: c == latest,
        ),
      for (final w in widget.player.weighIns)
        (
          date: w.date,
          text: SystemCopy.weightEntry(day(w.date), w.weightKg),
          source: SystemCopy.fromWeighIn,
          remove: () => ctl.removeWeighIn(w.date),
          latestCheck: false,
        ),
      for (final e in widget.health.entries)
        (
          date: e.key,
          text: SystemCopy.weightEntry(day(e.key), e.value),
          source: SystemCopy.fromHealth,
          remove: null,
          latestCheck: false,
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return SystemPanel(
      title: SystemCopy.entriesPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rows.isEmpty) Text(SystemCopy.noEntries, style: muted),
          for (final r in rows.take(_shown))
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.text, style: t.bodyLarge),
                        Text(r.source, style: muted),
                      ],
                    ),
                  ),
                  if (r.remove != null)
                    IconButton(
                      tooltip: SystemCopy.removeNamed(r.text),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: () => _remove(r),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
            ),
          if (rows.length > _shown)
            TextButton(
              onPressed: () => setState(() => _shown += _more),
              child: const Text(SystemCopy.showOlder),
            ),
        ],
      ),
    );
  }
}
