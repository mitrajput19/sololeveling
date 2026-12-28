import 'dart:io' show Platform;

import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/state/appearance.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/state/settings.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/fuel_card.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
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
                  const _ProfileSettings(),
                  const Divider(height: AriseSpace.xl),
                  const _WellnessSettings(),
                  const Divider(height: AriseSpace.xl),
                  if (Platform.isIOS) ...[
                    const _HealthSettings(),
                    const Divider(height: AriseSpace.xl),
                  ],
                  const _AiStatus(),
                  const Divider(height: AriseSpace.xl),
                  Text('Background', style: t.labelLarge),
                  const SizedBox(height: AriseSpace.xs),
                  Text(
                    bg == null
                        ? 'ARISE artwork. Or pick your own photo or video. '
                              'It stays on this phone.'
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
                          child: const Text('Use ARISE artwork'),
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

/// Shows whether the Gemini System is live: no key in this build, key loaded
/// but no answer yet today, or today's orders received from Gemini.
class _AiStatus extends ConsumerWidget {
  const _AiStatus();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final enabled = ref.watch(systemBrainProvider).enabled;
    final view = ref.watch(gameControllerProvider).value;
    final live = view?.today.directive != null;
    final waiting = view?.awaitingSystem ?? false;
    final (Color color, String label, String detail) = !enabled
        ? (
            AriseColors.textSecondary,
            'Offline',
            'No Gemini key in this build. Quests are rule-based.',
          )
        : live
        ? (
            AriseColors.accent,
            'Live',
            "Gemini key loaded. Today's orders came from the System.",
          )
        : waiting
        ? (
            AriseColors.gold,
            'Waiting',
            'Gemini key loaded. No answer from the System yet today.',
          )
        : (
            AriseColors.gold,
            'No answer today',
            'Gemini key loaded, but today runs on the rule-based quest.',
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('AI System', style: t.labelLarge),
            const Spacer(),
            Icon(Icons.circle, size: 10, color: color),
            const SizedBox(width: AriseSpace.xs),
            Text(label, style: t.bodyMedium?.copyWith(color: color)),
          ],
        ),
        const SizedBox(height: AriseSpace.xs),
        Text(
          detail,
          style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
        ),
        if (enabled && waiting) ...[
          const SizedBox(height: AriseSpace.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => runAction(
                context,
                ref.read(gameControllerProvider.notifier).retrySystem,
              ),
              child: const Text(SystemCopy.retrySystem),
            ),
          ),
        ],
      ],
    );
  }
}

/// "Connect Apple Health": the only place the permission is requested.
class _HealthSettings extends ConsumerWidget {
  const _HealthSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    Future<void> connect() async {
      final ok = await ref.read(healthSourceProvider).requestAccess();
      if (ok) {
        await ref.read(gameControllerProvider.notifier).refreshHealth();
      }
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            ok ? SystemCopy.healthConnected : SystemCopy.healthDenied,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(SystemCopy.healthTitle, style: t.labelLarge),
        const SizedBox(height: AriseSpace.xs),
        Text(
          SystemCopy.healthBody,
          style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
        ),
        const SizedBox(height: AriseSpace.md),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: connect,
            child: const Text(SystemCopy.healthConnect),
          ),
        ),
      ],
    );
  }
}

/// Height, age and sex for the calorie target.
class _ProfileSettings extends ConsumerWidget {
  const _ProfileSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final p = ref.watch(gameControllerProvider).value?.player.profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(SystemCopy.profileTitle, style: t.labelLarge),
        const SizedBox(height: AriseSpace.xs),
        Text(
          p == null
              ? SystemCopy.profileBody
              : '${p.heightCm.round()} cm, ${p.age}, '
                    '${p.sex == Sex.male ? SystemCopy.sexMale : SystemCopy.sexFemale}',
          style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
        ),
        const SizedBox(height: AriseSpace.md),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: () => editProfile(context, ref),
            child: const Text(SystemCopy.profileButton),
          ),
        ),
      ],
    );
  }
}

