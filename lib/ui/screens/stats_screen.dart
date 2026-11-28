import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/status_window.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Allocate unspent points: "+" stages a point, Confirm commits them.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  final Map<StatType, int> _staged = {};
  bool _busy = false;

  int get _stagedTotal => _staged.values.fold(0, (a, b) => a + b);

  Future<void> _confirm() async {
    setState(() => _busy = true);
    final ctl = ref.read(gameControllerProvider.notifier);
    await runAction(context, () async {
      for (final e in _staged.entries.toList()) {
        for (var i = 0; i < e.value; i++) {
          await ctl.allocatePoint(e.key);
          _staged[e.key] = _staged[e.key]! - 1;
        }
      }
    });
    if (mounted) {
      setState(() {
        _staged.removeWhere((_, v) => v <= 0);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(gameControllerProvider).value;
    final t = Theme.of(context).textTheme;
    if (v == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final p = v.player;
    final unspent = p.unspentPoints - _stagedTotal;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AriseSpace.lg),
          children: [
            SystemPanel(
              title: SystemCopy.allocateTitle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${SystemCopy.unspentPoints}: $unspent',
                    key: const Key('unspent'),
                    style: t.labelLarge?.copyWith(
                      color: unspent > 0
                          ? AriseColors.gold
                          : AriseColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AriseSpace.lg),
                  for (final s in StatType.values)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AriseSpace.xs,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 56,
                            child: Text(
                              s.name.toUpperCase(),
                              style: t.labelLarge,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              '${statValue(p, s)}'
                              '${(_staged[s] ?? 0) > 0 ? '  +${_staged[s]}' : ''}',
                              style: t.headlineMedium,
                            ),
                          ),
                          IconButton.outlined(
                            key: Key('add-${s.name}'),
                            tooltip: '+ ${s.name.toUpperCase()}',
                            onPressed: unspent > 0 && !_busy
                                ? () => setState(
                                    () => _staged[s] = (_staged[s] ?? 0) + 1,
                                  )
                                : null,
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: AriseSpace.lg),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _stagedTotal > 0 && !_busy
                              ? () => setState(_staged.clear)
                              : null,
                          child: const Text(SystemCopy.cancel),
                        ),
                      ),
                      const SizedBox(width: AriseSpace.md),
                      Expanded(
                        child: FilledButton(
                          onPressed: _stagedTotal > 0 && !_busy
                              ? _confirm
                              : null,
                          child: const Text(SystemCopy.confirm),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
