import 'package:arise/domain/progression.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_message.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Full-screen level-up moment: gold accent, heavy haptic on open.
class LevelUpOverlay extends StatefulWidget {
  const LevelUpOverlay({super.key, required this.level});

  final int level;

  static Future<void> show(BuildContext context, int level) =>
      Navigator.of(context, rootNavigator: true).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierColor: AriseColors.background.withValues(alpha: 0.92),
          pageBuilder: (_, _, _) => LevelUpOverlay(level: level),
          transitionsBuilder: (_, a, _, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );

  @override
  State<LevelUpOverlay> createState() => _LevelUpOverlayState();
}

class _LevelUpOverlayState extends State<LevelUpOverlay> {
  @override
  void initState() {
    super.initState();
    HapticFeedback.heavyImpact();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AriseSpace.xl),
            child: SystemPanel(
              title: SystemCopy.levelUpTitle,
              accent: AriseColors.gold,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${SystemCopy.level} ${widget.level}',
                    textAlign: TextAlign.center,
                    style: t.headlineMedium?.copyWith(
                      fontSize: 56,
                      color: AriseColors.gold,
                    ),
                  ),
                  const SizedBox(height: AriseSpace.lg),
                  SystemMessage(
                    SystemCopy.levelUpBody(widget.level, pointsPerLevel),
                  ),
                  const SizedBox(height: AriseSpace.xl),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AriseColors.gold,
                      foregroundColor: AriseColors.onGold,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(SystemCopy.acknowledge),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
