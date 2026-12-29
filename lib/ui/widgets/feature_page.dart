import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A full page for one feature. Rewards earned on it (a level-up from water,
/// say) are shown here, as the shell only presents its own.
class FeaturePage extends ConsumerStatefulWidget {
  const FeaturePage({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  ConsumerState<FeaturePage> createState() => _FeaturePageState();
}

class _FeaturePageState extends ConsumerState<FeaturePage> {
  void _present(GameView? v) {
    if (v == null || v.pendingEvents.isEmpty) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) presentEvents(context, ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<GameView>>(
      gameControllerProvider,
      (_, next) => _present(next.value),
    );
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(child: widget.child),
    );
  }
}

/// Opens a feature page.
Future<void> openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
