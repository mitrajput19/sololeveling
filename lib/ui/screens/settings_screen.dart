import 'package:arise/domain/system_copy.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/state/appearance.dart';
import 'package:arise/state/settings.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final awakening = ref.watch(awakeningReminderProvider);
    final account = ref.watch(accountLabelProvider);
    final look = ref.watch(appearanceProvider);
    final lookNotifier = ref.read(appearanceProvider.notifier);
    final bg = look.value?.background;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AriseSpace.lg),
          children: [
            SystemPanel(
              title: SystemCopy.settingsTitle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(SystemCopy.awakeningToggle, style: t.bodyLarge),
                    subtitle: Text(
                      SystemCopy.awakening.body,
                      style: t.bodyMedium?.copyWith(
                        color: AriseColors.textSecondary,
                      ),
                    ),
                    value: awakening.value ?? true,
                    onChanged: awakening.hasValue
                        ? (v) => ref
                              .read(awakeningReminderProvider.notifier)
                              .set(v)
                        : null,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('System sounds', style: t.bodyLarge),
                    subtitle: Text(
                      'Chimes, alarms and level-up effects. '
                      'Follows the silent switch.',
                      style: muted,
                    ),
                    value: look.value?.sound ?? true,
                    onChanged: look.hasValue ? lookNotifier.setSound : null,
                  ),
                  const Divider(height: AriseSpace.xl),
                  Text('Background', style: t.labelLarge),
                  const SizedBox(height: AriseSpace.xs),
                  Text(
                    bg == null
                        ? 'The Gate (animated). Or pick your own photo or '
                              'video. It stays on this phone.'
                        : bg.isVideo
                        ? 'Your video'
                        : 'Your photo',
                    style: muted,
                  ),
                  const SizedBox(height: AriseSpace.md),
                  Wrap(
                    spacing: AriseSpace.sm,
                    runSpacing: AriseSpace.sm,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => runAction(
                          context,
                          () => lookNotifier.pick(video: false),
                        ),
                        icon: const Icon(Icons.image_outlined),
                        label: const Text('Photo'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => runAction(
                          context,
                          () => lookNotifier.pick(video: true),
                        ),
                        icon: const Icon(Icons.movie_outlined),
                        label: const Text('Video'),
                      ),
                      if (bg != null)
                        TextButton(
                          onPressed: () =>
                              runAction(context, lookNotifier.clearBackground),
                          child: const Text('Use the Gate'),
                        ),
                    ],
                  ),
                  if (account != null) ...[
                    const Divider(height: AriseSpace.xl),
                    Text(
                      SystemCopy.account,
                      style: t.labelLarge?.copyWith(
                        color: AriseColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AriseSpace.xs),
                    Text(account, style: t.bodyLarge),
                  ],
                  const SizedBox(height: AriseSpace.xl),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AriseColors.danger),
                    ),
                    onPressed: () => runAction(
                      context,
                      () => ref.read(authServiceProvider).signOut(),
                    ),
                    icon: const Icon(Icons.logout),
                    label: const Text(SystemCopy.signOut),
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
