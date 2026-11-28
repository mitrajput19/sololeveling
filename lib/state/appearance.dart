import 'dart:io';

import 'package:arise/services/sound_service.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final soundServiceProvider = Provider<SoundService>((_) => SoundService());

/// Colour mood of the animated background.
enum BgMood { system, penalty, monarch }

class BgMoodNotifier extends Notifier<BgMood> {
  @override
  BgMood build() => BgMood.system;
  void set(BgMood m) {
    if (state != m) state = m;
  }
}

final bgMoodProvider = NotifierProvider<BgMoodNotifier, BgMood>(
  BgMoodNotifier.new,
);

/// Which artwork the background shows (when no custom one is set).
enum BgScene { home, portal }

class BgSceneNotifier extends Notifier<BgScene> {
  @override
  BgScene build() => BgScene.portal;
  void set(BgScene s) {
    if (!ref.mounted) return;
    if (state != s) state = s;
  }
}

final bgSceneProvider = NotifierProvider<BgSceneNotifier, BgScene>(
  BgSceneNotifier.new,
);

/// A background the player picked from their own Photos. Stays on device.
class CustomBackground {
  const CustomBackground(this.path, {required this.isVideo});
  final String path;
  final bool isVideo;
}

class Appearance {
  const Appearance({this.sound = true, this.background});
  final bool sound;
  final CustomBackground? background;
}

const _soundKey = 'sound';
const _bgPathKey = 'bgPath';
const _bgVideoKey = 'bgVideo';

class AppearanceNotifier extends AsyncNotifier<Appearance> {
  @override
  Future<Appearance> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sound = prefs.getBool(_soundKey) ?? true;
      ref.read(soundServiceProvider).enabled = sound;
      final path = prefs.getString(_bgPathKey);
      final bg = path != null && File(path).existsSync()
          ? CustomBackground(path, isVideo: prefs.getBool(_bgVideoKey) ?? false)
          : null;
      return Appearance(sound: sound, background: bg);
    } catch (e) {
      debugPrint('appearance read failed: $e');
      return const Appearance();
    }
  }

  Appearance get _cur => state.value ?? const Appearance();

  Future<void> setSound(bool v) async {
    ref.read(soundServiceProvider).enabled = v;
    state = AsyncData(Appearance(sound: v, background: _cur.background));
    try {
      (await SharedPreferences.getInstance()).setBool(_soundKey, v);
    } catch (e) {
      debugPrint('prefs write failed: $e');
    }
  }

  /// Opens Photos; copies the pick into app storage so it survives.
  Future<void> pick({required bool video}) async {
    final picker = ImagePicker();
    final x = video
        ? await picker.pickVideo(source: ImageSource.gallery)
        : await picker.pickImage(source: ImageSource.gallery);
    if (x == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final ext = x.path.contains('.') ? x.path.split('.').last : 'bin';
    // New name each time so image caches don't show the old file.
    final dest =
        '${dir.path}/background_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(x.path).copy(dest);
    final old = _cur.background;
    if (old != null) _tryDelete(old.path);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_bgPathKey, dest);
    await prefs.setBool(_bgVideoKey, video);
    state = AsyncData(
      Appearance(
        sound: _cur.sound,
        background: CustomBackground(dest, isVideo: video),
      ),
    );
  }

  Future<void> clearBackground() async {
    final old = _cur.background;
    if (old != null) _tryDelete(old.path);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_bgPathKey);
    await prefs.remove(_bgVideoKey);
    state = AsyncData(Appearance(sound: _cur.sound));
  }

  void _tryDelete(String p) {
    try {
      File(p).deleteSync();
    } catch (_) {}
  }
}

final appearanceProvider =
    AsyncNotifierProvider<AppearanceNotifier, Appearance>(
      AppearanceNotifier.new,
    );
