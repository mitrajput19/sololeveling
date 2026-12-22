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

enum _Kind { morning, evening, walk, penalty, finalWarning }

class _Slot {
  const _Slot(this.kind, this.hour, this.minute, this.line, this.key);
  final _Kind kind;
  final int hour;
  final int minute;
  final SystemLine line;

  /// The [directiveWarningKeys] entry that may replace today's body.
  final String key;
}

// Slot index is part of the notification id; keep the order stable.
const _slots = <_Slot>[
  _Slot(_Kind.morning, 7, 0, SystemCopy.morningReminder, 'morningBlock'),
  _Slot(_Kind.evening, 19, 30, SystemCopy.eveningReminder, 'evening'),
  _Slot(_Kind.walk, 21, 30, SystemCopy.walkOffer, 'walkOffer'),
  _Slot(_Kind.penalty, 22, 30, SystemCopy.warningPenalty, 'warningPenalty'),
  _Slot(_Kind.finalWarning, 23, 30, SystemCopy.finalWarning, 'finalWarning'),
];

final _epoch = DateTime.utc(1970);

/// Pure: plans System messages for [days] days starting at [from].
/// Ids are `daysSinceEpoch * 10 + slot` (fits int32 for any realistic date).
///
/// - 07:00 morning block: not on cleared days; on [from] only if
///   [ordersReady].
/// - 19:30 evening reminder: [leftToday] ("what is left") replaces the body
///   on [from]; on the [heavyDay] it carries the short-quest copy.
/// - 21:30 walk offer: not on cleared days or [noWalkDates] (assessment day,
///   penalty, cap used up).
/// - 22:30 / 23:30 warnings: skipped on [from] while a walk is in progress.
List<ScheduledMessage> planMessages({
  required LocalDate from,
  required int days,
  required Set<LocalDate> clearedDates,
  Map<String, String> todayWarnings = const {},
  LocalDate? heavyDay,
  bool ordersReady = true,
  bool walkInProgress = false,
  Set<LocalDate> noWalkDates = const {},
  String? leftToday,
}) {
  final out = <ScheduledMessage>[];
  for (var i = 0; i < days; i++) {
    final date = from.addDays(i);
    if (clearedDates.contains(date)) continue; // quest done: no reminders
    final dayNum = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(_epoch).inDays;
    for (var s = 0; s < _slots.length; s++) {
      final slot = _slots[s];
      switch (slot.kind) {
        case _Kind.morning:
          if (i == 0 && !ordersReady) continue;
        case _Kind.walk:
          if (noWalkDates.contains(date)) continue;
        case _Kind.penalty || _Kind.finalWarning:
          if (i == 0 && walkInProgress) continue;
        case _Kind.evening:
          break;
      }
      var line = slot.line;
      if (slot.kind == _Kind.evening && date == heavyDay) {
        line = SystemCopy.eveningHeavy;
      }
      var body = line.body;
      if (i == 0) {
        if (slot.kind == _Kind.evening && leftToday != null) body = leftToday;
        body = todayWarnings[slot.key] ?? body;
      }
      out.add(
        ScheduledMessage(
          id: dayNum * 10 + s,
          at: DateTime(date.year, date.month, date.day, slot.hour, slot.minute),
          title: line.title,
          body: body,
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
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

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
    LocalDate? heavyDay,
    bool ordersReady = true,
    bool walkInProgress = false,
    Set<LocalDate> noWalkDates = const {},
    String? leftToday,
  }) async {
    if (!_ready) return;
    final msgs = planMessages(
      from: today,
      days: horizonDays,
      clearedDates: clearedDates,
      todayWarnings: todayWarnings,
      heavyDay: heavyDay,
      ordersReady: ordersReady,
      walkInProgress: walkInProgress,
      noWalkDates: noWalkDates,
      leftToday: leftToday,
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
