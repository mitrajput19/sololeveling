import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';

/// Player status window: name, level, XP bar, rank, stats, streak, title.
class StatusWindow extends StatelessWidget {
  const StatusWindow({super.key, required this.player});

  final PlayerState player;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final level = levelForXp(player.totalXp);
    final into = xpIntoLevel(player.totalXp);
    final need = xpToNext(level);
    final title = player.titles.isEmpty
        ? SystemCopy.noTitle
        : (player.titles.toList()..sort()).last;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    return SystemPanel(
      title: SystemCopy.statusTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(SystemCopy.playerName, style: t.headlineMedium),
                    Text(title, style: muted),
                  ],
                ),
              ),
              _RankBadge(rank: player.rank),
            ],
          ),
          const SizedBox(height: AriseSpace.lg),
          Row(
            children: [
              Text(
                '${SystemCopy.level} $level',
                style: t.headlineMedium?.copyWith(fontSize: 28),
              ),
              const Spacer(),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('$into / $need XP', style: t.labelLarge),
                ),
              ),
            ],
          ),
          const SizedBox(height: AriseSpace.sm),
          XpBar(value: need == 0 ? 0 : into / need),
          const SizedBox(height: AriseSpace.lg),
          Row(
            children: [
              for (final s in StatType.values)
                Expanded(
                  child: StatTile(
                    type: s,
                    value: statDisplay(player, s),
                    note: statNote(player, s),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AriseSpace.md),
          Row(
            children: [
              const Icon(
                Icons.local_fire_department_outlined,
                size: 18,
                color: AriseColors.textSecondary,
              ),
              const SizedBox(width: AriseSpace.xs),
              Text('${SystemCopy.streak} ${player.streak}', style: muted),
            ],
          ),
        ],
      ),
    );
  }
}

/// STR/AGI/SEN/VIT as the latest Hunter Assessment scores ("--" before the
/// first one). STR is push-ups/goblet squats, AGI burpees, SEN the share of
/// days shown up, VIT the waist when it was logged.
String statDisplay(PlayerState p, StatType s) {
  if (p.assessments.isEmpty) return '--';
  final a = p.assessments.reduce(
    (x, y) => y.date.compareTo(x.date) >= 0 ? y : x,
  );
  return switch (s) {
    StatType.str => '${a.pushUps}/${a.gobletSquats}',
    StatType.agi => '${a.burpees3min}',
    StatType.sen => '${(a.sen * 100).round()}%',
    StatType.vit => a.waistCm == null ? '--' : '${_trim(a.waistCm!)} cm',
  };
}

/// Muted extra line under a tile (knee push-ups when they were recorded).
String? statNote(PlayerState p, StatType s) {
  if (s != StatType.str || p.assessments.isEmpty) return null;
  final a = p.assessments.reduce(
    (x, y) => y.date.compareTo(x.date) >= 0 ? y : x,
  );
  return a.kneePushUps == null ? null : '(knee ${a.kneePushUps})';
}

String _trim(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.type,
    required this.value,
    this.note,
  });

  final StatType type;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(
          type.name.toUpperCase(),
          style: t.labelLarge?.copyWith(color: AriseColors.textSecondary),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: t.headlineMedium),
        ),
        if (note != null)
          Text(
            note!,
            style: t.bodySmall?.copyWith(color: AriseColors.textSecondary),
          ),
      ],
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.rank});

  final Rank rank;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AriseSpace.md,
        vertical: AriseSpace.sm,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: AriseColors.accent),
        borderRadius: BorderRadius.circular(AriseRadius.sharp),
      ),
      child: Text(
        '${SystemCopy.rank} ${rankLabel(rank)}',
        style: Theme.of(context).textTheme.labelLarge,
      ),
    );
  }
}

/// XP bar that fills with a glowing gradient and a bright leading flare.
class XpBar extends StatelessWidget {
  const XpBar({super.key, required this.value});
  final double value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Experience',
      value: '${(value * 100).round()}%',
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Container(
          height: 10,
          decoration: BoxDecoration(
            color: AriseColors.panelFill,
            borderRadius: BorderRadius.circular(AriseRadius.sharp),
            border: Border.all(
              color: AriseColors.accent.withValues(alpha: 0.4),
            ),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: v,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AriseRadius.sharp),
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF6B3DFF),
                    AriseColors.accent,
                    Color(0xFFBFE3FF),
                  ],
                ),
                boxShadow: const [
                  BoxShadow(color: AriseColors.accentGlow, blurRadius: 10),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
