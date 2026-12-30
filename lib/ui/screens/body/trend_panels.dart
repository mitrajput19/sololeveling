import 'dart:math' as math;

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/body_trend.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/ui/screens/body/body_check_dialog.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The 7-day average, a weigh-in, and every weight over time.
class WeightPanel extends ConsumerStatefulWidget {
  const WeightPanel({
    super.key,
    required this.player,
    required this.health,
    required this.today,
  });
  final PlayerState player;
  final Map<LocalDate, double> health;
  final LocalDate today;

  @override
  ConsumerState<WeightPanel> createState() => _WeightPanelState();
}

class _WeightPanelState extends ConsumerState<WeightPanel> {
  /// Null: all.
  int? _days = 30;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final today = widget.today;
    final merged = mergedWeights(widget.player, widget.health);
    final kg = {for (final e in merged.entries) e.key: e.value.kg};
    final average = averageOn(kg, today);
    final now = merged[today];
    final limit = _days;
    final shown = {
      for (final e in kg.entries)
        if (limit == null || e.key.daysUntil(today) < limit) e.key: e.value,
    };
    return SystemPanel(
      title: SystemCopy.weightPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (average != null) ...[
            Text(SystemCopy.kilos(average), style: t.headlineSmall),
            Text(SystemCopy.average7, style: muted),
          ] else if (kg.isNotEmpty) ...[
            Text(SystemCopy.kilos(kg.values.last), style: t.headlineSmall),
            Text(SystemCopy.datedDay(kg.keys.last, today), style: muted),
          ] else
            Text(SystemCopy.bodyFirstBody, style: t.bodyLarge),
          const SizedBox(height: AriseSpace.md),
          if (now?.source == WeightSource.check)
            Text(SystemCopy.weightFromCheck, style: muted)
          else
            FilledButton(
              onPressed: () => weighIn(context, ref, todayKg: now?.kg),
              child: const Text(SystemCopy.weighIn),
            ),
          if (kg.length > 1) ...[
            const SizedBox(height: AriseSpace.lg),
            SegmentedButton<int?>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 30, label: Text(SystemCopy.last30)),
                ButtonSegment(value: 90, label: Text(SystemCopy.last90)),
                ButtonSegment(value: null, label: Text(SystemCopy.allDays)),
              ],
              selected: {_days},
              onSelectionChanged: (s) => setState(() => _days = s.first),
            ),
            const SizedBox(height: AriseSpace.lg),
            if (shown.length > 1) ...[
              TrendChart(
                points: shown,
                line: {for (final d in shown.keys) d: averageOn(kg, d)!},
                today: today,
                label: SystemCopy.weightSpoken(
                  shown.length,
                  shown.values.first,
                  shown.values.last,
                ),
              ),
              const SizedBox(height: AriseSpace.xs),
              Text(SystemCopy.weightChartNote, style: muted),
            ] else
              Text(SystemCopy.fewWeights, style: muted),
          ],
        ],
      ),
    );
  }
}

