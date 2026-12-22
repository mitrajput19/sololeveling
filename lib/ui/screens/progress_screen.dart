import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/weekly_summary.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/day_detail_screen.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef DateRange = (LocalDate, LocalDate);

/// Health summaries for each day in the range; empty without access.
final healthRangeProvider =
    FutureProvider.family<Map<LocalDate, HealthDay>, DateRange>((
      ref,
      range,
    ) async {
      final source = ref.read(healthSourceProvider);
      final out = <LocalDate, HealthDay>{};
      final days = range.$1.daysUntil(range.$2);
      for (var i = 0; i <= days; i++) {
        final d = range.$1.addDays(i);
        try {
          final h = await source.day(d);
          if (h != null) out[d] = h;
        } catch (_) {
          // Health is optional: a failed read is just "no data".
        }
      }
      return out;
    });

LocalDate mondayOf(LocalDate d) => d.addDays(-(d.weekday - 1));

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    final t = Theme.of(context).textTheme;
    if (v == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final titles = v.player.titles.toList()..sort();
    final assessments = [
      for (final a in v.player.assessments.reversed)
        '${a.date.toKey()}  ->  ${a.rankAfter.name.toUpperCase()}',
    ];
    const gap = SizedBox(height: AriseSpace.lg);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AriseSpace.lg),
          children: [
            _GoalCard(today: v.today.date, checks: v.player.bodyChecks),
            gap,
            _WeekCard(
              today: v.today.date,
              days: v.days,
              records: v.player.records,
            ),
            gap,
            _RecordsCard(
              records: v.player.records,
              today: v.today.date,
              days: v.days,
            ),
            gap,
            _CalendarCard(today: v.today.date, days: v.days),
            gap,
            Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(SystemCopy.assessmentsTitle, style: t.titleMedium),
                children: [
                  _lines(t, assessments, empty: SystemCopy.noAssessments),
                ],
              ),
            ),
            Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(SystemCopy.titlesTitle, style: t.titleMedium),
                children: [_lines(t, titles)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _lines(
  TextTheme t,
  List<String> items, {
  String empty = SystemCopy.noTitles,
}) => Align(
  alignment: Alignment.centerLeft,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: items.isEmpty
        ? [
            Text(
              empty,
              style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
            ),
          ]
        : [for (final x in items) Text(x, style: t.bodyMedium)],
  ),
);

// ---------------------------------------------------------------- goal

