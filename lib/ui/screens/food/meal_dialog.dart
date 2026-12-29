import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:flutter/material.dart';

/// Asks what was eaten; null when cancelled.
Future<String?> showMealDialog(BuildContext context, {String? initial}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _MealDialog(initial: initial),
    );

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
