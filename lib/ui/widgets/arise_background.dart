import 'dart:io' show File, Platform;
import 'dart:math' as math;

import 'package:arise/state/appearance.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

/// Whole-app backdrop: the player's own photo/video if chosen, otherwise a
/// living "gate" — pulsing portal glow, rising mana particles, HUD grid and
/// scan lines. Colour follows [bgMoodProvider]. Static when the system asks
/// for reduced motion (and in tests).
class AriseBackground extends ConsumerWidget {
  const AriseBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mood = ref.watch(bgMoodProvider);
    final scene = ref.watch(bgSceneProvider);
    final custom = ref.watch(appearanceProvider).value?.background;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: AriseColors.background),
        if (custom == null && mood == BgMood.penalty)
          _Gate(mood: mood)
        else ...[
          if (custom == null)
            Image.asset(
              mood == BgMood.monarch
                  ? 'assets/images/bg_monarch.jpg'
                  : scene == BgScene.home
                  ? 'assets/images/bg_home.jpg'
                  : 'assets/images/bg_portal.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => _Gate(mood: mood),
            )
          else if (custom.isVideo)
            _VideoBg(path: custom.path)
          else
            Image.file(File(custom.path), fit: BoxFit.cover),
          // Darken the lower part so panels and text stay readable.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AriseColors.background.withValues(alpha: 0),
                  AriseColors.background.withValues(alpha: 0.25),
                  AriseColors.background.withValues(alpha: 0.6),
                ],
                stops: const [0, 0.5, 1],
              ),
            ),
          ),
          // Living layer over the artwork: rising particles + scan line.
          _Gate(mood: mood, overlayOnly: true),
        ],
        child,
      ],
    );
  }
}

/// (glow, deep) colours per mood.
(Color, Color) _palette(BgMood m) => switch (m) {
  BgMood.system => (AriseColors.accent, const Color(0xFF1E2A8A)),
  BgMood.penalty => (AriseColors.danger, const Color(0xFF7A0A1E)),
  BgMood.monarch => (const Color(0xFF9B5CFF), const Color(0xFF2A0A4A)),
};

class _Gate extends StatefulWidget {
  const _Gate({required this.mood, this.overlayOnly = false});
  final BgMood mood;
  final bool overlayOnly;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> with SingleTickerProviderStateMixin {
  static final bool _inTest = Platform.environment.containsKey('FLUTTER_TEST');
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 20),
  );
  final _particles = List.generate(46, (i) => _Particle(math.Random(i)));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = _inTest || MediaQuery.disableAnimationsOf(context);
    if (still) {
      _c.stop();
      _c.value = 0.3;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (glow, deep) = _palette(widget.mood);
    return RepaintBoundary(
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: glow),
        duration: const Duration(milliseconds: 800),
        builder: (_, g, _) => TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: deep),
          duration: const Duration(milliseconds: 800),
          builder: (_, d, _) => CustomPaint(
            painter: _GatePainter(
              _c,
              g ?? glow,
              d ?? deep,
              _particles,
              overlayOnly: widget.overlayOnly,
            ),
          ),
        ),
      ),
    );
  }
}

class _Particle {
  _Particle(math.Random r)
    : x = r.nextDouble(),
      phase = r.nextDouble(),
      speed = 0.5 + r.nextDouble(),
      size = 0.8 + r.nextDouble() * 2.2,
      drift = r.nextDouble() * 2 - 1;
  final double x, phase, speed, size, drift;
}

class _GatePainter extends CustomPainter {
  _GatePainter(
    this.anim,
    this.glow,
    this.deep,
    this.particles, {
    this.overlayOnly = false,
  }) : super(repaint: anim);

  final bool overlayOnly;

  final Animation<double> anim;
  final Color glow, deep;
  final List<_Particle> particles;

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value;
    final w = size.width, h = size.height;
    final pulse = 0.5 + 0.5 * math.sin(t * 2 * math.pi * 4);

