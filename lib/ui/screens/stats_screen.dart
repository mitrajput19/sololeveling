import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/quest_runner_screen.dart';
import 'package:arise/ui/screens/status_window.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Hunter Assessment: are you getting stronger, and what to improve.
class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    if (v == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final p = v.player;
    final t = Theme.of(context).textTheme;
    final history = [...p.assessments]
      ..sort((a, b) => a.date.compareTo(b.date));
    final due = nextAssessmentDue(history, v.today.date);
    final daysLeft = v.today.date.daysUntil(due);
    final isToday =
        v.today.quest?.kind == QuestKind.assessment && v.today.outcome == null;
    final next = p.rank.index + 1 < Rank.values.length
        ? Rank.values[p.rank.index + 1]
        : null;
    final std = next == null ? null : rankStandards[next];
    final weak = history.isEmpty ? null : weakestLink(history.last, p.rank);
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);

    Widget action() {
      if (isToday) {
        final active = v.activeQuest?.kind == QuestKind.assessment;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (daysLeft <= 0 && history.isNotEmpty) ...[
              Text(
                SystemCopy.testDueToday,
                style: t.labelLarge?.copyWith(color: AriseColors.accent),
              ),
              const SizedBox(height: AriseSpace.sm),
            ],
            FilledButton(
              onPressed: () => _begin(context, ref, resume: active),
              child: Text(active ? SystemCopy.continueQuest : SystemCopy.begin),
            ),
          ],
        );
      }
      return Text(
        daysLeft > 0
            ? SystemCopy.nextTestIn(daysLeft)
            : SystemCopy.testDueLater,
        style: t.labelLarge?.copyWith(color: AriseColors.accent),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AriseSpace.lg),
          children: [
            SystemPanel(
              title: SystemCopy.assessmentTitle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (history.isEmpty) ...[
                    Text(SystemCopy.statsIntro, style: t.bodyMedium),
                    const SizedBox(height: AriseSpace.lg),
                    action(),
                  ] else ...[
                    if (!isToday) ...[
                      action(),
                      const SizedBox(height: AriseSpace.lg),
                    ],
                    _TestRow(
                      group: 'STR',
                      name: 'Push-ups',
                      values: [for (final a in history) '${a.pushUps}'],
                      current: history.last.pushUps.toDouble(),
                      target: std?.pushUps.toDouble(),
                      targetText: std == null ? null : '${std.pushUps}',
                      nextRank: next,
                      note: history.last.kneePushUps == null
                          ? null
                          : '(knee ${history.last.kneePushUps})',
                    ),
                    _TestRow(
                      group: '',
                      name: 'Goblet Squat',
                      values: [for (final a in history) '${a.gobletSquats}'],
                      current: history.last.gobletSquats.toDouble(),
                      target: std?.gobletSquats.toDouble(),
                      targetText: std == null ? null : '${std.gobletSquats}',
                      nextRank: next,
                    ),
                    _TestRow(
                      group: 'AGI',
                      name: 'Burpees / 3 min',
                      values: [for (final a in history) '${a.burpees3min}'],
                      current: history.last.burpees3min.toDouble(),
                      target: std?.burpees3min.toDouble(),
                      targetText: std == null ? null : '${std.burpees3min}',
                      nextRank: next,
                    ),
                    _TestRow(
                      group: 'SEN',
                      name: 'Showed up',
                      values: [
                        for (final a in history) '${(a.sen * 100).round()}%',
                      ],
                      current: history.last.sen * 100,
                      target: std == null ? null : std.sen * 100,
                      targetText: std == null
                          ? null
                          : '${(std.sen * 100).round()}%',
                      unit: '%',
                      nextRank: next,
                    ),
                    _VitRow(player: p, history: history),
                  ],
                ],
              ),
            ),
            if (weak != null) ...[
              const SizedBox(height: AriseSpace.lg),
              SystemPanel(
                title: SystemCopy.weakestLinkTitle,
                accent: AriseColors.gold,
                child: Text(
                  SystemCopy.weakestLinkLine(weak.test),
                  style: t.bodyLarge,
                ),
              ),
            ],
            const SizedBox(height: AriseSpace.lg),
            SystemPanel(
              title: SystemCopy.statusTitle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        '${SystemCopy.level} ${levelForXp(p.totalXp)}',
                        style: t.headlineMedium,
                      ),
                      const SizedBox(width: AriseSpace.md),
                      Expanded(
                        child: Text(
                          '${rankLabel(p.rank)}-${SystemCopy.rank}'
                          ' · ${SystemCopy.streak} ${p.streak}',
                          style: muted,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${xpIntoLevel(p.totalXp)} / '
                        '${xpToNext(levelForXp(p.totalXp))} XP',
                        style: t.labelLarge,
                      ),
                    ],
                  ),
                  const SizedBox(height: AriseSpace.sm),
                  XpBar(
                    value: xpToNext(levelForXp(p.totalXp)) == 0
                        ? 0
                        : xpIntoLevel(p.totalXp) /
                              xpToNext(levelForXp(p.totalXp)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _begin(
    BuildContext context,
    WidgetRef ref, {
    required bool resume,
  }) async {
    final ctl = ref.read(gameControllerProvider.notifier);
    final ok =
        resume ||
        await runAction(context, () => ctl.startQuest(QuestKind.assessment));
    if (!ok || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const QuestRunnerScreen(),
      ),
    );
    if (context.mounted) await presentEvents(context, ref);
  }
}

