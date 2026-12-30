import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A number within the limits, with a comma or a point; else null.
double? _number(String text, double min, double max) {
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  return v == null || !v.isFinite || v < min || v > max ? null : v;
}

/// Asks for today's weight and saves it.
Future<void> weighIn(
  BuildContext context,
  WidgetRef ref, {
  double? todayKg,
}) async {
  final ctl = ref.read(gameControllerProvider.notifier);
  final r = await showDialog<_Entry>(
    context: context,
    builder: (_) => _BodyDialog(weightKg: todayKg, weightOnly: true),
  );
  if (r == null || !context.mounted) return;
  await runAction(context, () => ctl.addWeighIn(r.weightKg));
}

/// Asks for waist, weight and the belly question, and saves the check.
/// [current] is today's check when it is being corrected.
Future<void> recordBodyCheck(
  BuildContext context,
  WidgetRef ref, {
  BodyCheck? current,
  double? averageKg,
}) async {
  final ctl = ref.read(gameControllerProvider.notifier);
  final r = await showDialog<_Entry>(
    context: context,
    builder: (_) => _BodyDialog(
      waistCm: current?.waistCm,
      weightKg: current?.weightKg ?? averageKg,
      belly: current?.bellyVisible,
    ),
  );
  if (r == null || !context.mounted) return;
  await runAction(
    context,
    () => ctl.addBodyCheck(r.waistCm!, r.weightKg, bellyVisible: r.belly),
  );
}

typedef _Entry = ({double? waistCm, double weightKg, bool? belly});

/// Stays open until the numbers make sense.
class _BodyDialog extends StatefulWidget {
  const _BodyDialog({
    this.waistCm,
    this.weightKg,
    this.belly,
    this.weightOnly = false,
  });
  final double? waistCm, weightKg;
  final bool? belly;
  final bool weightOnly;

  @override
  State<_BodyDialog> createState() => _BodyDialogState();
}

class _BodyDialogState extends State<_BodyDialog> {
  late final _waist = TextEditingController(
    text: widget.waistCm?.toStringAsFixed(1),
  );
  late final _weight = TextEditingController(
    text: widget.weightKg?.toStringAsFixed(1),
  );
  late bool? _belly = widget.belly;
  bool _invalid = false;

  @override
  void dispose() {
    _waist.dispose();
    _weight.dispose();
    super.dispose();
  }

  void _save() {
    final waist = _number(_waist.text, minWaistCm, maxWaistCm);
    final weight = _number(_weight.text, minWeightKg, maxWeightKg);
    if (weight == null || (waist == null && !widget.weightOnly)) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop(context, (waistCm: waist, weightKg: weight, belly: _belly));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const numeric = TextInputType.numberWithOptions(decimal: true);
    return AlertDialog(
      scrollable: true,
      title: Text(
        widget.weightOnly ? SystemCopy.weighIn : SystemCopy.bodyCheckTitle,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.weightOnly) ...[
            TextField(
              key: const Key('waistField'),
              controller: _waist,
              autofocus: true,
              keyboardType: numeric,
              decoration: const InputDecoration(
                labelText: SystemCopy.waistField,
              ),
            ),
            const SizedBox(height: AriseSpace.md),
          ],
          TextField(
            key: const Key('weightField'),
            controller: _weight,
            autofocus: widget.weightOnly,
            keyboardType: numeric,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
              labelText: SystemCopy.weightField,
            ),
          ),
          if (!widget.weightOnly) ...[
            const SizedBox(height: AriseSpace.lg),
            Text(SystemCopy.bellyQuestion, style: t.bodyLarge),
            const SizedBox(height: AriseSpace.sm),
            Wrap(
              spacing: AriseSpace.sm,
              children: [
                for (final (label, value) in [
                  (SystemCopy.yes, true),
                  (SystemCopy.no, false),
                  (SystemCopy.skip, null),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _belly == value,
                    onSelected: (_) => setState(() => _belly = value),
                  ),
              ],
            ),
          ],
          if (_invalid) ...[
            const SizedBox(height: AriseSpace.md),
            Semantics(
              liveRegion: true,
              child: Text(
                widget.weightOnly
                    ? SystemCopy.weightLimits
                    : SystemCopy.bodyCheckInvalid,
                style: t.bodyMedium?.copyWith(color: AriseColors.gold),
              ),
            ),
          ],
        ],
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
}
