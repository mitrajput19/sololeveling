/// A System message: bracketed title plus cold body.
class SystemLine {
  const SystemLine(this.title, this.body);
  final String title;
  final String body;
}

class SystemCopy {
  const SystemCopy._();

  // Scheduled notifications.
  static const awakening = SystemLine(
    '[AWAKENING]',
    'A 2-minute ritual is available. Rise, Player.',
  );
  static const questArrived = SystemLine(
    '[DAILY QUEST HAS ARRIVED]',
    'Quest: Preparation to Become Strong. Begin with a single set.',
  );
  static const warning2h = SystemLine(
    '[WARNING]',
    'The Daily Quest remains incomplete. 2 hours remain.',
  );
  static const emergency = SystemLine(
    '[EMERGENCY QUEST]',
    'Your condition is critical. Complete this before the day ends.',
  );
  static const warningPenalty = SystemLine(
    '[WARNING]',
    'Failure to complete the Daily Quest will result in an appropriate penalty.',
  );
  static const finalWarning = SystemLine(
    '[FINAL WARNING]',
    '30 minutes remain. The Penalty Zone awaits.',
  );

  // In-app lines.
  static const penalty = SystemLine(
    '[PENALTY QUEST]',
    'You have failed to complete the Daily Quest. You will now be relocated to the Penalty Zone. Survive.',
  );
  static const playerReturned = SystemLine(
    '[THE PLAYER HAS RETURNED]',
    'The System does not forget. Neither does it forgive. Begin again.',
  );
  static const recovery = SystemLine(
    '[RECOVERY PERIOD]',
    'Your body must adapt. Reduced load this week. Do not mistake rest for weakness.',
  );
  static const jobChange = SystemLine(
    '[JOB CHANGE QUEST]',
    'Your path has been evaluated. Prove it is yours. The System is watching.',
  );
  static const monarchTrial = SystemLine(
    '[MONARCH TRIAL]',
    'The final threshold has opened. Few reach it. Fewer return unchanged.',
  );
  static const questCleared = SystemLine(
    '[QUEST CLEARED]',
    'The task is complete. Rewards have been recorded.',
  );

  static const levelUpTitle = '[LEVEL UP!]';
  static String levelUpBody(int n, int p) =>
      'You have reached Level $n. $p stat points are available.';
  static SystemLine levelUp(int n, int p) =>
      SystemLine(levelUpTitle, levelUpBody(n, p));

  static const rankTrialTitle = '[RANK TRIAL]';
  static String rankTrialBody(String rank) =>
      'A trial for Rank $rank is available. Failure carries no mercy.';
  static SystemLine rankTrial(String rank) =>
      SystemLine(rankTrialTitle, rankTrialBody(rank));

  static const titleAcquiredTitle = '[TITLE ACQUIRED]';
  static String titleAcquiredBody(String title) =>
      'You have earned the title: $title.';
  static SystemLine titleAcquired(String title) =>
      SystemLine(titleAcquiredTitle, titleAcquiredBody(title));
}
