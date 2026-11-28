import 'package:arise/domain/models.dart';
import 'package:arise/services/sound_service.dart';
import 'package:arise/state/appearance.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/effect_video.dart';
import 'package:arise/ui/widgets/system_message.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _violet = Color(0xFF9B5CFF);

/// Full-screen rank-up moment: shadow smoke rising, violet System window.
class RankUpOverlay extends ConsumerStatefulWidget {
  const RankUpOverlay({super.key, required this.rank});

  final Rank rank;

  static Future<void> show(BuildContext context, Rank rank) =>
      Navigator.of(context, rootNavigator: true).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierColor: AriseColors.background.withValues(alpha: 0.94),
          pageBuilder: (_, _, _) => RankUpOverlay(rank: rank),
          transitionsBuilder: (_, a, _, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );

  @override
  ConsumerState<RankUpOverlay> createState() => _RankUpOverlayState();
}

class _RankUpOverlayState extends ConsumerState<RankUpOverlay> {
  @override
  void initState() {
    super.initState();
    HapticFeedback.heavyImpact();
    ref.read(soundServiceProvider).play(Sfx.gate);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final label = rankLabel(widget.rank);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          const Positioned.fill(
            child: EffectVideo('assets/video/rankup.mp4', opacity: 0.9),
          ),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(AriseSpace.xl),
                child: SystemPanel(
                  title: '[RANK UP]',
                  accent: _violet,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'RANK $label',
                        textAlign: TextAlign.center,
                        style: t.headlineMedium?.copyWith(
                          fontSize: 48,
                          color: Colors.white,
                          shadows: const [
                            Shadow(color: _violet, blurRadius: 24),
                          ],
                        ),
                      ),
                      const SizedBox(height: AriseSpace.lg),
                      SystemMessage(
                        'The Player has been recognized as Rank $label. '
                        'Greater trials await.',
                      ),
                      const SizedBox(height: AriseSpace.xl),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _violet,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('ARISE'),
                      ),
                    ],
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
