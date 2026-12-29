import 'package:arise/core/local_date.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';

String _num(double v) => v.toStringAsFixed(1);

/// First against latest waist and weight, and the days left to the goal.
class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.today, required this.checks});

  final LocalDate today;
  final List<BodyCheck> checks;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final sorted = [...checks]..sort((a, b) => a.date.compareTo(b.date));
    final left = today.daysUntil(fatLossGoalDate);
    Widget row(String label, double a, double b, String unit, Color c) {
      final d = b - a;
      final sign = d > 0 ? '+' : (d < 0 ? '−' : '');
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AriseSpace.xs),
        child: Row(
          children: [
            Container(width: 10, height: 10, color: c),
            const SizedBox(width: AriseSpace.sm),
            Expanded(
              child: Text(
                '$label ${_num(a)} → ${_num(b)} $unit',
                style: t.bodyLarge,
              ),
            ),
            Text(
              '$sign${_num(d.abs())}',
              style: t.labelLarge?.copyWith(color: AriseColors.textSecondary),
            ),
          ],
        ),
      );
    }

    return SystemPanel(
      title: SystemCopy.goalTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            SystemCopy.goalDaysLeft(left),
            style: t.headlineSmall?.copyWith(color: AriseColors.gold),
          ),
          const SizedBox(height: AriseSpace.md),
          if (sorted.isEmpty)
            Text(
              SystemCopy.goalNoChecks,
              style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
            )
          else ...[
            row(
              SystemCopy.waistLabel,
              sorted.first.waistCm,
              sorted.last.waistCm,
              'cm',
              AriseColors.accent,
            ),
            row(
              SystemCopy.weightLabel,
              sorted.first.weightKg,
              sorted.last.weightKg,
              'kg',
              AriseColors.gold,
            ),
            const SizedBox(height: AriseSpace.sm),
            if (sorted.length >= 2)
              Semantics(
                label:
                    '${SystemCopy.waistLabel} and ${SystemCopy.weightLabel} '
                    'over ${sorted.length} body checks',
                child: SizedBox(
                  height: 90,
                  child: CustomPaint(
                    painter: LinesPainter([
                      ([for (final c in sorted) c.waistCm], AriseColors.accent),
                      ([for (final c in sorted) c.weightKg], AriseColors.gold),
                    ]),
                    size: Size.infinite,
                  ),
                ),
              )
            else
              Text(
                SystemCopy.goalOneCheck,
                style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
              ),
          ],
        ],
      ),
    );
  }
}

/// Each series is scaled to its own range so both read as a trend.
class LinesPainter extends CustomPainter {
  const LinesPainter(this.series);

  final List<(List<double>, Color)> series;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = AriseColors.accent.withValues(alpha: 0.2)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      grid,
    );
    for (final (values, color) in series) {
      if (values.length < 2) continue;
      final lo = values.reduce((a, b) => a < b ? a : b);
      final hi = values.reduce((a, b) => a > b ? a : b);
      final span = hi - lo == 0 ? 1 : hi - lo;
      const pad = 6.0;
      Offset at(int i) => Offset(
        pad + (size.width - 2 * pad) * i / (values.length - 1),
        pad + (size.height - 2 * pad) * (1 - (values[i] - lo) / span),
      );
      final path = Path()..moveTo(at(0).dx, at(0).dy);
      for (var i = 1; i < values.length; i++) {
        path.lineTo(at(i).dx, at(i).dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      for (var i = 0; i < values.length; i++) {
        canvas.drawCircle(at(i), 3, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(LinesPainter old) => old.series != series;
}
