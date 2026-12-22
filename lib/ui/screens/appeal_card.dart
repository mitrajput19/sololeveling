import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_message.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// "Speak to the System": the Player explains why they cannot train, the
/// System rules in its own voice, and the Player gets one follow-up word.
class AppealCard extends ConsumerStatefulWidget {
  const AppealCard({super.key, required this.view});

  final GameView view;

  @override
  ConsumerState<AppealCard> createState() => _AppealCardState();
}

class _AppealCardState extends ConsumerState<AppealCard> {
  final _text = TextEditingController();
  bool _sending = false;
  bool _silent = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send(Future<Appeal?> Function(String) action) async {
    final words = _text.text.trim();
    if (words.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _silent = false;
    });
    Appeal? result;
    final ok = await runAction(context, () async {
      result = await action(words);
    });
    if (!mounted) return;
    setState(() {
      _sending = false;
      _silent = ok && result == null;
      if (ok && result != null) _text.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctl = ref.read(gameControllerProvider.notifier);
    final t = Theme.of(context).textTheme;
    final a = widget.view.today.appeal;
    final canWrite = a == null || a.followUp == null;

    return SystemPanel(
      title: SystemCopy.appealTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (a == null)
            Text(SystemCopy.appealPrompt, style: t.bodyMedium)
          else ...[
            Text(
              a.text,
              style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
            ),
            const SizedBox(height: AriseSpace.sm),
            SystemMessage(a.reply),
            if (a.followUp != null) ...[
              const SizedBox(height: AriseSpace.md),
              Text(
                a.followUp!,
                style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
              ),
              if (a.followUpReply != null) ...[
                const SizedBox(height: AriseSpace.sm),
                SystemMessage(a.followUpReply!),
              ],
            ] else ...[
              const SizedBox(height: AriseSpace.md),
              Text(SystemCopy.appealFollowUpPrompt, style: t.labelLarge),
            ],
          ],
          if (_silent) ...[
            const SizedBox(height: AriseSpace.sm),
            const SystemMessage(SystemCopy.appealSilent),
          ],
          if (canWrite) ...[
            const SizedBox(height: AriseSpace.md),
            TextField(
              controller: _text,
              enabled: !_sending,
              maxLength: maxAppealLength,
              minLines: 2,
              maxLines: 5,
              textInputAction: TextInputAction.newline,
              decoration: const InputDecoration(
                hintText: SystemCopy.appealHint,
              ),
            ),
            const SizedBox(height: AriseSpace.sm),
            FilledButton(
              onPressed: _sending
                  ? null
                  : () => _send(a == null ? ctl.appeal : ctl.appealFollowUp),
              child: _sending
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      a == null
                          ? SystemCopy.appealSend
                          : SystemCopy.appealFollowUpButton,
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
