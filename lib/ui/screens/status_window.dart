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
              Text('${SystemCopy.level} $level',
                  style: t.headlineMedium?.copyWith(fontSize: 28)),
              const Spacer(),
              Text('$into / $need XP', style: t.labelLarge),
            ],
          ),
          const SizedBox(height: AriseSpace.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AriseRadius.sharp),
            child: LinearProgressIndicator(
              value: need == 0 ? 0 : into / need,
              minHeight: 6,
              backgroundColor: AriseColors.panelFill,
              color: AriseColors.accent,
              semanticsLabel: 'Experience',
            ),
          ),
          const SizedBox(height: AriseSpace.lg),
          Row(
            children: [
              for (final s in StatType.values)
                Expanded(child: StatTile(type: s, value: statValue(player, s))),
            ],
          ),
          const SizedBox(height: AriseSpace.md),
          Row(
            children: [
              const Icon(Icons.local_fire_department_outlined,
                  size: 18, color: AriseColors.textSecondary),
              const SizedBox(width: AriseSpace.xs),
              Text('${SystemCopy.streak} ${player.streak}', style: muted),
              const Spacer(),
              if (player.unspentPoints > 0)
                Text(
                  '${SystemCopy.unspentPoints}: ${player.unspentPoints}',
                  style: t.labelLarge?.copyWith(color: AriseColors.gold),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

int statValue(PlayerState p, StatType s) => switch (s) {
      StatType.str => p.stats.str,
      StatType.agi => p.stats.agi,
      StatType.vit => p.stats.vit,
      StatType.sen => p.stats.sen,
    };

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.type, required this.value});

  final StatType type;
  final int value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(type.name.toUpperCase(),
            style: t.labelLarge?.copyWith(color: AriseColors.textSecondary)),
        Text('$value', style: t.headlineMedium),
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
          horizontal: AriseSpace.md, vertical: AriseSpace.sm),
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
