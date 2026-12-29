import 'package:arise/domain/chat.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _gap = SizedBox(height: AriseSpace.sm);

/// Below this height (keyboard open) only messages and the text box fit.
const _roomForQuick = 360.0;

/// Talking to the System about food: log, correct, ask.
class FoodChat extends ConsumerWidget {
  const FoodChat({super.key, required this.view, required this.draft});
  final GameView view;

  /// Owned by the page, so switching to Details keeps unsent words.
  final TextEditingController draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = view.today.date;
    final messages = [
      // An older message still waiting holds up the ones after it, so it has
      // to be visible to be retried or deleted.
      for (var i = mealRetryDays; i > 0; i--)
        ...?view.days[today.addDays(-i)]?.chat.where((m) => m.pending),
      ...view.today.chat,
    ];
    final newest = messages.lastOrNull;
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: messages.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(AriseSpace.lg),
                    children: [
                      Text(
                        SystemCopy.chatIntro,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ],
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(AriseSpace.lg),
                    itemCount: messages.length,
                    itemBuilder: (context, i) {
                      final m = messages[messages.length - 1 - i];
                      return Padding(
                        key: ValueKey(m.id),
                        padding: const EdgeInsets.only(top: AriseSpace.md),
                        child: m.fromPlayer
                            ? _PlayerMessage(message: m, view: view)
                            : Semantics(
                                container: true,
                                liveRegion: m.id == newest!.id,
                                child: _SystemReply(message: m, view: view),
                              ),
                      );
                    },
                  ),
          ),
          if (box.maxHeight >= _roomForQuick) _Quick(view: view),
          _Composer(draft: draft),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.fromPlayer, required this.child});
  final bool fromPlayer;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: fromPlayer ? Alignment.centerRight : Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: 0.88,
      child: Align(
        alignment: fromPlayer ? Alignment.centerRight : Alignment.centerLeft,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: fromPlayer ? AriseColors.accentGlow : AriseColors.panelFill,
            borderRadius: BorderRadius.circular(AriseRadius.sharp * 2),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AriseSpace.md),
            child: child,
          ),
        ),
      ),
    ),
  );
}

class _PlayerMessage extends ConsumerWidget {
  const _PlayerMessage({required this.message, required this.view});
  final ChatMessage message;
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final ctl = ref.read(gameControllerProvider.notifier);
    final answering = view.answeringChat;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Bubble(
          fromPlayer: true,
          child: Text(message.text, style: t.bodyLarge),
        ),
        if (message.pending)
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.all(AriseSpace.sm),
                child: Text(
                  answering == null
                      ? SystemCopy.chatNotSent
                      : answering == message.id
                      ? SystemCopy.chatThinking
                      : SystemCopy.chatWaiting,
                  style: t.bodyMedium?.copyWith(
                    color: AriseColors.textSecondary,
                  ),
                ),
              ),
              if (answering == null)
                TextButton(
                  onPressed: () => runAction(context, ctl.retryChat),
                  child: const Text(SystemCopy.chatRetry),
                ),
              if (answering != message.id)
                TextButton(
                  onPressed: () =>
                      runAction(context, () => ctl.deleteChat(message.id)),
                  child: const Text(SystemCopy.chatDelete),
                ),
            ],
          ),
      ],
    );
  }
}