String _num(double v) => v.toStringAsFixed(1);

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.today, required this.checks});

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
                    painter: _LinesPainter([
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
class _LinesPainter extends CustomPainter {
  const _LinesPainter(this.series);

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
  bool shouldRepaint(_LinesPainter old) => old.series != series;
}

// ---------------------------------------------------------------- week

class _WeekCard extends ConsumerWidget {
  const _WeekCard({
    required this.today,
    required this.days,
    required this.records,
  });

  final LocalDate today;
  final Map<LocalDate, DayRecord> days;
  final Map<String, ExerciseRecord> records;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final thisWeek = mondayOf(today);
    final lastWeek = thisWeek.addDays(-7);
    final health =
        ref.watch(healthRangeProvider((lastWeek, today))).value ?? const {};
    final a = weekSummary(days, thisWeek, health: health, records: records);
    final b = weekSummary(days, lastWeek, health: health, records: records);

    Widget row(String label, num? now, num? before, {String suffix = ''}) {
      final arrow = now == null || before == null
          ? ''
          : now > before
          ? '↑'
          : now < before
          ? '↓'
          : '=';
      final color = arrow == '↑'
          ? AriseColors.accent
          : arrow == '↓'
          ? AriseColors.danger
          : AriseColors.textSecondary;
      final nowText = now == null ? '—' : '$now$suffix';
      final beforeText = before == null ? '—' : '$before$suffix';
      return Semantics(
        label: '$label $nowText, ${SystemCopy.weekVsLast} $beforeText',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AriseSpace.sm),
          child: Row(
            children: [
              Expanded(child: Text(label, style: t.bodyLarge)),
              Text(nowText, style: t.titleMedium),
              SizedBox(
                width: 28,
                child: Text(
                  arrow,
                  textAlign: TextAlign.center,
                  style: t.titleMedium?.copyWith(color: color),
                ),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  beforeText,
                  textAlign: TextAlign.end,
                  style: t.bodyMedium?.copyWith(
                    color: AriseColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SystemPanel(
      title: SystemCopy.weekTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              SystemCopy.weekVsLast,
              style: t.labelMedium?.copyWith(color: AriseColors.textSecondary),
            ),
          ),
          row(SystemCopy.weekTrainingDays, a.trainingDays, b.trainingDays),
          row(SystemCopy.weekSets, a.totalSets, b.totalSets),
          row(SystemCopy.weekReps, a.totalReps, b.totalReps),
          if (a.avgSteps != null || b.avgSteps != null)
            row(SystemCopy.weekSteps, a.avgSteps, b.avgSteps),
          row(SystemCopy.weekDiet, a.dietDays, b.dietDays),
          row(SystemCopy.weekWater, a.waterDays, b.waterDays),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- records

class _RecordsCard extends StatelessWidget {
  const _RecordsCard({
    required this.records,
    required this.today,
    required this.days,
  });

  final Map<String, ExerciseRecord> records;
  final LocalDate today;
  final Map<LocalDate, DayRecord> days;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final list = records.values.toList()
      ..sort((a, b) => b.lastDate.compareTo(a.lastDate));
    final broken = weekSummary(
      days,
      mondayOf(today),
      records: records,
    ).recordsBroken;
    return SystemPanel(
      title: SystemCopy.recordsTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            SystemCopy.recordsBroken(broken),
            style: t.labelLarge?.copyWith(color: AriseColors.gold),
          ),
          const SizedBox(height: AriseSpace.sm),
          if (list.isEmpty)
            Text(
              SystemCopy.noRecords,
              style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
            ),
          for (final r in list)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AriseSpace.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.name, style: t.titleMedium),
                        Text(
                          SystemCopy.recordRange(
                            r.firstValue,
                            r.bestValue,
                            r.unit == RecordUnit.reps
                                ? SystemCopy.unitReps
                                : SystemCopy.unitSeconds,
                          ),
                          style: t.bodyLarge?.copyWith(
                            color: AriseColors.accent,
                          ),
                        ),
                        Text(
                          SystemCopy.recordSessions(r.sessions),
                          style: t.bodyMedium?.copyWith(
                            color: AriseColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (r.recent.length >= 2)
                    ExcludeSemantics(
                      child: SizedBox(
                        width: 72,
                        height: 32,
                        child: CustomPaint(
                          painter: _LinesPainter([
                            (
                              [for (final s in r.recent) s.best.toDouble()],
                              AriseColors.accent,
                            ),
                          ]),
                        ),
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

// ------------------------------------------------------------ calendar

class DayCell {
  const DayCell(this.label, this.glyph, this.color, this.fg);
  final String label, glyph;
  final Color color, fg;
}

const _none = DayCell(
  SystemCopy.legendNone,
  '·',
  AriseColors.panelFill,
  AriseColors.textSecondary,
);
const _cleared = DayCell(
  SystemCopy.legendCleared,
  'C',
  AriseColors.accent,
  AriseColors.background,
);
const _fatigued = DayCell(
  SystemCopy.legendFatigued,
  'F',
  AriseColors.accentGlow,
  AriseColors.textPrimary,
);
const _emergency = DayCell(
  SystemCopy.legendEmergency,
  'E',
  AriseColors.gold,
  AriseColors.background,
);
const _reduced = DayCell(
  SystemCopy.legendReduced,
  'L',
  Color(0xFF2A6BC4),
  AriseColors.textPrimary,
);
const _excused = DayCell(
  SystemCopy.legendExcused,
  'R',
  AriseColors.panelFill,
  AriseColors.accent,
);
const _missed = DayCell(
  SystemCopy.legendMissed,
  'X',
  AriseColors.danger,
  AriseColors.background,
);
const _penalty = DayCell(
  SystemCopy.legendPenalty,
  'P',
  Color(0xFF8A2A35),
  AriseColors.textPrimary,
);

DayCell cellFor(DayRecord? d) {
  if (d == null) return _none;
  if (isReducedDay(d)) return _reduced;
  switch (d.outcome) {
    case DayOutcome.cleared:
      return _cleared;
    case DayOutcome.clearedFatigued:
      return _fatigued;
    case DayOutcome.clearedEmergency:
      return _emergency;
    case DayOutcome.excused:
      return _excused;
    case DayOutcome.missed:
      return d.penaltyQuest != null ? _penalty : _missed;
    case null:
      return _none;
  }
}

class _CalendarCard extends ConsumerStatefulWidget {
  const _CalendarCard({required this.today, required this.days});

  final LocalDate today;
  final Map<LocalDate, DayRecord> days;

  @override
  ConsumerState<_CalendarCard> createState() => _CalendarCardState();
}

class _CalendarCardState extends ConsumerState<_CalendarCard> {
  late LocalDate _month = LocalDate(widget.today.year, widget.today.month, 1);

  static const _names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  LocalDate _shift(int n) {
    final m = _month.month - 1 + n;
    return LocalDate(_month.year + (m / 12).floor(), m % 12 + 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final today = widget.today;
    final first = _month;
    final next = _shift(1);
    final count = first.daysUntil(next);
    final offset = first.weekday - 1;
    final isCurrent = first.year == today.year && first.month == today.month;
    final end = isCurrent ? today : next.addDays(-1);
    final health = end.compareTo(first) < 0
        ? const <LocalDate, HealthDay>{}
        : ref.watch(healthRangeProvider((first, end))).value ?? const {};

    Widget dot(Color c) => Container(
      width: 6,
      height: 6,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
    );

    Widget day(int n) {
      final date = LocalDate(first.year, first.month, n);
      final future = date.compareTo(today) > 0;
      final rec = widget.days[date];
      final c = cellFor(rec);
      final steps = (health[date]?.steps ?? 0) > 0;
      final moved = (rec?.movementDone ?? false) || steps;
      final tappable = rec != null;
      return Semantics(
        button: tappable,
        label:
            '${date.toKey()} ${c.label}'
            '${rec != null && dietHit(rec) ? ', ${SystemCopy.legendDiet}' : ''}'
            '${rec != null && waterHit(rec) ? ', ${SystemCopy.legendWater}' : ''}'
            '${moved ? ', ${SystemCopy.legendMove}' : ''}',
        excludeSemantics: true,
        child: InkWell(
          onTap: tappable
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DayDetailScreen(date: date),
                  ),
                )
              : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: future ? Colors.transparent : c.color,
              borderRadius: BorderRadius.circular(AriseRadius.sharp),
              border: Border.all(
                color: date == today
                    ? AriseColors.gold
                    : AriseColors.accent.withValues(alpha: 0.25),
                width: date == today ? 2 : 1,
              ),
            ),
            child: future
                ? Center(
                    child: Text(
                      '$n',
                      style: t.labelMedium?.copyWith(
                        color: AriseColors.textSecondary.withValues(alpha: 0.5),
                      ),
                    ),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$n',
                        style: t.labelMedium?.copyWith(
                          color: c.fg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(c.glyph, style: t.labelSmall?.copyWith(color: c.fg)),
                      SizedBox(
                        height: 8,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (rec != null && dietHit(rec))
                              dot(AriseColors.gold),
                            if (rec != null && waterHit(rec))
                              dot(const Color(0xFF5CE1E6)),
                            if (moved) dot(AriseColors.textPrimary),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    final rows = <TableRow>[];
    final cells = <Widget>[
      for (var i = 0; i < offset; i++) const SizedBox.shrink(),
      for (var n = 1; n <= count; n++) day(n),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox.shrink());
    }
    for (var i = 0; i < cells.length; i += 7) {
      rows.add(TableRow(children: cells.sublist(i, i + 7)));
    }

    return SystemPanel(
      title: SystemCopy.historyTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: SystemCopy.prevMonth,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => setState(() => _month = _shift(-1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${_names[first.month - 1]} ${first.year}',
                  textAlign: TextAlign.center,
                  style: t.titleMedium,
                ),
              ),
              IconButton(
                tooltip: SystemCopy.nextMonth,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: isCurrent
                    ? null
                    : () => setState(() => _month = _shift(1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Row(
            children: [
              for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                Expanded(
                  child: Center(
                    child: Text(
                      d,
                      style: t.labelMedium?.copyWith(
                        color: AriseColors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Table(children: rows),
          const SizedBox(height: AriseSpace.md),
          Wrap(
            spacing: AriseSpace.md,
            runSpacing: AriseSpace.xs,
            children: [
              for (final c in const [
                _cleared,
                _fatigued,
                _emergency,
                _reduced,
                _excused,
                _missed,
                _penalty,
                _none,
              ])
                _legend(t, c.label, c.glyph, c.color, c.fg),
              _dotLegend(t, SystemCopy.legendDiet, AriseColors.gold),
              _dotLegend(t, SystemCopy.legendWater, const Color(0xFF5CE1E6)),
              _dotLegend(t, SystemCopy.legendMove, AriseColors.textPrimary),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(TextTheme t, String label, String glyph, Color bg, Color fg) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AriseRadius.sharp),
              border: Border.all(
                color: AriseColors.accent.withValues(alpha: 0.35),
              ),
            ),
            child: Text(glyph, style: t.labelSmall?.copyWith(color: fg)),
          ),
          const SizedBox(width: AriseSpace.xs),
          Text(label, style: t.bodyMedium),
        ],
      );

  Widget _dotLegend(TextTheme t, String label, Color c) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      ),
      const SizedBox(width: AriseSpace.xs),
      Text(label, style: t.bodyMedium),
    ],
  );
}
