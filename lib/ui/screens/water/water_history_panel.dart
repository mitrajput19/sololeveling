import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/water_history.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/day_bars.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';

/// Water per day against each day's target.
class WaterHistoryPanel extends StatefulWidget {
  const WaterHistoryPanel({
    super.key,
    required this.days,
    required this.player,
    required this.today,
  });
  final Map<LocalDate, DayRecord> days;
  final PlayerState player;
  final LocalDate today;

  @override
  State<WaterHistoryPanel> createState() => _WaterHistoryPanelState();
}

class _WaterHistoryPanelState extends State<WaterHistoryPanel> {
  int _count = 7;

  @override
  Widget build(BuildContext context) {
    final days = waterDays(widget.days, widget.player, widget.today, _count);
    final s = waterSummary(days);
    final average = s.averageMl;
    final any = days.any((d) => d.ml != null);
    final summary = !any
        ? SystemCopy.waterNoHistory
        : average == null
        ? SystemCopy.waterNoAverage
        : SystemCopy.waterAverage(average, s.onTarget, s.logged);
    return SystemPanel(
      title: SystemCopy.historyPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RangePicker(
            days: _count,
            onChanged: (d) => setState(() => _count = d),
          ),
          const SizedBox(height: AriseSpace.lg),
          if (any) ...[
            DayBars(
              unit: 'ml',
              noValue: SystemCopy.waterNotLogged,
              semanticsLabel: summary,
              days: [for (final d in days) DayBar(d.date, d.ml, d.target)],
            ),
            const SizedBox(height: AriseSpace.lg),
          ],
          Text(summary, style: Theme.of(context).textTheme.bodyLarge),
          if (average != null)
            Text(
              SystemCopy.waterAverageNote,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AriseColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