/// Water containers, eating window and water reminders.
class _WellnessSettings extends ConsumerWidget {
  const _WellnessSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final containers =
        ref.watch(waterContainersProvider).value ?? defaultWaterContainers;
    final window = ref.watch(eatingWindowProvider).value ?? defaultEatingWindow;
    final reminders = ref.watch(waterRemindersProvider);

    void setContainer(int i, WaterContainer c) {
      ref.read(waterContainersProvider.notifier).updateContainer(i, c);
    }

    Future<void> pick(bool start) async {
      final cur = start ? window.startMinutes : window.endMinutes;
      final r = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60),
      );
      if (r == null || !context.mounted) return;
      final m = r.hour * 60 + r.minute;
      final from = start ? m : window.startMinutes;
      final to = start ? window.endMinutes : m;
      if (from >= to) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text(SystemCopy.eatingWindowInvalid)),
        );
        return;
      }
      ref
          .read(eatingWindowProvider.notifier)
          .set(
            start
                ? EatingWindow(m, window.endMinutes)
                : EatingWindow(window.startMinutes, m),
          );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(SystemCopy.containersLabel, style: t.labelLarge),
        const SizedBox(height: AriseSpace.sm),
        for (var i = 0; i < containers.length; i++)
          _ContainerRow(
            key: ValueKey('container$i'),
            container: containers[i],
            onChanged: (c) => setContainer(i, c),
          ),
        const SizedBox(height: AriseSpace.sm),
        Text(SystemCopy.eatingWindowLabel, style: t.labelLarge),
        const SizedBox(height: AriseSpace.xs),
        Row(
          children: [
            OutlinedButton(
              onPressed: () => pick(true),
              child: Text(window.label.split('-').first),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AriseSpace.sm),
              child: Text('to'),
            ),
            OutlinedButton(
              onPressed: () => pick(false),
              child: Text(window.label.split('-').last),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(SystemCopy.waterRemindersToggle, style: t.bodyLarge),
          subtitle: Text(SystemCopy.waterRemindersBody, style: muted),
          value: reminders.value ?? false,
          onChanged: reminders.hasValue
              ? (v) => ref.read(waterRemindersProvider.notifier).set(v)
              : null,
        ),
      ],
    );
  }
}

/// Name and volume fields for one water container; saves on submit,
/// editing complete and focus loss.
class _ContainerRow extends StatefulWidget {
  const _ContainerRow({
    super.key,
    required this.container,
    required this.onChanged,
  });

  final WaterContainer container;
  final void Function(WaterContainer) onChanged;

  @override
  State<_ContainerRow> createState() => _ContainerRowState();
}

class _ContainerRowState extends State<_ContainerRow> {
  late final _name = TextEditingController(text: widget.container.name);
  late final _ml = TextEditingController(text: '${widget.container.ml}');

  @override
  void dispose() {
    _name.dispose();
    _ml.dispose();
    super.dispose();
  }

  void _save() {
    var name = _name.text.trim();
    var ml = int.tryParse(_ml.text.trim());
    // Revert only the invalid field to its stored value.
    if (name.isEmpty) {
      name = widget.container.name;
      _name.text = name;
    }
    if (ml == null || ml < 50 || ml > 3000) {
      ml = widget.container.ml;
      _ml.text = '$ml';
    }
    final c = WaterContainer(name, ml);
    if (c != widget.container) widget.onChanged(c);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AriseSpace.sm),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Focus(
              onFocusChange: (f) => f ? null : _save(),
              child: TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
                onEditingComplete: _save,
              ),
            ),
          ),
          const SizedBox(width: AriseSpace.md),
          Expanded(
            flex: 2,
            child: Focus(
              onFocusChange: (f) => f ? null : _save(),
              child: TextField(
                controller: _ml,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'ml'),
                onEditingComplete: _save,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
