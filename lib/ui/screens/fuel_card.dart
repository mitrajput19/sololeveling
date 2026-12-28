import 'package:arise/domain/burn.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Today's meals against the calorie target, and what to eat next.
class FuelCard extends ConsumerStatefulWidget {
  const FuelCard({super.key, required this.view});
  final GameView view;

  @override
  ConsumerState<FuelCard> createState() => _FuelCardState();
}

class _FuelCardState extends ConsumerState<FuelCard> {
  bool _asking = false;

  GameController get _ctl => ref.read(gameControllerProvider.notifier);

  Future<void> _write([Meal? meal]) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _MealDialog(initial: meal?.text),
    );
    if (text == null || !mounted) return;
    await runAction(
      context,
      () => meal == null ? _ctl.addMeal(text) : _ctl.editMeal(meal.id, text),
    );
  }

  Future<void> _suggest() async {
    setState(() => _asking = true);
    var answered = true;
    await runAction(context, () async => answered = await _ctl.suggestFood());
    if (!mounted) return;
    setState(() => _asking = false);
    if (!answered) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text(SystemCopy.fuelNoAnswer)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final v = widget.view;
    final day = v.today;
    final weight = latestWeightKg(v.player.bodyChecks);
    final target = kcalTarget(
      profile: v.player.profile,
      weightKg: weight,
      today: day.date,
    );
    final eaten = eatenKcal(day.meals);
    final burn = dayBurn(
      day,
      profile: v.player.profile,
      weightKg: weight,
      health: v.todayHealth,
    );
    return SystemPanel(
      title: SystemCopy.fuelTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(SystemCopy.fuelTotal(eaten, target), style: t.headlineSmall),
          const SizedBox(height: AriseSpace.xs),
          if (target != null) ...[
            LinearProgressIndicator(
              value: (eaten / target).clamp(0.0, 1.0),
              minHeight: 8,
              color: eaten > target ? AriseColors.gold : null,
            ),
            const SizedBox(height: AriseSpace.sm),
            Text(SystemCopy.fuelLeft(eaten, target), style: t.bodyLarge),
          ] else if (v.player.profile == null) ...[
            Text(SystemCopy.fuelNeedsProfile, style: muted),
            const SizedBox(height: AriseSpace.sm),
            OutlinedButton(
              onPressed: () => editProfile(context, ref),
              child: const Text(SystemCopy.profileButton),
            ),
          ] else
            Text(SystemCopy.fuelNeedsWeight, style: muted),
          Text(
            SystemCopy.fuelProtein(
              eatenProteinG(day.meals),
              weight == null ? null : proteinTargetG(weight),
            ),
            style: muted,
          ),
          if (burn != null)
            Text(
              SystemCopy.dayBurn(burn.total, burn.workout, burn.steps),
              style: muted,
            ),
          const SizedBox(height: AriseSpace.md),
          if (day.meals.isEmpty) Text(SystemCopy.fuelEmpty, style: muted),
          for (final m in day.meals)
            _MealRow(
              key: ValueKey(m.id),
              meal: m,
              estimating: v.estimatingMeals.contains(m.id),
              onEdit: () => _write(m),
              onDelete: () => runAction(context, () => _ctl.deleteMeal(m.id)),
            ),
          if (day.fuelAdvice != null) ...[
            const SizedBox(height: AriseSpace.md),
            Text(day.fuelAdvice!, style: t.bodyLarge),
          ],
          if (day.fuelSwaps.isNotEmpty) ...[
            const SizedBox(height: AriseSpace.md),
            Text(SystemCopy.fuelSwapsLabel, style: t.labelLarge),
            for (final s in day.fuelSwaps)
              Padding(
                padding: const EdgeInsets.only(top: AriseSpace.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.product, style: t.bodyLarge),
                    if (s.why.isNotEmpty) Text(s.why, style: muted),
                  ],
                ),
              ),
          ],
          const SizedBox(height: AriseSpace.lg),
          FilledButton(
            onPressed: _write,
            child: const Text(SystemCopy.fuelLog),
          ),
          if (ref.watch(systemBrainProvider).enabled) ...[
            const SizedBox(height: AriseSpace.sm),
            OutlinedButton(
              onPressed: _asking ? null : _suggest,
              child: Text(
                _asking ? SystemCopy.fuelEstimating : SystemCopy.fuelSuggest,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MealRow extends StatelessWidget {
  const _MealRow({
    super.key,
    required this.meal,
    required this.estimating,
    required this.onEdit,
    required this.onDelete,
  });

  final Meal meal;
  final bool estimating;
  final VoidCallback onEdit, onDelete;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final e = meal.estimate;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                meal.text,
                style: t.bodyLarge,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                e != null
                    ? SystemCopy.fuelMeal(e.low, e.high, e.proteinG)
                    : estimating
                    ? SystemCopy.fuelEstimating
                    : SystemCopy.fuelUncounted,
                style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: SystemCopy.fuelEdit,
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined),
        ),
        IconButton(
          tooltip: SystemCopy.fuelDelete,
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    );
  }
}

class _MealDialog extends StatefulWidget {
  const _MealDialog({this.initial});
  final String? initial;

  @override
  State<_MealDialog> createState() => _MealDialogState();
}

class _MealDialogState extends State<_MealDialog> {
  late final _text = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final t = _text.text.trim();
    if (t.isEmpty || t.length > maxMealTextLength) {
      setState(() => _error = SystemCopy.fuelFieldError);
      return;
    }
    Navigator.pop(context, t);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.initial == null ? SystemCopy.fuelLog : SystemCopy.fuelEdit,
    ),
    content: TextField(
      key: const Key('mealField'),
      controller: _text,
      autofocus: true,
      minLines: 2,
      maxLines: 4,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: SystemCopy.fuelField,
        hintText: SystemCopy.fuelHint,
        errorText: _error,
        errorMaxLines: 2,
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
