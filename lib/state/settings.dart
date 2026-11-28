import 'package:arise/services/notification_service.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const awakeningPrefKey = 'awakeningReminder';

/// Reads the persisted awakening toggle (default on).
Future<bool> loadAwakeningEnabled() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(awakeningPrefKey) ?? true;
  } catch (e) {
    debugPrint('prefs read failed: $e');
    return true;
  }
}

/// Awakening reminder toggle, persisted with shared_preferences. Changing it
/// updates the notification service and reschedules via a refresh.
class AwakeningReminder extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final v = await loadAwakeningEnabled();
    _apply(v);
    return v;
  }

  void _apply(bool v) {
    final n = ref.read(notificationServiceProvider);
    if (n is NotificationService) n.awakeningEnabled = v;
  }

  Future<void> set(bool v) async {
    state = AsyncData(v);
    _apply(v);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(awakeningPrefKey, v);
    } catch (e) {
      debugPrint('prefs write failed: $e');
    }
    try {
      await ref.read(gameControllerProvider.notifier).refresh();
    } catch (e) {
      debugPrint('refresh after toggle failed: $e');
    }
  }
}

final awakeningReminderProvider =
    AsyncNotifierProvider<AwakeningReminder, bool>(AwakeningReminder.new);
