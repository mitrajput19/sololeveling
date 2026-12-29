import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/training_history.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/older_days.dart';
import 'package:arise/ui/screens/day_detail_screen.dart';
import 'package:arise/ui/screens/training/older_note.dart';
import 'package:arise/ui/screens/training/progress_panel.dart' show OpenRow;
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart' hide Focus;
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _first = 7, _more = 20;

/// Past training days, newest first; each opens its day.
class SessionsPanel extends ConsumerStatefulWidget {
  const SessionsPanel({super.key, required this.view});
  final GameView view;

  @override
  ConsumerState<SessionsPanel> createState() => _SessionsPanelState();
}

class _SessionsPanelState extends ConsumerState<SessionsPanel> {
  int _shown = _first;

  /// Whether days beyond the loaded ones were asked for.
  bool _older = false;

  @override
  Widget build(BuildContext context) {
    final v = widget.view;
    final today = v.today.date;
    final saved = _older ? ref.watch(savedDaysProvider).value : null;
    final all = trainingSessions(allDays(v, saved), v.player);
    return SystemPanel(
      title: SystemCopy.sessionsPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (all.isEmpty) const Text(SystemCopy.noSessions),
          for (final s in all.take(_shown))
            OpenRow(
              title: SystemCopy.sessionTitle(s.date, today, s.day.quest),
              detail: SystemCopy.sessionLine(
                s.sets,
                s.kcal,
                missed: s.outcome == DayOutcome.missed,
              ),
              onTap: () => openPage(
                context,
                DayDetailScreen(date: s.date, record: s.day),
              ),
            ),
          if (_older) const OlderNote(),
          if (all.length > _shown || (!_older && hasOlderDays(v)))
            TextButton(
              onPressed: () => setState(() {
                _shown += _more;
                // Only once the loaded days run out.
                _older = _older || (all.length <= _shown && hasOlderDays(v));
              }),
              child: const Text(SystemCopy.showOlder),
            ),
        ],
      ),
    );
  }
}
