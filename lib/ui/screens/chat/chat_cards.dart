import 'package:arise/domain/chat.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/quest_start.dart';
import 'package:arise/ui/screens/appeal_screen.dart';
import 'package:arise/ui/screens/body/body_screen.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/food/food_screen.dart';
import 'package:arise/ui/screens/steps_screen.dart';
import 'package:arise/ui/screens/training/training_screen.dart';
import 'package:arise/ui/screens/water/water_screen.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Logs an option once; offered again when that meal is undone or deleted.
class AteButton extends ConsumerStatefulWidget {
  const AteButton({super.key, required this.option, required this.view});
  final MealOption option;
  final GameView view;

  @override
  ConsumerState<AteButton> createState() => _AteButtonState();
}

class _AteButtonState extends ConsumerState<AteButton> {
  bool _saving = false;

  bool _eaten(GameView v) => v.today.meals.any(
    (m) => m.text == widget.option.text && m.estimate == widget.option.estimate,
  );

  Future<void> _log() async {
    // Read now: a second tap can come before the button is redrawn.
    final now = ref.read(gameControllerProvider).value ?? widget.view;
    if (_saving || _eaten(now)) return;
    setState(() => _saving = true);
    final ctl = ref.read(gameControllerProvider.notifier);
    await runAction(context, () => ctl.logOption(widget.option));
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final eaten = _eaten(widget.view);
    return OutlinedButton(
      onPressed: eaten || _saving ? null : _log,
      child: Text(eaten ? SystemCopy.chatAteDone : SystemCopy.chatAte),
    );
  }
}

/// The frame of everything under a reply.
class ChatCard extends StatelessWidget {
  const ChatCard({super.key, required this.children});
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

/// A meal logged, corrected or removed.
class ChangeCard extends StatelessWidget {
  const ChangeCard({super.key, required this.change, required this.onUndo});
  final MealChange change;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final meal = (change.after ?? change.before)!;
    final e = meal.estimate;
    return ChatCard(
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
        if (onUndo != null) _Undo(onUndo!),
      ],
    );
  }
}

class _Undo extends StatelessWidget {
  const _Undo(this.onUndo);
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: TextButton(onPressed: onUndo, child: const Text(SystemCopy.undo)),
  );
}

/// A drink or weight that was logged.
class EntryCard extends StatelessWidget {
  const EntryCard({super.key, required this.entry, required this.onUndo});
  final ChatEntry entry;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final drink = entry.drink;
    return ChatCard(
      children: [
        Text(
          entry.undone ? SystemCopy.chatUndone : SystemCopy.chatLogged,
          style: t.labelLarge,
        ),
        Text(
          drink != null
              ? SystemCopy.chatDrinkLine(drink.container, drink.ml)
              : SystemCopy.kilos(entry.weightKg!),
          style: t.bodyLarge,
        ),
        if (onUndo != null) _Undo(onUndo!),
      ],
    );
  }
}

/// A change to the plan. Nothing happens until it is tapped.
class OfferCard extends ConsumerStatefulWidget {
  const OfferCard({
    super.key,
    required this.messageId,
    required this.index,
    required this.offer,
    required this.view,
    required this.readOnly,
  });
  final String messageId;
  final int index;
  final ChatOffer offer;
  final GameView view;

  /// On an earlier day.
  final bool readOnly;

  @override
  ConsumerState<OfferCard> createState() => _OfferCardState();
}

class _OfferCardState extends ConsumerState<OfferCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    await action();
    if (mounted) setState(() => _busy = false);
  }

  void _take() {
    final ctl = ref.read(gameControllerProvider.notifier);
    Future<bool> take() => ctl.takeOffer(widget.messageId, widget.index);
    switch (widget.offer.kind) {
      case OfferKind.openPage:
        openPage(context, pageFor(widget.offer.page!));
      case OfferKind.newOrders:
        _run(() => askNewOrders(context, ref, take));
      case OfferKind.shorter:
      case OfferKind.heavyTomorrow:
      case OfferKind.target:
        _run(() => runAction(context, take));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final o = widget.offer;
    final v = widget.view;
    final asking =
        o.kind == OfferKind.newOrders && ref.watch(questGuardProvider);
    final suggestion = v.player.targetSuggestion;
    // Answered on the Food page, or replaced by a newer one.
    final gone =
        o.kind == OfferKind.target &&
        !(suggestion != null &&
            suggestion.fromChat &&
            !suggestion.answered &&
            suggestion.kcal == o.kcal);
    final open = o.state == OfferState.open && !widget.readOnly && !gone;
    final cost = !open
        ? null
        : SystemCopy.offerCost(
            o.kind,
            GameController.offersLeft(o.kind, v.today, v.days, v.player),
          );
    final ctl = ref.read(gameControllerProvider.notifier);
    return ChatCard(
      children: [
        Text(
          o.kind == OfferKind.openPage
              ? SystemCopy.pageName(o.page!)
              : SystemCopy.offerTitle(o.kind),
          style: t.labelLarge,
        ),
        if (o.kcal != null)
          Text(
            open
                ? SystemCopy.targetChange(suggestion!.from, o.kcal!)
                : SystemCopy.offerKcal(o.kcal!),
            style: t.bodyLarge,
          ),
        if (o.note.isNotEmpty) Text(o.note, style: t.bodyLarge),
        if (cost != null) Text(cost, style: muted),
        if (asking && open)
          Text(SystemCopy.askingSystem, style: muted)
        else if (open) ...[
          const SizedBox(height: AriseSpace.sm),
          Wrap(
            spacing: AriseSpace.sm,
            runSpacing: AriseSpace.sm,
            children: [
              OutlinedButton(
                onPressed: _busy ? null : _take,
                child: Text(
                  o.kind == OfferKind.openPage
                      ? SystemCopy.offerOpen(o.page!)
                      : SystemCopy.offerTake(o.kind),
                ),
              ),
              if (o.kind != OfferKind.openPage)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => runAction(
                            context,
                            () => ctl.dismissOffer(
                              widget.messageId,
                              widget.index,
                            ),
                          ),
                        ),
                  child: const Text(SystemCopy.offerNotNow),
                ),
            ],
          ),
        ] else if (o.state == OfferState.taken)
          Text(SystemCopy.offerTaken, style: muted)
        else if (o.state == OfferState.dismissed)
          Text(SystemCopy.offerNotNow, style: muted)
        else if (o.kind != OfferKind.openPage)
          Text(SystemCopy.offerClosed, style: muted),
      ],
    );
  }
}

/// The page a card opens.
Widget pageFor(ChatPage p) => switch (p) {
  ChatPage.food => const FoodScreen(),
  ChatPage.water => const WaterScreen(),
  ChatPage.body => const BodyScreen(),
  ChatPage.steps => const StepsScreen(),
  ChatPage.appeal => const AppealScreen(),
  _ => const TrainingScreen(),
};
