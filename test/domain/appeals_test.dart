import 'package:arise/core/local_date.dart';
import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/rollover.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:flutter_test/flutter_test.dart';

DayRecord _day(LocalDate d, AppealOutcome? o) => DayRecord(
  date: d,
  timeZone: 'UTC',
  outcome: o == AppealOutcome.excused ? DayOutcome.excused : null,
  appeal: o == null
      ? null
      : Appeal(text: 'x', reply: 'y', outcome: o, at: DateTime(2026, 1, 1)),
);

void main() {
  const today = LocalDate(2026, 12, 20);

  group('enforceExcuseLimit', () {
    test('two excused in the previous 6 days: third becomes reduced', () {
      final days = {
        for (final n in [1, 6])
          today.addDays(-n): _day(today.addDays(-n), AppealOutcome.excused),
      };
      expect(
        enforceExcuseLimit(AppealOutcome.excused, days, today),
        AppealOutcome.reduced,
      );
    });

    test('two excused 8 days ago do not count', () {
      final days = {
        for (final n in [7, 8])
          today.addDays(-n): _day(today.addDays(-n), AppealOutcome.excused),
      };
      expect(
        enforceExcuseLimit(AppealOutcome.excused, days, today),
        AppealOutcome.excused,
      );
    });

    test('one excused is allowed; other outcomes pass through', () {
      final days = {
        today.addDays(-1): _day(today.addDays(-1), AppealOutcome.excused),
        today.addDays(-2): _day(today.addDays(-2), AppealOutcome.reduced),
      };
      expect(
        enforceExcuseLimit(AppealOutcome.excused, days, today),
        AppealOutcome.excused,
      );
      expect(
        enforceExcuseLimit(AppealOutcome.denied, days, today),
        AppealOutcome.denied,
      );
    });
  });

  test('Appeal and DayRecord round-trip; old records load', () {
    final a = Appeal(
      text: 't',
      reply: 'r',
      outcome: AppealOutcome.reduced,
      at: DateTime(2026, 12, 1, 9),
      followUp: 'f',
      followUpReply: 'fr',
    );
    final d = _day(today, null).copyWith(appeal: a);
    expect(DayRecord.fromJson(d.toJson()), d);
    final old = d.toJson()..remove('appeal');
    expect(DayRecord.fromJson(old).appeal, isNull);
  });

  test('parseAppealReply validates and trims', () {
    expect(parseAppealReply({'outcome': 'bogus', 'reply': 'x'}), isNull);
    expect(parseAppealReply({'outcome': 'denied', 'reply': ' '}), isNull);
    final r = parseAppealReply({'outcome': 'excused', 'reply': 'a' * 500})!;
    expect(r.outcome, AppealOutcome.excused);
    expect(r.reply.length, maxSystemTextLength);
  });

  test('excused day: rollover leaves streak and status, no XP loss', () {
    final player = PlayerState.initial(
      DateTime(2026, 12, 18),
    ).copyWith(streak: 4, totalXp: 500);
    final res = rollover(
      player: player.copyWith(lastClosedDate: today.addDays(-2)),
      days: {today.addDays(-1): _day(today.addDays(-1), AppealOutcome.excused)},
      today: today,
    );
    expect(res.player.streak, 4);
    expect(res.player.totalXp, 500);
    expect(res.player.todayStatus, TodayStatus.normal);
    expect(res.closedDays.single.outcome, DayOutcome.excused);
  });
}
