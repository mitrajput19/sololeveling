import 'dart:async';

import 'package:arise/domain/models.dart' as m;
import 'package:arise/domain/quest_generator.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/form_video.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_message.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Morning burner: a short guided circuit. XP is granted only at the end.
class AwakeningScreen extends ConsumerStatefulWidget {
  const AwakeningScreen({super.key});

  static Future<void> open(BuildContext context, WidgetRef ref) async {
    final done = await Navigator.of(context).push<m.QuestPlan>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const AwakeningScreen(),
      ),
    );
    if (done != null && context.mounted) {
      if (await runAction(
            context,
            () => ref
                .read(gameControllerProvider.notifier)
                .completeAwakening(done: done),
          ) &&
          context.mounted) {
        await presentEvents(context, ref);
      }
    }
  }

  @override
  ConsumerState<AwakeningScreen> createState() => _AwakeningScreenState();
}

class _AwakeningScreenState extends ConsumerState<AwakeningScreen> {
  int _index = 0;
  m.QuestPlan? _quest;
  final _loggedSets = <m.ExerciseSet>[];
  int? _remaining; // seconds left on a running timer
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer(int seconds) {
    _timer?.cancel();
    setState(() => _remaining = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      final left = (_remaining ?? 0) - 1;
      if (left <= 0) {
        t.cancel();
        _next();
      } else {
        setState(() => _remaining = left);
      }
    });
  }

  void _next() {
    _timer?.cancel();
    final sets = _quest?.sets;
    if (sets != null && _index < sets.length) {
      final s = sets[_index];
      _loggedSets.add(
        s.copyWith(
          loggedReps: s.targetReps,
          loggedSeconds: s.targetReps == null ? s.targetSeconds : null,
        ),
      );
    }
    setState(() {
      _index++;
      _remaining = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider).value;
    final player = ref.watch(gameControllerProvider).value?.player;
    final t = Theme.of(context).textTheme;
    if (lib == null || player == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final today = ref.watch(gameControllerProvider).value?.today;
    final quest = _quest ??=
        today?.awakeningQuest ??
        buildQuest(m.QuestKind.awakening, player, m.Focus.recovery, lib);
    final sets = quest.sets;
    final finished = _index >= sets.length;

    return Scaffold(
      appBar: AppBar(title: const Text(SystemCopy.awakeningTitle)),
      body: ListView(
        padding: const EdgeInsets.all(AriseSpace.xl),
        children: [
          if (finished)
            SystemPanel(
              title: SystemCopy.awakeningTitle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SystemMessage(SystemCopy.awakeningDoneBody),
                  const SizedBox(height: AriseSpace.xl),
                  FilledButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(quest.copyWith(sets: List.of(_loggedSets))),
                    child: const Text(SystemCopy.acknowledge),
                  ),
                ],
              ),
            )
          else
            Builder(
              builder: (context) {
                final s = sets[_index];
                final def = lib.describe(s);
                final timed = s.targetSeconds != null;
                return SystemPanel(
                  key: ValueKey('awakening-$_index'),
                  title: SystemCopy.setOf(_index + 1, sets.length),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(def.name, style: t.headlineMedium),
                      const SizedBox(height: AriseSpace.sm),
                      Text(def.cue, style: t.bodyLarge),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => openFormVideo(context, def.name),
                          icon: const Icon(Icons.play_circle_outline),
                          label: const Text(SystemCopy.watchForm),
                        ),
                      ),
                      const SizedBox(height: AriseSpace.lg),
                      Center(
                        child: Text(
                          timed
                              ? '${_remaining ?? s.targetSeconds} ${SystemCopy.seconds}'
                              : '${s.targetReps} ${SystemCopy.reps}',
                          style: t.displaySmall,
                        ),
                      ),
                      const SizedBox(height: AriseSpace.xl),
                      if (timed && _remaining == null)
                        FilledButton(
                          onPressed: () => _startTimer(s.targetSeconds!),
                          child: const Text(SystemCopy.startTimer),
                        )
                      else if (!timed)
                        FilledButton(
                          onPressed: _next,
                          child: const Text(SystemCopy.setComplete),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
