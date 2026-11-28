import 'dart:io' show Platform;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Original synthesized SFX in assets/sfx (see tool/gen_sounds.py).
enum Sfx { window, tick, clear, levelup, penalty, gate }

/// Plays short game sounds. Never throws; silent in tests.
class SoundService {
  SoundService();

  static final bool _inTest = Platform.environment.containsKey('FLUTTER_TEST');

  bool enabled = true;
  final Map<Sfx, AudioPlayer> _players = {};

  Future<void> play(Sfx s) async {
    if (!enabled || _inTest) return;
    try {
      final p = _players[s] ??= AudioPlayer()
        ..setPlayerMode(PlayerMode.lowLatency)
        ..setAudioContext(
          AudioContext(
            iOS: AudioContextIOS(
              category:
                  AVAudioSessionCategory.ambient, // respects silent switch
              options: const {AVAudioSessionOptions.mixWithOthers},
            ),
          ),
        );
      await p.stop();
      await p.play(AssetSource('sfx/${s.name}.wav'), volume: 0.8);
    } catch (e) {
      debugPrint('sfx ${s.name} failed: $e');
    }
  }
}