    if (!overlayOnly) {
      // Full-screen colour wash: mood colour at the top, deep tone at the
      // bottom — never plain black.
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(AriseColors.background, deep, 0.75)!,
              Color.lerp(AriseColors.background, deep, 0.35)!,
              Color.lerp(AriseColors.background, deep, 0.5)!,
            ],
            stops: const [0, 0.55, 1],
          ).createShader(Offset.zero & size),
      );

      // Drifting aurora clouds.
      void cloud(double cx, double cy, double rad, Color col, double a) {
        final o = Offset(cx, cy);
        canvas.drawCircle(
          o,
          rad,
          Paint()
            ..shader = RadialGradient(
              colors: [
                col.withValues(alpha: a),
                col.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromCircle(center: o, radius: rad)),
        );
      }

      final ang = t * 2 * math.pi;
      cloud(
        w * (0.2 + 0.15 * math.sin(ang)),
        h * (0.7 + 0.05 * math.cos(ang)),
        w * 0.8,
        deep,
        0.55,
      );
      cloud(
        w * (0.85 - 0.12 * math.cos(ang * 2)),
        h * (0.55 + 0.08 * math.sin(ang)),
        w * 0.7,
        glow,
        0.30,
      );
      cloud(w * (0.5 + 0.2 * math.sin(ang * 3)), h * 0.95, w * 0.6, glow, 0.14);

      // The gate: a rotating, pulsing ring of light.
      final center = Offset(w / 2, h * 0.32);
      final r = math.min(w, h) * (0.34 + 0.015 * pulse);
      canvas.drawCircle(
        center,
        r * 1.6,
        Paint()
          ..shader = RadialGradient(
            colors: [
              glow.withValues(alpha: 0.35 + 0.15 * pulse),
              glow.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: r * 1.6)),
      );
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(t * 2 * math.pi);
      final ring = Rect.fromCircle(center: Offset.zero, radius: r);
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
          ..shader = SweepGradient(
            colors: [
              glow.withValues(alpha: 0),
              glow.withValues(alpha: 0.9),
              Colors.white.withValues(alpha: 0.8),
              glow.withValues(alpha: 0),
              deep.withValues(alpha: 0.8),
              glow.withValues(alpha: 0),
            ],
          ).createShader(ring),
      );
      canvas.rotate(-t * 4 * math.pi);
      canvas.drawCircle(
        Offset.zero,
        r * 0.82,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = SweepGradient(
            colors: [
              glow.withValues(alpha: 0.5),
              glow.withValues(alpha: 0),
              glow.withValues(alpha: 0.5),
              glow.withValues(alpha: 0),
            ],
          ).createShader(ring),
      );
      canvas.restore();

      // HUD grid, fading downward.
      final grid = Paint()
        ..color = glow.withValues(alpha: 0.09)
        ..strokeWidth = 1;
      for (double x = 0; x < w; x += 32) {
        canvas.drawLine(Offset(x, 0), Offset(x, h), grid);
      }
      for (double y = (t * 640) % 32; y < h; y += 32) {
        canvas.drawLine(Offset(0, y), Offset(w, y), grid);
      }
    }
    // Rising mana particles.
    final dot = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    for (final p in particles) {
      final prog = (p.phase + t * p.speed * 3) % 1.0;
      final y = h * (1.05 - prog * 1.1);
      final x = w * p.x + math.sin(prog * 6 + p.drift * 3) * 18 * p.drift;
      final a = math.sin(prog * math.pi) * 0.8;
      dot.color = (p.drift > 0.6 ? Colors.white : glow).withValues(alpha: a);
      canvas.drawCircle(Offset(x, y), p.size, dot);
    }

    // Sweeping scan line.
    final sy = h * ((t * 3) % 1.0);
    canvas.drawRect(
      Rect.fromLTWH(0, sy - 40, w, 40),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [glow.withValues(alpha: 0), glow.withValues(alpha: 0.12)],
        ).createShader(Rect.fromLTWH(0, sy - 40, w, 40)),
    );
  }

  @override
  bool shouldRepaint(_GatePainter old) => old.glow != glow || old.deep != deep;
}

class _VideoBg extends StatefulWidget {
  const _VideoBg({required this.path});
  final String path;

  @override
  State<_VideoBg> createState() => _VideoBgState();
}

class _VideoBgState extends State<_VideoBg> {
  late VideoPlayerController _v;

  @override
  void initState() {
    super.initState();
    _init();
  }

  void _init() {
    _v =
        VideoPlayerController.file(
            File(widget.path),
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          )
          ..initialize()
              .then((_) {
                if (!mounted) return;
                _v
                  ..setLooping(true)
                  ..setVolume(0)
                  ..play();
                setState(() {});
              })
              .catchError((Object e) {
                debugPrint('video bg failed: $e');
              });
  }

  @override
  void didUpdateWidget(_VideoBg old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _v.dispose();
      _init();
    }
  }

  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_v.value.isInitialized) return const SizedBox.shrink();
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: _v.value.size.width,
        height: _v.value.size.height,
        child: VideoPlayer(_v),
      ),
    );
  }
}
