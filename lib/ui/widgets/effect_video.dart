import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Plays a bundled effect clip once, full-screen, muted. The clips have
/// black backgrounds, so they sit naturally on the dark overlay. Renders
/// nothing in tests or when the system asks for reduced motion.
class EffectVideo extends StatefulWidget {
  const EffectVideo(this.asset, {super.key, this.opacity = 0.85});

  final String asset;
  final double opacity;

  @override
  State<EffectVideo> createState() => _EffectVideoState();
}

class _EffectVideoState extends State<EffectVideo> {
  static final bool _inTest = Platform.environment.containsKey('FLUTTER_TEST');
  VideoPlayerController? _v;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || _inTest || MediaQuery.disableAnimationsOf(context)) return;
    _started = true;
    final v = _v = VideoPlayerController.asset(
      widget.asset,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    v
        .initialize()
        .then((_) {
          if (!mounted) return;
          v
            ..setVolume(0)
            ..play();
          setState(() {});
        })
        .catchError((Object e) {
          debugPrint('effect video failed: $e');
        });
  }

  @override
  void dispose() {
    _v?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _v;
    if (v == null || !v.value.isInitialized) return const SizedBox.shrink();
    return IgnorePointer(
      child: Opacity(
        opacity: widget.opacity,
        child: FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: v.value.size.width,
            height: v.value.size.height,
            child: VideoPlayer(v),
          ),
        ),
      ),
    );
  }
}
