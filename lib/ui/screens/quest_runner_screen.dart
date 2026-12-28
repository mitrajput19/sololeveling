import 'dart:async';

import 'package:arise/domain/wellness.dart';
import 'package:arise/domain/burn.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/quest_generator.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/form_video.dart';
import 'package:arise/state/game_controller.dart' show SystemNotifier;
import 'package:arise/ui/screens/events.dart';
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

class _QuestRunnerScreenState extends ConsumerState<QuestRunnerScreen>
    with WidgetsBindingObserver {
  int? _valueFor; // set index the stepper value belongs to
  int _value = 0;
  Timer? _timer;

  // A timed-count set (burpees in 3 minutes): countdown first, then the rep
  // count is asked. Driven by a stored end time like the rest timer.
  DateTime? _countEnd;
  bool _countOver = false;
  Timer? _countTicker;
  bool _busy = false;
  QuestPlan? _lastQuest;

  // Rest between sets: driven by a stored end time, not tick counting, so the
  // countdown stays right after backgrounding.
  DateTime? _restEnd;
  int _restTotal = 0;
  int _restNext = 0;
  int _startedFor = -1; // highest set index startSet succeeded for
  int _starting = -1; // startSet in flight
  bool _paused = false;
  Timer? _restTicker;
  late final SystemNotifier _notifier;

  DateTime _now() => ref.read(clockProvider).now();

  @override
  void initState() {
    super.initState();
    _notifier = ref.read(notificationServiceProvider);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _countTicker?.cancel();
    _restTicker?.cancel();
    if (_restEnd != null) _guard(_notifier.cancelRestEnd());
    super.dispose();
  }

  void _guard(Future<void> f) => f.catchError((Object _) {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final end = _restEnd;
    if (state == AppLifecycleState.resumed) {
      _paused = false;
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _paused = true;
    }
    if (end == null) return;
    if (state == AppLifecycleState.paused) {
      final left = end.difference(_now());
      if (left > Duration.zero) _guard(_notifier.scheduleRestEnd(left));
    } else if (state == AppLifecycleState.resumed) {
      _guard(_notifier.cancelRestEnd());
      _tick();
    }
  }

  void _beginRest(int seconds, int next) {
    _restTotal = seconds;
    _restNext = next;
    _restEnd = _now().add(Duration(seconds: seconds));
    _restTicker?.cancel();
    _restTicker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final end = _restEnd;
    if (!mounted || end == null || _paused) return;
    if (!_now().isBefore(end)) {
      _endRest();
    } else {
      setState(() {});
    }
  }

  /// Rest over (or skipped): clear it and start the next set.
  void _endRest() {
    final next = _restNext;
    _restTicker?.cancel();
    _restTicker = null;
    _guard(_notifier.cancelRestEnd());
    setState(() => _restEnd = null);
    _startSet(next);
  }

  void _addRest() {
    final end = _restEnd;
    if (end == null) return;
    setState(() {
      _restEnd = end.add(const Duration(seconds: 15));
      _restTotal += 15;
    });
  }

  void _clearRest() {
    _restTicker?.cancel();
    _restTicker = null;
    if (_restEnd != null) _guard(_notifier.cancelRestEnd());
    _restEnd = null;
  }

  void _startSet(int index) {
    if (index <= _startedFor || index == _starting) return;
    if (ref.read(gameControllerProvider).value?.activeQuest == null) return;
    _starting = index;
    ref
        .read(gameControllerProvider.notifier)
        .startSet(index)
        .then((_) {
          if (index > _startedFor) _startedFor = index;
        })
        .catchError((Object _) {})
        .whenComplete(() {
          if (_starting == index) _starting = -1;
        });
  }

  void _syncValue(int index, ExerciseSet s) {
    if (_valueFor == index) return;
    _valueFor = index;
    _value = isTimedCount(s) ? 0 : s.targetReps ?? s.targetSeconds ?? 0;
    _timer?.cancel();
    _timer = null;
    _countTicker?.cancel();
    _countTicker = null;
    _countEnd = null;
    _countOver = false;
  }

  void _startCountdown(ExerciseSet s) {
    setState(() {
      _countEnd = _now().add(Duration(seconds: s.targetSeconds!));
      _countOver = false;
    });
    _countTicker?.cancel();
    _countTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      final end = _countEnd;
      if (!mounted || end == null) return;
      if (!_now().isBefore(end)) {
        _stopCountdown();
      } else {
        setState(() {});
      }
    });
  }

  void _stopCountdown() {
    _countTicker?.cancel();
    _countTicker = null;
    HapticFeedback.heavyImpact();
    setState(() => _countOver = true);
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
    final timed =
        s.targetReps == null && s.targetSeconds != null && !isTimedCount(s);
    ref.read(soundServiceProvider).play(Sfx.tick);
    final ok = await runAction(
      context,
      () => ref
          .read(gameControllerProvider.notifier)
          .logSet(
            index,
            reps: timed ? null : _value,
            seconds: timed ? _value : null,
          ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    final q = ref.read(gameControllerProvider).value?.activeQuest;
    if (q == null) return;
    final rest = restAfter(q, index);
    if (rest > 0) setState(() => _beginRest(rest, index + 1));
  }

  double? get _weightKg => latestWeightKg(
    ref.read(gameControllerProvider).value?.player.bodyChecks ?? const [],
  );

  /// Saves and leaves; the quest stays open on Home to resume later.
  Future<void> _pauseForLater() async {
    if (_busy) return;
    _timer?.cancel();
    _timer = null;
    _countTicker?.cancel();
    _countTicker = null;
    setState(_clearRest);
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      () => ref.read(gameControllerProvider.notifier).pauseQuest(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop();
  }

  Future<void> _finish(QuestPlan quest) async {
    if (_busy) return;
    setState(_clearRest);
    setState(() => _busy = true);
    final ctl = ref.read(gameControllerProvider.notifier);
    final before = (await ref.read(gameControllerProvider.future)).player;
    if (!mounted) return;
    final ok = await runAction(context, () => ctl.finishQuest());
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    final after = ref.read(gameControllerProvider).value!.player;
    // Level-up XP is reported by the overlay; this panel shows the raw gain.
    final xp = after.totalXp - before.totalXp;
    ref.read(soundServiceProvider).play(Sfx.clear);
    await showSystemDialog(
      context,
      SystemCopy.questCleared,
      sound: false,
      extra: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            SystemCopy.xpGained(xp),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          Text(
            SystemCopy.burned(loggedKcal(quest, weightKg: _weightKg)),
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ],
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
    final canFinish = anyDone;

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

    final resting = _restEnd != null && _restNext < n && _restNext == index;
    if (resting) return _restBody(context, quest, lib, dots, index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startSet(index);
    });

    final s = quest.sets[index];
    _syncValue(index, s);
    final def = lib.describe(s);
    final timedCount = isTimedCount(s);
    final timed =
        s.targetReps == null && s.targetSeconds != null && !timedCount;
    final unit = timed ? SystemCopy.seconds : SystemCopy.reps;
    final targetText = timedCount
        ? _clock(s.targetSeconds!)
        : '${s.targetReps ?? s.targetSeconds ?? '-'} $unit${s.amrap ? ' +' : ''}';
    final counting = timedCount && _countEnd != null && !_countOver;
    final askCount = !timedCount || _countOver;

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
              Text(
                SystemCopy.kcal(setKcal(s, weightKg: _weightKg).round()),
                key: const ValueKey('set-kcal'),
                style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
              ),
              const SizedBox(height: AriseSpace.xl),
              if (timedCount && _countEnd == null)
                FilledButton.icon(
                  key: const ValueKey('count-start'),
                  onPressed: () => _startCountdown(s),
                  icon: const Icon(Icons.timer_outlined),
                  label: const Text(SystemCopy.startTimer),
                ),
              if (counting) ...[
                Semantics(
                  label: SystemCopy.countdownTitle,
                  child: Text(
                    _clock(
                      _countEnd!.difference(_now()).inSeconds.clamp(0, 1 << 30),
                    ),
                    key: const ValueKey('count-clock'),
                    textAlign: TextAlign.center,
                    style: t.headlineMedium?.copyWith(
                      fontSize: 72,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: AriseSpace.md),
                OutlinedButton(
                  key: const ValueKey('count-stop'),
                  onPressed: _stopCountdown,
                  child: const Text(SystemCopy.stopCountdown),
                ),
              ],
              if (timedCount && _countOver) ...[
                Center(child: Text(SystemCopy.howMany, style: t.titleMedium)),
                const SizedBox(height: AriseSpace.md),
              ],
              if (askCount)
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
              if (askCount) Center(child: Text(unit, style: t.labelLarge)),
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
        if (askCount)
          FilledButton(
            onPressed: _busy ? null : () => _complete(index, s),
            child: const Text(SystemCopy.setComplete),
          ),
        if (canFinish) ...[
          const SizedBox(height: AriseSpace.sm),
          OutlinedButton(
            key: const ValueKey('pause-later'),
            onPressed: _busy ? null : _pauseForLater,
            child: const Text(SystemCopy.pauseForLater),
          ),
          TextButton(
            onPressed: _busy ? null : () => _finish(quest),
            child: const Text(SystemCopy.endEarly),
          ),
        ],
      ],
    );
  }

  static String _clock(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

  Widget _restBody(
    BuildContext context,
    QuestPlan quest,
    ExerciseLibrary lib,
    Widget dots,
    int next,
  ) {
    final t = Theme.of(context).textTheme;
    final left = _restEnd!.difference(_now()).inSeconds.clamp(0, 1 << 30);
    final clock =
        '${(left ~/ 60).toString().padLeft(2, '0')}:${(left % 60).toString().padLeft(2, '0')}';
    final name = lib.describe(quest.sets[next]).name;
    return ListView(
      padding: const EdgeInsets.all(AriseSpace.xl),
      children: [
        dots,
        const SizedBox(height: AriseSpace.xl),
        SystemPanel(
          key: const ValueKey('rest'),
          title: SystemCopy.restTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: false,
                label: clock,
                excludeSemantics: true,
                child: Text(
                  clock,
                  textAlign: TextAlign.center,
                  style: t.headlineMedium?.copyWith(
                    fontSize: 72,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: AriseSpace.md),
              LinearProgressIndicator(
                value: _restTotal == 0 ? 0 : 1 - left / _restTotal,
                color: AriseColors.accent,
                backgroundColor: AriseColors.panelFill,
              ),
              const SizedBox(height: AriseSpace.lg),
              Text(
                SystemCopy.restNext(name),
                textAlign: TextAlign.center,
                style: t.labelLarge,
              ),
              const SizedBox(height: AriseSpace.xl),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _addRest,
                      child: const Text(SystemCopy.restAdd),
                    ),
                  ),
                  const SizedBox(width: AriseSpace.md),
                  Expanded(
                    child: FilledButton(
                      onPressed: _endRest,
                      child: const Text(SystemCopy.restSkip),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (quest.sets.any((s) => s.done)) ...[
          const SizedBox(height: AriseSpace.sm),
          OutlinedButton(
            key: const ValueKey('pause-later'),
            onPressed: _busy ? null : _pauseForLater,
            child: const Text(SystemCopy.pauseForLater),
          ),
          TextButton(
            onPressed: _busy ? null : () => _finish(quest),
            child: const Text(SystemCopy.endEarly),
          ),
        ],
      ],
    );
  }
}
