import 'package:arise/domain/system_copy.dart';
import 'package:arise/services/auth_service.dart';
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
                    subtitle: Text(SystemCopy.awakening.body,
                        style: t.bodyMedium
                            ?.copyWith(color: AriseColors.textSecondary)),
                    value: awakening.value ?? true,
                    onChanged: awakening.hasValue
                        ? (v) => ref
                            .read(awakeningReminderProvider.notifier)
                            .set(v)
                        : null,
                  ),
                  if (account != null) ...[
                    const Divider(height: AriseSpace.xl),
                    Text(SystemCopy.account,
                        style: t.labelLarge
                            ?.copyWith(color: AriseColors.textSecondary)),
                    const SizedBox(height: AriseSpace.xs),
                    Text(account, style: t.bodyLarge),
                  ],
                  const SizedBox(height: AriseSpace.xl),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AriseColors.danger),
                    ),
                    onPressed: () => runAction(
                        context, () => ref.read(authServiceProvider).signOut()),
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