/// Every weekly check's waist.
class WaistPanel extends StatelessWidget {
  const WaistPanel({
    super.key,
    required this.checks,
    required this.trend,
    required this.today,
  });
  final List<BodyCheck> checks;
  final BodyTrend trend;
  final LocalDate today;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final sorted = [...checks]..sort((a, b) => a.date.compareTo(b.date));
    final waist = {for (final c in sorted) c.date: c.waistCm};
    return SystemPanel(
      title: SystemCopy.waistPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (waist.isEmpty)
            Text(SystemCopy.waistFirst, style: t.bodyLarge)
          else ...[
            Text(
              waist.length == 1
                  ? SystemCopy.centimetres(waist.values.single)
                  : SystemCopy.waistChange(
                      waist.values.first,
                      waist.values.last,
                    ),
              style: t.headlineSmall,
            ),
            Text(SystemCopy.waistLine(trend), style: muted),
          ],
          if (waist.length > 1) ...[
            const SizedBox(height: AriseSpace.lg),
            TrendChart(
              points: waist,
              line: waist,
              today: today,
              label: SystemCopy.waistSpoken(
                waist.length,
                waist.values.first,
                waist.values.last,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Where this leads by the goal date, or what was reached once it is past.
class ForecastPanel extends StatelessWidget {
  const ForecastPanel({
    super.key,
    required this.player,
    required this.health,
    required this.today,
  });
  final PlayerState player;
  final Map<LocalDate, double> health;
  final LocalDate today;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final trend = bodyTrend(player, health, today);
    final checks = [...player.bodyChecks]
      ..sort((a, b) => a.date.compareTo(b.date));
    final ahead = SystemCopy.forecast(trend.forecastKg, trend.forecastWaistCm);
    final weekly = trend.weeklyKg;
    return SystemPanel(
      title: SystemCopy.forecastPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (trend.daysLeft == 0) ...[
            Text(SystemCopy.goalDaysLeft(0), style: t.bodyLarge),
            if (checks.isNotEmpty)
              Text(
                SystemCopy.goalResult(checks.first, checks.last),
                style: t.headlineSmall,
              ),
          ] else ...[
            Text(SystemCopy.daysLeft(trend.daysLeft), style: muted),
            if (ahead != null) ...[
              Text(ahead, style: t.headlineSmall),
              Text(SystemCopy.ifContinues, style: muted),
            ],
            if (trend.forecastKg == null)
              Text(
                weekly == null
                    ? SystemCopy.forecastNeeds
                    : weekly.abs() < holdingPerWeek
                    ? SystemCopy.noForecastHolding
                    : weekly < 0
                    ? SystemCopy.forecastWeighIn
                    : SystemCopy.noForecastUp,
                style: t.bodyLarge,
              ),
          ],
          if (trend.tooFast) ...[
            const SizedBox(height: AriseSpace.sm),
            Text(
              SystemCopy.tooFast,
              style: t.bodyLarge?.copyWith(color: AriseColors.gold),
            ),
          ],
        ],
      ),
    );
  }
}

/// Values as dots with a line, on a true time axis. Both share one scale.
class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.points,
    required this.line,
    required this.today,
    required this.label,
  });
  final Map<LocalDate, double> points, line;
  final LocalDate today;
  final String label;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final values = points.values;
    final hi = values.reduce(math.max), lo = values.reduce(math.min);
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(SystemCopy.chartRange(hi, lo), style: muted),
          const SizedBox(height: AriseSpace.xs),
          CustomPaint(
            size: const Size(double.infinity, 140),
            // The average may start above or below the days shown.
            painter: _TrendPainter(
              points,
              line,
              line.values.fold(lo, math.min),
              line.values.fold(hi, math.max),
            ),
          ),
          const SizedBox(height: AriseSpace.xs),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AriseSpace.md,
            children: [
              Text(SystemCopy.datedDay(points.keys.first, today), style: muted),
              Text(SystemCopy.datedDay(points.keys.last, today), style: muted),
            ],
          ),
        ],
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter(this.points, this.line, this.lo, this.hi);
  final Map<LocalDate, double> points, line;
  final double lo, hi;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 6.0;
    final first = points.keys.first;
    final days = math.max(1, first.daysUntil(points.keys.last));
    final range = hi - lo == 0 ? 1.0 : hi - lo;
    Offset at(LocalDate d, double v) => Offset(
      pad + (size.width - 2 * pad) * first.daysUntil(d) / days,
      pad + (size.height - 2 * pad) * (hi - v) / range,
    );
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()..color = AriseColors.textSecondary.withValues(alpha: 0.4),
    );
    final path = Path();
    for (final (i, e) in line.entries.indexed) {
      final o = at(e.key, e.value);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AriseColors.textPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final dot = Paint()..color = AriseColors.gold;
    for (final e in points.entries) {
      canvas.drawCircle(at(e.key, e.value), 3, dot);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.points != points || old.line != line;
}
