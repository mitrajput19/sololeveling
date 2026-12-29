import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks for height, age and sex, and stores them.
Future<void> editProfile(BuildContext context, WidgetRef ref) async {
  final ctl = ref.read(gameControllerProvider.notifier);
  final p = await showDialog<BodyProfile>(
    context: context,
    builder: (_) => _ProfileDialog(
      initial: ref.read(gameControllerProvider).value?.player.profile,
    ),
  );
  if (p == null || !context.mounted) return;
  await runAction(context, () => ctl.setProfile(p));
}

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({this.initial});
  final BodyProfile? initial;

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final _height = TextEditingController(
    text: widget.initial?.heightCm.toStringAsFixed(1),
  );
  late final _age = TextEditingController(text: widget.initial?.age.toString());
  late Sex _sex = widget.initial?.sex ?? Sex.male;
  String? _heightError, _ageError;

  @override
  void dispose() {
    _height.dispose();
    _age.dispose();
    super.dispose();
  }

  void _save() {
    final h = double.tryParse(_height.text.trim().replaceAll(',', '.'));
    final a = int.tryParse(_age.text.trim());
    // Each field is checked beside a known-good value for the other.
    final heightOk =
        h != null && BodyProfile(heightCm: h, age: 30, sex: _sex).valid;
    final ageOk =
        a != null && BodyProfile(heightCm: 170, age: a, sex: _sex).valid;
    if (heightOk && ageOk) {
      Navigator.pop(context, BodyProfile(heightCm: h, age: a, sex: _sex));
      return;
    }
    setState(() {
      _heightError = heightOk ? null : SystemCopy.heightError;
      _ageError = ageOk ? null : SystemCopy.ageError;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(SystemCopy.profileTitle),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('heightField'),
            controller: _height,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: SystemCopy.heightField,
              errorText: _heightError,
            ),
          ),
          const SizedBox(height: AriseSpace.md),
          TextField(
            key: const Key('ageField'),
            controller: _age,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: SystemCopy.ageField,
              errorText: _ageError,
            ),
          ),
          const SizedBox(height: AriseSpace.lg),
          SegmentedButton<Sex>(
            segments: const [
              ButtonSegment(value: Sex.male, label: Text(SystemCopy.sexMale)),
              ButtonSegment(
                value: Sex.female,
                label: Text(SystemCopy.sexFemale),
              ),
            ],
            selected: {_sex},
            onSelectionChanged: (s) => setState(() => _sex = s.first),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text(SystemCopy.cancel),
      ),
      FilledButton(onPressed: _save, child: const Text(SystemCopy.save)),
    ],
  );
}
