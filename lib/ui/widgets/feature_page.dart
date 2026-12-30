import 'package:arise/domain/chat.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/chat/chat_screen.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A full page for one feature. Rewards earned on it (a level-up from water,
/// say) are shown here, as the shell only presents its own.
class FeaturePage extends ConsumerStatefulWidget {
  const FeaturePage({
    super.key,
    required this.title,
    required this.child,
    this.ask,
    this.about,
  });

  final String title;
  final Widget child;

  /// Which page the chat is asked from; null: no button.
  final ChatPage? ask;

  /// What this page shows, for the System.
  final String? about;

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
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (widget.ask != null)
            AskButton(from: widget.ask!, about: widget.about),
        ],
      ),
      body: SafeArea(child: widget.child),
    );
  }
}

/// Opens the chat with the System; nothing when the AI is off.
class AskButton extends ConsumerWidget {
  const AskButton({super.key, required this.from, this.about});
  final ChatPage from;

  /// The day or exercise shown.
  final String? about;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      !ref.watch(systemBrainProvider).enabled
      ? const SizedBox.shrink()
      : IconButton(
          tooltip: SystemCopy.askSystem,
          onPressed: () => openChat(context, from, about),
          icon: const Icon(Icons.forum_outlined),
        );
}

/// Padding of a tab's list: its end stays clear of the round button.
EdgeInsets tabPadding(WidgetRef ref) => const EdgeInsets.all(
  AriseSpace.lg,
).copyWith(bottom: ref.watch(systemBrainProvider).enabled ? 88 : null);

/// Opens a feature page.
Future<void> openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
