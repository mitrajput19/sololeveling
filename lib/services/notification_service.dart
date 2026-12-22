import 'package:arise/core/local_date.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/game_controller.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class ScheduledMessage {
  const ScheduledMessage({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
  });
  final int id;
  final DateTime at;
  final String title;
  final String body;
}

class _Slot {
  const _Slot(this.hour, this.minute, this.line, {this.warning = true});
  final int hour;
  final int minute;
  final SystemLine line;
  final bool warning; // dropped once the day's quest is cleared
}

const _slots = <_Slot>[
  _Slot(7, 20, SystemCopy.awakening, warning: false),
  _Slot(19, 50, SystemCopy.questArrived),
  _Slot(21, 30, SystemCopy.warning2h),
  _Slot(22, 0, SystemCopy.emergency),
  _Slot(22, 30, SystemCopy.warningPenalty),
  _Slot(23, 30, SystemCopy.finalWarning),
];

final _epoch = DateTime.utc(1970);

/// Pure: plans System messages for [days] days starting at [from].
/// Ids are `daysSinceEpoch * 10 + slot` (fits int32 for any realistic date).
List<ScheduledMessage> planMessages({
  required LocalDate from,
  required int days,
  required Set<LocalDate> clearedDates,
  required bool awakeningEnabled,
  Map<String, String> todayWarnings = const {},
}) {
  final out = <ScheduledMessage>[];
  for (var i = 0; i < days; i++) {
    final date = from.addDays(i);
    final cleared = clearedDates.contains(date);
    final dayNum = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(_epoch).inDays;
    for (var s = 0; s < _slots.length; s++) {
      final slot = _slots[s];
      if (cleared && slot.warning) continue;
      if (s == 0 && !awakeningEnabled) continue;
      out.add(
        ScheduledMessage(
          id: dayNum * 10 + s,
          at: DateTime(date.year, date.month, date.day, slot.hour, slot.minute),
          title: slot.line.title,
          body: i == 0 && s > 0
              ? todayWarnings[directiveWarningKeys[s - 1]] ?? slot.line.body
              : slot.line.body,
        ),
      );
    }
  }
  return out;
}

/// Ids owned by the day-message planner (everything below the reserved
/// 900000+ range used by rest-end and water reminders).
Iterable<int> dayMessageIds(Iterable<int> pendingIds) =>
    pendingIds.where((id) => id < 900000);

class NotificationService implements SystemNotifier {
  NotificationService({
    this.awakeningEnabled = true,
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Mutable so the Settings toggle applies on the next reschedule.
  bool awakeningEnabled;
  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  static const horizonDays = 7;

  /// Fixed id for the rest-end reminder; day-based ids are
  /// `daysSinceEpoch * 10 + slot` (~2e5), so this never collides.
  static const restEndId = 900001;

  Future<void> init() async {
    tzdata.initializeTimeZones();
    final info = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(info.identifier));
    await _plugin.initialize(
      settings: const InitializationSettings(
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  @override
  Future<void> requestPermission() async {
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    await ios?.requestPermissions(alert: true, badge: true, sound: true);
  }

  @override
  Future<void> scheduleRestEnd(Duration inDuration) async {
    if (!_ready) return;
    await _plugin.zonedSchedule(
      id: restEndId,
      title: SystemCopy.restNotifyTitle,
      body: SystemCopy.restNotifyBody,
      scheduledDate: tz.TZDateTime.now(tz.local).add(inDuration),
      notificationDetails: const NotificationDetails(
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancelRestEnd() async {
    if (!_ready) return;
    await _plugin.cancel(id: restEndId);
  }

  /// Ids for the four water reminders (never collide with day-based ids).
  static const waterBaseId = 900010;

  @override
  Future<void> scheduleWaterReminders(List<DateTime> at) async {
    if (!_ready) return;
    for (var i = 0; i < waterReminderHours.length; i++) {
      await _plugin.cancel(id: waterBaseId + i);
    }
    for (final t in at) {
      final i = waterReminderHours.indexOf(t.hour);
      if (i < 0) continue;
      await _plugin.zonedSchedule(
        id: waterBaseId + i,
        title: SystemCopy.waterNotifyTitle,
        body: SystemCopy.waterNotifyBody,
        scheduledDate: tz.TZDateTime.from(t, tz.local),
        notificationDetails: const NotificationDetails(
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  @override
  Future<void> reschedule({
    required LocalDate today,
    required Set<LocalDate> clearedDates,
    Map<String, String> todayWarnings = const {},
  }) async {
    if (!_ready) return;
    final msgs = planMessages(
      from: today,
      days: horizonDays,
      clearedDates: clearedDates,
      awakeningEnabled: awakeningEnabled,
      todayWarnings: todayWarnings,
    );
    // Only cancel the day-message ids; rest-end and water reminders are
    // owned elsewhere and must survive a reschedule.
    final pending = await _plugin.pendingNotificationRequests();
    for (final id in dayMessageIds(pending.map((p) => p.id))) {
      await _plugin.cancel(id: id);
    }
    final now = DateTime.now();
    for (final m in msgs) {
      if (!m.at.isAfter(now)) continue;
      await _plugin.zonedSchedule(
        id: m.id,
        title: m.title,
        body: m.body,
        scheduledDate: tz.TZDateTime.from(m.at, tz.local),
        notificationDetails: const NotificationDetails(
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}
