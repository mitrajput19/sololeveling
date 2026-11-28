import 'package:flutter/material.dart';

/// Typewriter-style System text; full text immediately when animations
/// are disabled.
class SystemMessage extends StatefulWidget {
  const SystemMessage(this.text, {super.key});

  final String text;

  @override
  State<SystemMessage> createState() => _SystemMessageState();
}

class _SystemMessageState extends State<SystemMessage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 30 * widget.text.length),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context) || widget.text.isEmpty) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void didUpdateWidget(SystemMessage old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    _c.duration = Duration(milliseconds: 30 * widget.text.length);
    if (MediaQuery.disableAnimationsOf(context) || widget.text.isEmpty) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final n = (widget.text.length * _c.value).round();
        return Text(
          widget.text.substring(0, n),
          style: Theme.of(context).textTheme.labelLarge,
        );
      },
    );
  }
}