class _SystemReply extends ConsumerWidget {
  const _SystemReply({required this.message, required this.view});
  final ChatMessage message;
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final ctl = ref.read(gameControllerProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (message.text.isNotEmpty)
          _Bubble(
            fromPlayer: false,
            child: Text(message.text, style: t.bodyLarge),
          ),
        for (final (i, c) in message.changes.indexed) ...[
          _gap,
          _ChangeCard(
            change: c,
            onUndo: canUndo(c, view.today.meals)
                ? () => runAction(context, () => ctl.undoChat(message.id, i))
                : null,
          ),
        ],
        for (final o in message.options) ...[
          _gap,
          _Card(
            children: [
              Text(o.text, style: t.bodyLarge),
              Text(SystemCopy.optionNumbers(o.kcal, o.proteinG), style: muted),
              if (o.why.isNotEmpty) Text(o.why, style: muted),
              _gap,
              OutlinedButton(
                onPressed: () => runAction(context, () => ctl.logOption(o)),
                child: const Text(SystemCopy.chatAte),
              ),
            ],
          ),
        ],
        if (message.swaps.isNotEmpty) ...[
          _gap,
          _Card(
            children: [
              Text(SystemCopy.fuelSwapsLabel, style: muted),
              for (final s in message.swaps) ...[
                _gap,
                Text(s.product, style: t.bodyLarge),
                if (s.why.isNotEmpty) Text(s.why, style: muted),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: AriseColors.accentGlow),
      borderRadius: BorderRadius.circular(AriseRadius.sharp),
    ),
    child: Padding(
      padding: const EdgeInsets.all(AriseSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _ChangeCard extends StatelessWidget {
  const _ChangeCard({required this.change, required this.onUndo});
  final MealChange change;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final meal = (change.after ?? change.before)!;
    final e = meal.estimate;
    return _Card(
      children: [
        Text(
          change.undone
              ? SystemCopy.chatUndone
              : switch (change.kind) {
                  ChangeKind.log => SystemCopy.chatLogged,
                  ChangeKind.correct => SystemCopy.chatCorrected,
                  ChangeKind.delete => SystemCopy.chatDeleted,
                },
          style: t.labelLarge,
        ),
        Text(meal.text, style: t.bodyLarge),
        if (e != null)
          Text(SystemCopy.fuelMeal(e.low, e.high, e.proteinG), style: muted),
        if (onUndo != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onUndo,
              child: const Text(SystemCopy.undo),
            ),
          ),
      ],
    );
  }
}

/// One-tap questions and meals.
class _Quick extends ConsumerWidget {
  const _Quick({required this.view});
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctl = ref.read(gameControllerProvider.notifier);
    Widget button(String label, Future<void> Function() action) => Padding(
      padding: const EdgeInsets.only(right: AriseSpace.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: OutlinedButton(
          onPressed: () => runAction(context, action),
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AriseSpace.lg),
      child: Row(
        children: [
          button(
            SystemCopy.chatSuggest,
            () => ctl.sendChat(SystemCopy.chatSuggest),
          ),
          for (final m in recentMeals(view.days, view.today.date))
            button(
              SystemCopy.recentMeal(m.text, m.estimate!.kcal),
              () => ctl.logAgain(m),
            ),
        ],
      ),
    );
  }
}

class _Composer extends ConsumerStatefulWidget {
  const _Composer({required this.draft});
  final TextEditingController draft;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  bool _sending = false;
  String? _error;

  Future<void> _send() async {
    final typed = widget.draft.text;
    if (_sending || typed.trim().isEmpty) return;
    if (typed.trim().length > maxChatText) {
      setState(() => _error = SystemCopy.chatTooLong);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final ctl = ref.read(gameControllerProvider.notifier);
    final saved = await runAction(context, () => ctl.sendChat(typed));
    if (!mounted) return;
    // Words typed while it was being saved stay.
    if (saved && widget.draft.text == typed) widget.draft.clear();
    setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AriseSpace.lg,
      AriseSpace.sm,
      AriseSpace.sm,
      AriseSpace.sm,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            key: const Key('chatField'),
            controller: widget.draft,
            minLines: 1,
            maxLines: MediaQuery.textScalerOf(context).scale(1) > 1.4 ? 2 : 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: SystemCopy.chatHint,
              hintMaxLines: 1,
              errorText: _error,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        IconButton(
          tooltip: SystemCopy.chatSend,
          color: AriseColors.accent,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: _sending ? null : _send,
          icon: const Icon(Icons.send),
        ),
      ],
    ),
  );
}
