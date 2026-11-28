import 'dart:ui';

import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';

/// Holographic panel: blurred translucent fill, glowing border, 250 ms
/// scale/fade open animation (skipped when animations are disabled).
class SystemPanel extends StatefulWidget {
  const SystemPanel({
    super.key,
    required this.title,
    required this.child,
    this.accent,
  });

  final String title;
  final Widget child;
  final Color? accent;

  @override
  State<SystemPanel> createState() => _SystemPanelState();
}

class _SystemPanelState extends State<SystemPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOut,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent ?? AriseColors.accent;
    final radius = BorderRadius.circular(AriseRadius.sharp);
    final curved = _curved;
    final t = Theme.of(context).textTheme;
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(color: accent.withValues(alpha: 0.45), blurRadius: 18),
              BoxShadow(
                color: accent.withValues(alpha: 0.18),
                blurRadius: 48,
                spreadRadius: 2,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: CustomPaint(
                foregroundPainter: _Brackets(accent),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(
                    AriseSpace.lg,
                    AriseSpace.md,
                    AriseSpace.lg,
                    AriseSpace.lg,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: accent.withValues(alpha: 0.75),
                      width: 1,
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        accent.withValues(alpha: 0.16),
                        const Color(0xB3070C18),
                        accent.withValues(alpha: 0.08),
                      ],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              border: Border.all(color: accent),
                              borderRadius: BorderRadius.circular(3),
                              color: accent.withValues(alpha: 0.15),
                            ),
                            child: Text(
                              '!',
                              style: t.labelLarge?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w700,
                                height: 1,
                              ),
                            ),
                          ),
                          const SizedBox(width: AriseSpace.sm),
                          Expanded(
                            child: Text(
                              widget.title,
                              style: t.headlineMedium?.copyWith(
                                color: AriseColors.textPrimary,
                                shadows: [
                                  Shadow(color: accent, blurRadius: 12),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AriseSpace.sm),
                      Container(
                        height: 1,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [accent, accent.withValues(alpha: 0)],
                          ),
                        ),
                      ),
                      const SizedBox(height: AriseSpace.md),
                      widget.child,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bright HUD corner brackets.
class _Brackets extends CustomPainter {
  _Brackets(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    const l = 14.0;
    final p = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(0, l)
      ..lineTo(0, 0)
      ..lineTo(l, 0)
      ..moveTo(s.width - l, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width, l)
      ..moveTo(s.width, s.height - l)
      ..lineTo(s.width, s.height)
      ..lineTo(s.width - l, s.height)
      ..moveTo(l, s.height)
      ..lineTo(0, s.height)
      ..lineTo(0, s.height - l);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_Brackets old) => old.color != color;
}
