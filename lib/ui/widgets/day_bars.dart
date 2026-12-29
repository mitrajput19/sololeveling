import 'dart:math' as math;

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';

/// One day of a chart. A null [value] is unknown and draws no bar.
class DayBar {
  const DayBar(this.date, this.value, [this.target]);
  final LocalDate date;
  final int? value, target;
}

/// Daily bars against a dashed target. Tap a day to read it; the newest is
/// shown first.
class DayBars extends StatefulWidget {
  const DayBars({
    super.key,
    required this.days,
    required this.unit,
    required this.semanticsLabel,
    this.noValue = 'no data',
  });

  final List<DayBar> days;
  final String unit, semanticsLabel;

  /// Said for a day without a value.
  final String noValue;

  @override
  State<DayBars> createState() => _DayBarsState();
}

class _DayBarsState extends State<DayBars> {
  LocalDate? _picked;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final days = widget.days;
    if (days.isEmpty) return const SizedBox.shrink();
    final shown = days.firstWhere(
      (d) => d.date == _picked,
      orElse: () => days.last,
    );
    return Semantics(
      label: widget.semanticsLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            SystemCopy.dayValue(
              shown.date,
              shown.value,
              shown.target,
              widget.unit,
              noValue: widget.noValue,
            ),
            style: t.bodyMedium,
          ),
          const SizedBox(height: AriseSpace.sm),
          LayoutBuilder(
            builder: (_, box) => GestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.opaque,
              onTapDown: (e) => setState(() {
                final i = e.localPosition.dx / box.maxWidth * days.length;
                _picked = days[i.floor().clamp(0, days.length - 1)].date;
              }),
              child: CustomPaint(
                size: Size(box.maxWidth, 132),
                painter: _BarsPainter(days, shown.date),
              ),
            ),
          ),
          const SizedBox(height: AriseSpace.xs),
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    SystemCopy.shortDate(days.first.date),
                    style: muted,
                  ),
                ),
                Flexible(child: Text(SystemCopy.todayLabel, style: muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.days, this.picked);
  final List<DayBar> days;
  final LocalDate picked;

  @override
  void paint(Canvas canvas, Size size) {
    var top = 1;
    for (final d in days) {
      top = math.max(top, math.max(d.value ?? 0, d.target ?? 0));
    }
    final slot = size.width / days.length;
    final width = math.min(24.0, math.max(2.0, slot - 2));
    double y(int v) => size.height - v / top * (size.height - 6);
    for (final (i, d) in days.indexed) {
      final v = d.value;
      if (v == null || v <= 0) continue;
      final left = slot * i + (slot - width) / 2;
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          left,
          y(v),
          left + width,
          size.height,
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        Paint()
          ..color = d.date == picked
              ? AriseColors.accent
              : AriseColors.accent.withValues(alpha: 0.55),
      );
    }
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()..color = AriseColors.textSecondary.withValues(alpha: 0.4),
    );
    // Dashed target, following each day's own target.
    final line = Paint()
      ..color = AriseColors.textSecondary
      ..strokeWidth = 1.5;
    for (var x = 0.0; x < size.width; x += 10) {
      final i = (x / slot).floor().clamp(0, days.length - 1);
      final target = days[i].target;
      if (target == null) continue;
      canvas.drawLine(
        Offset(x, y(target)),
        Offset(math.min(x + 6, size.width), y(target)),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.days != days || old.picked != picked;
}

/// Switches a chart between the last 7 and 30 days.
class RangePicker extends StatelessWidget {
  const RangePicker({super.key, required this.days, required this.onChanged});
  final int days;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<int>(
    showSelectedIcon: false,
    segments: const [
      ButtonSegment(value: 7, label: Text(SystemCopy.last7)),
      ButtonSegment(value: 30, label: Text(SystemCopy.last30)),
    ],
    selected: {days},
    onSelectionChanged: (s) => onChanged(s.first),
  );
}
