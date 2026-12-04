import 'dart:async';

import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/form_video.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/status_window.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:arise/services/sound_service.dart';
import 'package:arise/state/appearance.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Start tiny: one set on screen at a time.
class QuestRunnerScreen extends ConsumerStatefulWidget {
  const QuestRunnerScreen({super.key});

  @override
  ConsumerState<QuestRunnerScreen> createState() => _QuestRunnerScreenState();
}

class _QuestRunnerScreenState extends ConsumerState<QuestRunnerScreen> {
  int? _valueFor; // set index the stepper value belongs to
  int _value = 0;
  Timer? _timer;
  bool _busy = false;
  QuestPlan? _lastQuest;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _syncValue(int index, ExerciseSet s) {
    if (_valueFor == index) return;
    _valueFor = index;
    _value = s.targetReps ?? s.targetSeconds ?? 0;
    _timer?.cancel();
    _timer = null;
  }

  void _toggleTimer() {
    if (_timer != null) {
      setState(() {
        _timer!.cancel();
        _timer = null;
      });
      return;
    }
    setState(() {
      _value = 0;
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() => _value++),
      );
    });
  }

  Future<void> _complete(int index, ExerciseSet s) async {
    if (_busy) return;
    _timer?.cancel();
    _timer = null;
    setState(() => _busy = true);
    HapticFeedback.mediumImpact();
    final timed = s.targetReps == null && s.targetSeconds != null;
    ref.read(soundServiceProvider).play(Sfx.tick);
    await runAction(
      context,
      () => ref
          .read(gameControllerProvider.notifier)
          .logSet(
            index,
            reps: timed ? null : _value,
            seconds: timed ? _value : null,
          ),
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<double?> _askKm() async {
    final c = TextEditingController();
    final km = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(SystemCopy.walkRunTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(SystemCopy.walkRunBody),
            const SizedBox(height: AriseSpace.md),
            TextField(
              controller: c,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: SystemCopy.walkRunField,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(SystemCopy.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(
              ctx,
            ).pop(double.tryParse(c.text.replaceAll(',', '.')) ?? 0),
            child: const Text(SystemCopy.submit),
          ),
        ],
      ),
    );
    c.dispose();
    return km;
  }

  Future<void> _finish(QuestPlan quest) async {
    if (_busy) return;
    final isMonarch =
        quest.kind == QuestKind.rankTrial &&
        quest.sets.any((s) => s.exerciseId == 'pistol_squat');
    double? km;
    if (isMonarch) {
      km = await _askKm();
      if (km == null) return;
    }
    setState(() => _busy = true);
    final ctl = ref.read(gameControllerProvider.notifier);
    final before = (await ref.read(gameControllerProvider.future)).player;
    if (!mounted) return;
    final ok = await runAction(context, () => ctl.finishQuest(walkRunKm: km));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    final after = ref.read(gameControllerProvider).value!.player;
    // Level-up XP is reported by the overlay; this panel shows the raw gain.
    final xp = after.totalXp - before.totalXp;
    final gains = [
      for (final s in StatType.values)
        if (statValue(after, s) - statValue(before, s) > 0)
          '${s.name.toUpperCase()} +${statValue(after, s) - statValue(before, s)}',
    ];
    ref.read(soundServiceProvider).play(Sfx.clear);
    await showSystemDialog(
      context,
      SystemCopy.questCleared,
      sound: false,
      extra: Text(
        [SystemCopy.xpGained(xp), ...gains].join('   '),
        style: Theme.of(context).textTheme.labelLarge,
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // After finishing, activeQuest becomes null while the reward panel is
    // open; keep showing the last quest instead of a spinner.
    final quest = _lastQuest =
        ref.watch(gameControllerProvider).value?.activeQuest ?? _lastQuest;
    final lib = ref.watch(libraryProvider).value;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: quest == null || lib == null
            ? const Center(child: CircularProgressIndicator())
            : _body(context, quest, lib),
      ),
    );
  }

  Widget _body(BuildContext context, QuestPlan quest, ExerciseLibrary lib) {
    final t = Theme.of(context).textTheme;
    final n = quest.sets.length;
    final index = quest.sets.indexWhere((s) => !s.done);
    final anyDone = quest.sets.any((s) => s.done);
    final canFinish = anyDone || quest.kind == QuestKind.rankTrial;

    final dots = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < n; i++)
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.all(AriseSpace.xs),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: quest.sets[i].done
                  ? AriseColors.accent
                  : i == index
                  ? AriseColors.accentGlow
                  : AriseColors.panelFill,
              border: Border.all(color: AriseColors.accent),
            ),
          ),
      ],
    );

    if (index < 0) {
      return Padding(
        padding: const EdgeInsets.all(AriseSpace.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            dots,
            const SizedBox(height: AriseSpace.xxl),
            FilledButton(
              onPressed: _busy ? null : () => _finish(quest),
              child: const Text(SystemCopy.finishQuest),
            ),
          ],
        ),
      );
    }

    final s = quest.sets[index];
    _syncValue(index, s);
    final def = lib.describe(s);
    final timed = s.targetReps == null && s.targetSeconds != null;
    final unit = timed ? SystemCopy.seconds : SystemCopy.reps;
    final targetText =
        '${s.targetReps ?? s.targetSeconds ?? '-'} $unit${s.amrap ? ' +' : ''}';

    return ListView(
      padding: const EdgeInsets.all(AriseSpace.xl),
      children: [
        dots,
        const SizedBox(height: AriseSpace.xl),
        SystemPanel(
          key: ValueKey('set-$index'),
          title: SystemCopy.setOf(index + 1, n),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(def.name, style: t.headlineMedium?.copyWith(fontSize: 28)),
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
              const SizedBox(height: AriseSpace.sm),
              Text('${SystemCopy.target}  $targetText', style: t.labelLarge),
              const SizedBox(height: AriseSpace.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.outlined(
                    iconSize: 28,
                    tooltip: '-1',
                    onPressed: _value > 0
                        ? () => setState(() => _value--)
                        : null,
                    icon: const Icon(Icons.remove),
                  ),
                  SizedBox(
                    width: 120,
                    child: Text(
                      '$_value',
                      textAlign: TextAlign.center,
                      style: t.headlineMedium?.copyWith(fontSize: 48),
                    ),
                  ),
                  IconButton.outlined(
                    iconSize: 28,
                    tooltip: '+1',
                    onPressed: () => setState(() => _value++),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              Center(child: Text(unit, style: t.labelLarge)),
              if (timed) ...[
                const SizedBox(height: AriseSpace.md),
                OutlinedButton.icon(
                  onPressed: _toggleTimer,
                  icon: Icon(
                    _timer == null
                        ? Icons.timer_outlined
                        : Icons.stop_circle_outlined,
                  ),
                  label: Text(
                    _timer == null
                        ? SystemCopy.startTimer
                        : SystemCopy.stopTimer,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AriseSpace.xl),
        FilledButton(
          onPressed: _busy ? null : () => _complete(index, s),
          child: const Text(SystemCopy.setComplete),
        ),
        if (canFinish) ...[
          const SizedBox(height: AriseSpace.sm),
          TextButton(
            onPressed: _busy ? null : () => _finish(quest),
            child: const Text(SystemCopy.endEarly),
          ),
        ],
      ],
    );
  }
}
