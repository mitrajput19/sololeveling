import 'package:arise/core/local_date.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/chat/chat_cards.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _gap = SizedBox(height: AriseSpace.sm);

/// Below this height (keyboard open) only messages and the text box fit.
const _roomForQuick = 360.0;

/// The conversation with the System: ask, report, take up its offers. The
/// same on its own page and on the Food page.
class SystemChat extends ConsumerStatefulWidget {
  const SystemChat({
    super.key,
    required this.view,
    required this.draft,
    required this.page,
    this.about,
  });
  final GameView view;

  /// Owned by the page, so switching tabs there keeps unsent words.
  final TextEditingController draft;

  /// Where the Player is, for the starters and for the System.
  final ChatPage page;

  /// The day or exercise that page showed.
  final String? about;

  @override
  ConsumerState<SystemChat> createState() => _SystemChatState();
}

/// One row: a message, or the date above an earlier day (no message).
typedef _Row = ({ChatMessage? message, LocalDate? day, bool readOnly});

class _SystemChatState extends ConsumerState<SystemChat> {
  bool _earlier = false;

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final t = Theme.of(context).textTheme;
    final today = view.today.date;
    final recent = <_Row>[];
    for (var i = mealRetryDays; i > 0; i--) {
      final d = today.addDays(-i);
      for (final m in _stillOpen(view.days[d], today)) {
        recent.add((message: m, day: d, readOnly: false));
      }
    }
    for (final m in view.today.chat) {
      recent.add((message: m, day: null, readOnly: false));
    }
    final shown = {for (final r in recent) r.message!.id};
    final earlier = <_Row>[
      for (final d in view.days.keys.toList()..sort((a, b) => a.compareTo(b)))
        if (d.compareTo(today) < 0)
          if ([
                for (final m in view.days[d]!.chat)
                  if (!shown.contains(m.id)) m,
              ]
              case final old when old.isNotEmpty) ...[
            (message: null, day: d, readOnly: true),
            for (final m in old) (message: m, day: null, readOnly: true),
          ],
    ];
    final rows = [if (_earlier) ...earlier, ...recent];
    final newest = recent.lastOrNull?.message;
    final more = earlier.isNotEmpty && !_earlier;
    final earlierButton = Center(
      child: TextButton(
        onPressed: () => setState(() => _earlier = true),
        child: const Text(SystemCopy.chatEarlier),
      ),
    );

    Widget row(_Row r) {
      final m = r.message;
      if (m == null) {
        return Text(
          SystemCopy.shortDate(r.day!),
          textAlign: TextAlign.center,
          style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
        );
      }
      return m.fromPlayer
          ? _PlayerMessage(
              message: m,
              view: view,
              day: r.day,
              readOnly: r.readOnly,
            )
          : Semantics(
              container: true,
              liveRegion: m.id == newest?.id,
              child: _SystemReply(
                message: m,
                view: view,
                // Cards and undo belong to the day they were made for.
                readOnly: r.readOnly || r.day != null,
              ),
            );
    }

    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: rows.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(AriseSpace.lg),
                    children: [
                      if (more) earlierButton,
                      Text(
                        widget.page == ChatPage.food
                            ? SystemCopy.chatIntro
                            : SystemCopy.chatIntroAll,
                        style: t.bodyLarge,
                      ),
                    ],
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(AriseSpace.lg),
                    itemCount: rows.length + (more ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i == rows.length) return earlierButton;
                      final r = rows[rows.length - 1 - i];
                      return Padding(
                        key: ValueKey(r.message?.id ?? r.day!.toKey()),
                        padding: const EdgeInsets.only(top: AriseSpace.md),
                        child: row(r),
                      );
                    },
                  ),
          ),
          if (box.maxHeight >=
              _roomForQuick * MediaQuery.textScalerOf(context).scale(1))
            _Quick(view: view, page: widget.page, about: widget.about),
          _Composer(
            draft: widget.draft,
            page: widget.page,
            about: widget.about,
          ),
        ],
      ),
    );
  }
}

/// What of an earlier [day] still matters today: messages waiting for an
/// answer (they hold up the ones after them), and those answered only today,
/// so a meal is never logged unseen.
List<ChatMessage> _stillOpen(DayRecord? day, LocalDate today) {
  final chat = day?.chat ?? const <ChatMessage>[];
  bool late(ChatMessage m) => !m.fromPlayer && gameDay(m.at) == today;
  return [
    for (final (i, m) in chat.indexed)
      if (m.pending ||
          late(m) ||
          (m.fromPlayer && i + 1 < chat.length && late(chat[i + 1])))
        m,
  ];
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
  const _PlayerMessage({
    required this.message,
    required this.view,
    this.day,
    this.readOnly = false,
  });
  final bool readOnly;
  final ChatMessage message;
  final GameView view;

  /// Set when it was sent on an earlier day.
  final LocalDate? day;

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
        if (day != null)
          Text(
            SystemCopy.chatForDay(day!),
            textAlign: TextAlign.end,
            style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
          ),
        if (message.pending && !readOnly)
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
  const _SystemReply({
    required this.message,
    required this.view,
    required this.readOnly,
  });
  final bool readOnly;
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
          ChangeCard(
            change: c,
            onUndo: !readOnly && canUndo(c, view.today.meals)
                ? () => runAction(context, () => ctl.undoChat(message.id, i))
                : null,
          ),
        ],
        for (final (i, e) in message.entries.indexed) ...[
          _gap,
          EntryCard(
            entry: e,
            onUndo: !readOnly && GameController.canUndoEntry(e, view)
                ? () => runAction(context, () => ctl.undoEntry(message.id, i))
                : null,
          ),
        ],
        for (final (i, o) in message.offers.indexed) ...[
          _gap,
          OfferCard(
            messageId: message.id,
            index: i,
            offer: o,
            view: view,
            readOnly: readOnly,
          ),
        ],
        for (final o in message.options) ...[
          _gap,
          ChatCard(
            children: [
              Text(o.text, style: t.bodyLarge),
              Text(SystemCopy.optionNumbers(o.kcal, o.proteinG), style: muted),
              if (o.why.isNotEmpty) Text(o.why, style: muted),
              if (!readOnly) ...[_gap, AteButton(option: o, view: view)],
            ],
          ),
        ],
        if (message.swaps.isNotEmpty) ...[
          _gap,
          ChatCard(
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

/// One-tap questions and meals.
class _Quick extends ConsumerWidget {
  const _Quick({required this.view, required this.page, this.about});
  final String? about;
  final ChatPage page;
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
          for (final q in SystemCopy.chatStarters(page))
            button(q, () => ctl.sendChat(q, page: page, about: about)),
          if (page == ChatPage.food)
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
  const _Composer({required this.draft, required this.page, this.about});
  final String? about;
  final ChatPage page;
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
    final saved = await runAction(
      context,
      () => ctl.sendChat(typed, page: widget.page, about: widget.about),
    );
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
            maxLines: switch (MediaQuery.textScalerOf(context).scale(1)) {
              > 2.2 => 1,
              > 1.4 => 2,
              _ => 4,
            },
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: widget.page == ChatPage.food
                  ? SystemCopy.chatHint
                  : SystemCopy.chatHintAll,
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
