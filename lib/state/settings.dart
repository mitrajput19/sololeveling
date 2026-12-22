import 'dart:convert';

import 'package:arise/domain/wellness.dart';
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

// ---------------------------------------------------------------- wellness

const waterContainersPrefKey = 'waterContainers';
const eatingWindowPrefKey = 'eatingWindow';
const waterRemindersPrefKey = 'waterReminders';

/// Water containers (name + volume), editable in Settings.
class WaterContainers extends AsyncNotifier<List<WaterContainer>> {
  @override
  Future<List<WaterContainer>> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(waterContainersPrefKey);
      if (raw != null) {
        final list = [
          for (final e in jsonDecode(raw) as List)
            WaterContainer.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
        if (list.length == 2) return list;
      }
    } catch (e) {
      debugPrint('prefs read failed: $e');
    }
    return defaultWaterContainers;
  }

  /// Replaces one container, reading the latest state at call time so quick
  /// edits in different rows never overwrite each other.
  Future<void> updateContainer(int index, WaterContainer c) async {
    final cur = state.value ?? await future;
    if (index < 0 || index >= cur.length) return;
    await set([...cur]..[index] = c);
  }

  Future<void> set(List<WaterContainer> v) async {
    state = AsyncData(v);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        waterContainersPrefKey,
        jsonEncode([for (final c in v) c.toJson()]),
      );
    } catch (e) {
      debugPrint('prefs write failed: $e');
    }
  }
}

final waterContainersProvider =
    AsyncNotifierProvider<WaterContainers, List<WaterContainer>>(
      WaterContainers.new,
    );

/// Planned eating window, in minutes from midnight.
class EatingWindow {
  const EatingWindow(this.startMinutes, this.endMinutes);
  final int startMinutes;
  final int endMinutes;

  static String _fmt(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  String get label => '${_fmt(startMinutes)}-${_fmt(endMinutes)}';

  @override
  bool operator ==(Object other) =>
      other is EatingWindow &&
      other.startMinutes == startMinutes &&
      other.endMinutes == endMinutes;

  @override
  int get hashCode => Object.hash(startMinutes, endMinutes);
}

const defaultEatingWindow = EatingWindow(12 * 60, 20 * 60);

class EatingWindowNotifier extends AsyncNotifier<EatingWindow> {
  @override
  Future<EatingWindow> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(eatingWindowPrefKey);
      if (raw != null && raw.length == 2) {
        return EatingWindow(int.parse(raw[0]), int.parse(raw[1]));
      }
    } catch (e) {
      debugPrint('prefs read failed: $e');
    }
    return defaultEatingWindow;
  }

  Future<void> set(EatingWindow v) async {
    state = AsyncData(v);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(eatingWindowPrefKey, [
        '${v.startMinutes}',
        '${v.endMinutes}',
      ]);
    } catch (e) {
      debugPrint('prefs write failed: $e');
    }
  }
}

final eatingWindowProvider =
    AsyncNotifierProvider<EatingWindowNotifier, EatingWindow>(
      EatingWindowNotifier.new,
    );

/// Gentle water reminders (default off). Reschedules via a refresh.
class WaterReminders extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(waterRemindersPrefKey) ?? false;
    } catch (e) {
      debugPrint('prefs read failed: $e');
      return false;
    }
  }

  Future<void> set(bool v) async {
    state = AsyncData(v);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(waterRemindersPrefKey, v);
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

final waterRemindersProvider = AsyncNotifierProvider<WaterReminders, bool>(
  WaterReminders.new,
);
