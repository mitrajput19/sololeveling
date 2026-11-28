import 'package:arise/domain/progression.dart';
import 'dart:math' as math;

import 'package:arise/domain/system_copy.dart';
import 'package:arise/services/sound_service.dart';
import 'package:arise/state/appearance.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/effect_video.dart';
import 'package:arise/ui/widgets/system_message.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Full-screen level-up moment: gold accent, heavy haptic on open.
class LevelUpOverlay extends ConsumerStatefulWidget {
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
  ConsumerState<LevelUpOverlay> createState() => _LevelUpOverlayState();
}

class _LevelUpOverlayState extends ConsumerState<LevelUpOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    HapticFeedback.heavyImpact();
    ref.read(soundServiceProvider).play(Sfx.levelup);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_burst.isAnimating || _burst.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _burst.value = 1;
    } else {
      _burst.forward();
    }
  }

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          const Positioned.fill(child: EffectVideo('assets/video/levelup.mp4')),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _BurstPainter(_burst)),
            ),
          ),
          SafeArea(
            child: AnimatedBuilder(
              animation: _burst,
              // Short screen shake in the first 350 ms.
              builder: (_, child) {
                final k = (1 - (_burst.value / 0.25)).clamp(0.0, 1.0);
                return Transform.translate(
                  offset: Offset(math.sin(_burst.value * 90) * 8 * k, 0),
                  child: child,
                );
              },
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
          ),
        ],
      ),
    );
  }
}

/// Golden rays and sparks bursting from the centre, once.
class _BurstPainter extends CustomPainter {
  _BurstPainter(this.a) : super(repaint: a);
  final Animation<double> a;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOutCubic.transform(a.value);
    final fade = 1 - a.value;
    if (fade <= 0) return;
    final c = size.center(Offset.zero);
    final maxR = size.longestSide * 0.75;
    canvas.drawCircle(
      c,
      maxR * t,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * fade + 1
        ..color = AriseColors.gold.withValues(alpha: 0.7 * fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    final ray = Paint()
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    for (var i = 0; i < 28; i++) {
      final ang = i / 28 * 2 * math.pi + i * 0.37;
      final len = (0.35 + (i * 7 % 10) / 20) * maxR;
      final r0 = len * t * 0.55, r1 = len * t;
      ray
        ..strokeWidth = i.isEven ? 3 : 1.5
        ..color = (i % 3 == 0 ? Colors.white : AriseColors.gold).withValues(
          alpha: 0.8 * fade,
        );
      canvas.drawLine(
        c + Offset(math.cos(ang), math.sin(ang)) * r0,
        c + Offset(math.cos(ang), math.sin(ang)) * r1,
        ray,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => false;
}