String _fmt(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

String _trend(List<String> v) =>
    v.length <= 3 ? v.join(' → ') : v.sublist(v.length - 3).join(' → ');

/// One test: name, last-three trend, next-rank target and a gap bar.
class _TestRow extends StatelessWidget {
  const _TestRow({
    required this.group,
    required this.name,
    required this.values,
    required this.current,
    required this.target,
    required this.targetText,
    required this.nextRank,
    this.note,
    this.unit = '',
  });

  final String group, name, unit;
  final List<String> values;
  final double current;
  final double? target;
  final String? targetText;
  final Rank? nextRank;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final max = target == null;
    final met = !max && current >= target!;
    final gap = max ? 0 : (target! - current).ceil();
    final accent = met ? AriseColors.gold : AriseColors.accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: AriseSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  group,
                  style: t.labelLarge?.copyWith(color: AriseColors.accent),
                ),
              ),
              Expanded(
                child: Text(
                  name,
                  style: t.bodyMedium?.copyWith(
                    color: AriseColors.textSecondary,
                  ),
                ),
              ),
              Text(
                max
                    ? ''
                    : met
                    ? '${rankLabel(nextRank!)}: $targetText ✓'
                    : '${rankLabel(nextRank!)}: $targetText',
                style: t.labelLarge?.copyWith(
                  color: met ? AriseColors.gold : AriseColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AriseSpace.xs),
          Padding(
            padding: const EdgeInsets.only(left: 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _trend(values),
                          maxLines: 1,
                          softWrap: false,
                          style: t.headlineMedium?.copyWith(
                            fontSize: 26,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                    if (note != null) ...[
                      const SizedBox(width: AriseSpace.sm),
                      Text(
                        note!,
                        style: t.bodyMedium?.copyWith(
                          color: AriseColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AriseSpace.sm),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: GapBar(
                        value: max ? 1 : current / target!,
                        color: accent,
                        label: name,
                      ),
                    ),
                    const SizedBox(width: AriseSpace.md),
                    Expanded(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          max
                              ? SystemCopy.maxRank
                              : met
                              ? ''
                              : unit.isEmpty
                              ? SystemCopy.toGo(gap)
                              : '$gap$unit to go',
                          maxLines: 1,
                          style: t.labelLarge,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Slim progress bar toward a standard; gold once met.
class GapBar extends StatelessWidget {
  const GapBar({
    super.key,
    required this.value,
    required this.color,
    required this.label,
  });

  final double value;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return Semantics(
      label: label,
      value: '${(v * 100).round()}% of the next standard',
      child: ExcludeSemantics(
        child: Container(
          height: 8,
          decoration: BoxDecoration(
            color: const Color(0xFF1B2A44),
            borderRadius: BorderRadius.circular(AriseRadius.sharp),
            // >= 3:1 against the panel so the empty track stays visible.
            border: Border.all(color: const Color(0xFF5B7399)),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: v,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(AriseRadius.sharp),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// VIT: waist and steps trends (not a rank gate).
class _VitRow extends StatelessWidget {
  const _VitRow({required this.player, required this.history});

  final PlayerState player;
  final List<AssessmentResult> history;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final waists = [
      for (final a in history)
        if (a.waistCm != null) _fmt(a.waistCm!),
    ];
    if (waists.isEmpty && player.bodyChecks.isNotEmpty) {
      final c = [...player.bodyChecks]
        ..sort((a, b) => a.date.compareTo(b.date));
      waists.add(_fmt(c.last.waistCm));
    }
    final steps = [
      for (final a in history)
        if (a.avgSteps != null) '${(a.avgSteps! / 1000).toStringAsFixed(1)}k',
    ];
    final parts = [
      if (waists.isNotEmpty) 'Waist ${_trend(waists)} cm',
      if (steps.isNotEmpty) 'steps ${_trend(steps)}/day',
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 40,
          child: Text(
            'VIT',
            style: t.labelLarge?.copyWith(color: AriseColors.accent),
          ),
        ),
        Expanded(
          child: Text(
            parts.isEmpty ? SystemCopy.vitNoData : parts.join(' · '),
            style: t.bodyMedium,
          ),
        ),
      ],
    );
  }
}
