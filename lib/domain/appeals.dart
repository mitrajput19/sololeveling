import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_directive.dart' show maxSystemTextLength;

/// Longest appeal (or follow-up) the Player may write.
const int maxAppealLength = 500;

/// At most this many "excused" rulings per rolling 7 days.
const int maxExcusedPerWeek = 2;

/// How the System rules on an appeal.
enum AppealOutcome { excused, reduced, denied }

/// One "Speak to the System" exchange on a day.
class Appeal {
  const Appeal({
    required this.text,
    required this.reply,
    required this.outcome,
    required this.at,
    this.followUp,
    this.followUpReply,
  });

  factory Appeal.fromJson(Map<String, dynamic> j) => Appeal(
    text: j['text'] as String,
    reply: j['reply'] as String,
    outcome: AppealOutcome.values.byName(j['outcome'] as String),
    at: DateTime.parse(j['at'] as String),
    followUp: j['followUp'] as String?,
    followUpReply: j['followUpReply'] as String?,
  );

  final String text;
  final String reply;
  final AppealOutcome outcome;
  final DateTime at;
  final String? followUp;
  final String? followUpReply;

  Appeal withFollowUp(String text, String reply) => Appeal(
    text: this.text,
    reply: this.reply,
    outcome: outcome,
    at: at,
    followUp: text,
    followUpReply: reply,
  );

  Map<String, dynamic> toJson() => {
    'text': text,
    'reply': reply,
    'outcome': outcome.name,
    'at': at.toIso8601String(),
    if (followUp != null) 'followUp': followUp,
    if (followUpReply != null) 'followUpReply': followUpReply,
  };

  @override
  bool operator ==(Object other) =>
      other is Appeal &&
      other.text == text &&
      other.reply == reply &&
      other.outcome == outcome &&
      other.at == at &&
      other.followUp == followUp &&
      other.followUpReply == followUpReply;

  @override
  int get hashCode =>
      Object.hash(text, reply, outcome, at, followUp, followUpReply);
}

/// The AI's raw ruling on an appeal. [quest] is untrusted quest JSON for a
/// "reduced" ruling, parsed by the controller.
class AppealReply {
  const AppealReply({required this.outcome, required this.reply, this.quest});
  final AppealOutcome outcome;
  final String reply;
  final Object? quest;
}

/// Parses an untrusted AI response; null when unusable.
AppealReply? parseAppealReply(Map<String, dynamic> j) {
  final outcome = AppealOutcome.values
      .where((o) => o.name == j['outcome'])
      .firstOrNull;
  final raw = j['reply'];
  if (outcome == null || raw is! String) return null;
  var reply = raw.trim();
  if (reply.isEmpty) return null;
  if (reply.length > maxSystemTextLength) {
    reply = reply.substring(0, maxSystemTextLength);
  }
  return AppealReply(outcome: outcome, reply: reply, quest: j['quest']);
}

/// Excused rulings in the 6 days before [today] (with today: a rolling 7).
int excusedInLast7(Map<LocalDate, DayRecord> days, LocalDate today) {
  var n = 0;
  for (var i = 1; i <= 6; i++) {
    if (days[today.addDays(-i)]?.appeal?.outcome == AppealOutcome.excused) n++;
  }
  return n;
}

/// The code-side guardrail: a third excuse in 7 days becomes "reduced",
/// whatever the AI said.
AppealOutcome enforceExcuseLimit(
  AppealOutcome o,
  Map<LocalDate, DayRecord> days,
  LocalDate today,
) =>
    o == AppealOutcome.excused &&
        excusedInLast7(days, today) >= maxExcusedPerWeek
    ? AppealOutcome.reduced
    : o;
