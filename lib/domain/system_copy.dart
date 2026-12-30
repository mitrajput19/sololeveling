import 'dart:math' as math;

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/body_trend.dart';
import 'package:arise/domain/muscles.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/training_history.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/domain/assessment.dart';

/// A System message: bracketed title plus cold body.
class SystemLine {
  const SystemLine(this.title, this.body);
  final String title;
  final String body;
}

class SystemCopy {
  const SystemCopy._();

  // Scheduled notifications.
  static const morningReminder = SystemLine(
    '[MORNING BLOCK]',
    'Your orders are ready. A short block now lightens tonight.',
  );
  static const eveningReminder = SystemLine(
    '[DAILY QUEST]',
    'The Daily Quest remains incomplete. Begin with a single set.',
  );
  static const eveningHeavy = SystemLine(
    '[DAILY QUEST]',
    'A heavy day was declared. The quest is short. Finish it.',
  );
  static const walkOffer = SystemLine(
    '[WARNING]',
    'The Daily Quest remains incomplete. A walk will clear the day.',
  );
  static String eveningLeft(int sets, int minutes) =>
      '$sets ${sets == 1 ? 'set remains' : 'sets remain'}. About $minutes min.';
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
  static const questCleared = SystemLine(
    '[QUEST CLEARED]',
    'The task is complete. Rewards have been recorded.',
  );

  static const awaitingSystem =
      'The System is preparing the quest. If it is silent by 20:30, the stored quest will be issued.';
  static const askingSystem = 'The System is preparing new orders.';
  static const retrySystem = 'Summon the System';
  static const rerollButton = 'Ask the System again';
  static const rerollSilent = 'The System is silent. Try again later.';
  static const assessmentTitle = '[HUNTER ASSESSMENT]';
  static const assessmentBody =
      'Assessment due. Max push-ups. Max goblet squats. Burpees for three '
      'minutes. The record decides your rank.';
  static const countdownTitle = 'Time';
  static const howMany = 'How many?';
  static const stopCountdown = 'Stop early';
  static String assessmentResult(AssessmentResult r) =>
      'Push-ups ${r.pushUps}. Goblet squats ${r.gobletSquats}. '
      'Burpees ${r.burpees3min}. SEN ${(r.sen * 100).round()}%. '
      '${r.passed ? 'Standard met.' : 'Standard not met.'}';
  static const watchForm = 'Watch form';
  static const videoFailed = '[SYSTEM] The archive could not be opened.';
  static const verdictTitle = '[SYSTEM EVALUATION]';

  static const levelUpTitle = '[LEVEL UP!]';
  static String levelUpBody(int n) => 'You have reached Level $n.';
  static SystemLine levelUp(int n) => SystemLine(levelUpTitle, levelUpBody(n));

  static const titleAcquiredTitle = '[TITLE ACQUIRED]';
  static String titleAcquiredBody(String title) =>
      'You have earned the title: $title.';
  static SystemLine titleAcquired(String title) =>
      SystemLine(titleAcquiredTitle, titleAcquiredBody(title));

  // UI labels (System voice, short).
  static const statusTitle = 'STATUS';
  static const playerName = 'PLAYER';
  static const dailyQuestTitle = '[DAILY QUEST]';
  static const penaltyZoneLabel = 'PENALTY ZONE';
  static const returnLabel = 'RETURN OF THE HUNTER';
  static const penaltyStillOwed =
      'The Daily Quest is recorded. The penalty is not forgiven. Survive it.';
  static const begin = 'Begin';
  static const beginPenalty = 'Enter the Penalty Zone';
  static const continueQuest = 'Continue';
  static const resumeQuest = 'Resume';
  static const pauseForLater = 'Pause for later';
  static const tiredButton = "I'm tired: short version";
  static const walkButton = 'Finish with a walk';
  static String walkAgain(String date) => 'Walk is available again $date';
  static String walkInProgress(int steps, int minutes) =>
      'Walking: $steps steps after this point, or $minutes minutes. '
      'Finish before the day ends.';
  static const walkDoneButton = 'Walk done (minutes)';
  static const walkMinutesLabel = 'Minutes walked';
  static const walkConfirm = 'Record';
  static const heavyButton = 'Tomorrow is heavy';
  static const heavySet =
      'Tomorrow is flagged heavy. The System will keep it short.';
  static String tiredAgain(String date) => 'Tired is available again $date';
  static String morningBlock(int minutes) => 'Morning block · ~$minutes min';
  static const morningBlockHint =
      'Do it now and the evening is shorter. Optional.';
  static String progressLine(int percent, int minutes) =>
      "$percent% of today's quest done · ~$minutes min left";
  static const fatigued = "I'm fatigued";
  static const emergencyButton = 'Emergency Quest';
  static const appealTitle = '[SPEAK TO THE SYSTEM]';
  static const appealButton = 'Speak to the System';
  static const appealPrompt =
      'State what is happening and why you cannot train today.';
  static const appealHint = 'What is happening?';
  static const appealSend = 'Report';
  static const appealFollowUpPrompt = 'One more word is permitted.';
  static const appealFollowUpButton = 'Add a word';
  static const appealSilent = 'The System is silent. The quest stands.';
  static const restDayTitle = '[REST DAY]';
  static const restDayBody =
      'The day is excused. No penalty. The streak is held.';
  static const restChip = 'Rest check-in';
  static const setComplete = 'Set complete';
  static const finishQuest = 'Complete quest';
  static const endEarly = 'End with logged sets';
  static String setOf(int i, int n) => 'SET $i / $n';
  static const target = 'TARGET';
  static const reps = 'reps';
  static const seconds = 'sec';
  static const startTimer = 'Start timer';
  static const stopTimer = 'Stop timer';
  static const restTitle = 'REST';
  static const restSkip = 'SKIP';
  static const restAdd = '+15s';
  static String restNext(String name) => 'NEXT  $name';
  static const restNotifyTitle = '[SYSTEM]';
  static const restNotifyBody = 'Rest over. Next set.';
  static const waterNotifyTitle = '[SYSTEM]';
  static const waterNotifyBody = 'Hydration is behind schedule. Drink.';
  static const submit = 'Submit';
  static const acknowledge = 'Acknowledge';
  static const cancel = 'Cancel';
  static const confirm = 'Confirm';
  static String xpGained(int xp) => '+$xp XP';
  static const streak = 'Streak';
  static const level = 'LV';
  static const rank = 'RANK';
  static const noTitle = 'No title';
  static const progressTitle = '[RECORD]';
  static const titlesTitle = '[TITLES]';
  static const assessmentsTitle = '[ASSESSMENTS]';
  static const statsIntro =
      'The same three tests, every 14 days: max push-ups, max goblet squats '
      '(25 lb), burpees in three minutes. The record shows whether you are '
      'getting stronger. Your rank is decided here.';
  static String nextTestIn(int days) =>
      days == 1 ? 'Next test in 1 day' : 'Next test in $days days';
  static const testDueToday = 'Assessment due today';
  static const testDueLater = 'Assessment due — opens on your next quest day';
  static const weakestLinkTitle = '[WEAKEST LINK]';
  static String weakestLinkLine(String test) => switch (test) {
    'pushUps' => 'Push-ups. The System is adding push-up volume.',
    'gobletSquats' => 'Goblet Squat. The System is adding squat volume.',
    _ => 'Burpees. The System is adding conditioning volume.',
  };
  static String toGo(int n) => '$n to go';
  static const maxRank = 'MAX';
  static const vitNoData = 'No waist logged yet. Record a body check on Home.';
  static const noTitles = 'No titles earned. Yet.';
  static const noAssessments = 'No assessments taken. Yet.';
  static const legendCleared = 'Cleared';
  static const legendFatigued = 'Fatigued';
  static const legendEmergency = 'Emergency';
  static const legendMissed = 'Missed';
  static const legendExcused = 'Excused';
  static const legendNone = 'No record';
  static const legendReduced = 'Reduced';
  static const legendPenalty = 'Penalty';
  static const goalTitle = '[GOAL]';
  static const goalDate = '1 Feb 2027';
  static String goalDaysLeft(int d) =>
      d <= 0 ? 'Goal date reached' : '$d days left · $goalDate';
  static const goalNoChecks =
      'No body check yet. Record one on Home to start the line.';
  static const goalOneCheck =
      'First check recorded. The next one draws the line.';
  static const waistLabel = 'Waist';
  static const weightLabel = 'Weight';
  static const weekTitle = '[THIS WEEK]';
  static const weekVsLast = 'vs last week';
  static const weekTrainingDays = 'Training days';
  static const weekSets = 'Sets';
  static const weekReps = 'Reps';
  static const weekSteps = 'Avg steps';
  static const weekDiet = 'Diet check-ins';
  static const weekWater = 'Water days';
  static const recordsTitle = '[RECORDS]';
  static String recordsBroken(int n) => 'Records broken this week: $n';
  static const noRecords = 'Clear a quest and your first records appear here.';
  static String recordRange(int a, int b, String unit) => '$a → $b $unit';
  static String recordSessions(int n) => n == 1 ? '1 session' : '$n sessions';
  static const unitReps = 'reps';
  static const unitSeconds = 'sec';
  static const historyTitle = '[HISTORY]';
  static const prevMonth = 'Previous month';
  static const nextMonth = 'Next month';
  static const legendDiet = 'Diet';
  static const legendWater = 'Water';
  static const legendMove = 'Movement';
  static const dayDetailTitle = '[DAY]';
  static const dayNoRecord = 'Nothing was recorded for this day.';
  static const daySets = 'Sets';
  static const dayNoSets = 'No sets logged.';
  static const dayDiet = 'Diet';
  static const dayWater = 'Water';
  static const daySteps = 'Steps';
  static const dayAppeal = 'Spoke to the System';
  static const dayYouSaid = 'You';
  static const daySystemSaid = 'System';
  static const dayAnswerYes = 'yes';
  static const dayAnswerNo = 'no';
  static const dayNoDiet = 'No check-in.';
  static const dayNoWater = 'No water logged.';
  static const recordMomentTitle = '[RECORD]';
  static const recordMomentBody = 'The System has noted your progress.';
  static String newRecord(String name, String value, String was) =>
      '[NEW RECORD] $name $value (was $was)';
  static String firstClear(String name, String value) =>
      '[FIRST CLEAR] $name $value';
  static const settingsTitle = '[SETTINGS]';
  static const waterTitle = '[HYDRATION]';
  static const undo = 'Undo';
  static const fuelTitle = '[FUEL]';
  static const fuelLog = 'Log a meal';
  static const fuelEdit = 'Edit meal';
  static const fuelDelete = 'Delete meal';
  static const fuelField = 'What did you eat?';
  static const fuelHint = '3 rotis, bhindi bhaji, 1 katori dal';
  static const fuelFieldError = 'Write what you ate, up to 500 characters.';
  static const fuelEmpty = 'Nothing logged today.';
  static const fuelEstimating = 'Estimating...';
  static const fuelUncounted =
      'Not counted yet. Retried when the app opens, or reword it.';
  static const foodPage = 'Food';
  static const tileKcal = 'kcal eaten';
  static const tileTarget = 'New target waiting';
  static const tileExtra = 'Extra quest waiting';
  static const tileConnect = 'Connect';
  static const tileHealth = 'Apple Health';
  static const tileNoValue = '-';
  static const tileCheckDue = 'Check due';
  static const tileAverage = '7-day average';
  static const tileNoWeight = 'No weight yet';
  static String kilos(double kg) => '${kg.toStringAsFixed(1)} kg';
  static String _litres(int ml) => (ml / 1000).toStringAsFixed(1);
  static String waterOf(int ml, int target) =>
      '${_litres(ml)} / ${_litres(target)} L';
  static String waterToGo(int ml) => '${_litres(ml)} L to go';
  static String waterAdd(String container) => 'Add $container';
  static const waterPage = 'Water';
  static const bodyPage = 'Body';
  static const appealPage = "Can't train today?";
  static const foodToday = '[FUEL]';
  static const foodShouldEat = 'Should eat';
  static const foodEaten = 'Eaten';
  static const foodLeft = 'Left';
  static const foodOver = 'Over';
  static const foodOverNote = 'Eat normally tomorrow.';
  static const mealsToday = '[MEALS TODAY]';

  /// The whole day in one line: "660 kcal left, 45 g protein to go".
  static String foodLine(int eaten, int? target, int protein, int? goal) {
    if (target == null) return '${_n(eaten)} kcal eaten';
    final left = target - eaten;
    return [
      left >= 0 ? '${_n(left)} kcal left' : '${_n(-left)} kcal over',
      if (goal != null)
        protein < goal ? '${goal - protein} g protein to go' : 'protein done',
    ].join(', ');
  }

  static String number(int v) => _n(v);
  static String mealItem(String name, String portion, int kcal, int protein) =>
      '${portion.isEmpty ? name : '$name, $portion'}: ${_n(kcal)} kcal, '
      '$protein g protein';
  static String foodAverage(int eaten, int? target, int days) =>
      'Average ${_n(eaten)}${target == null ? '' : ' of ${_n(target)}'} kcal '
      'over $days ${days == 1 ? 'day' : 'days'}';
  static const foodAverageNote =
      'Leaves out today, days with nothing logged and days with a meal not '
      'counted.';
  static const foodNoHistory = 'No finished day with every meal counted yet.';
  static const targetTitle = '[SYSTEM SUGGESTS]';
  static String targetChange(int from, int to) =>
      '${_n(from)} → ${_n(to)} kcal';
  static const targetAccept = 'Accept';
  static String targetKeep(int kcal) => 'Keep ${_n(kcal)}';
  static const targetWaiting = 'A new calorie target is waiting for you.';
  static const extraWaiting = 'An extra quest is waiting for you.';
  static const foodChatTab = 'Chat';
  static const foodDetailsTab = 'Details';
  static const chatIntro =
      'Tell me what you ate and I log it. Fix a meal the same way: "it was 2 '
      'rotis, not 3". Or ask what to eat next.';
  static const chatHint = 'What did you eat?';
  static const chatSend = 'Send';
  static const chatSuggest = 'What should I eat next?';
  static const chatTooLong = 'Up to 500 characters.';
  static const chatNotSent = 'Not sent yet';
  static const chatThinking = 'The System is thinking...';
  static const chatWaiting = 'Waiting for its turn';
  static const chatRetry = 'Retry';
  static const chatDelete = 'Delete';
  static const chatAte = 'I ate this';
  static const chatAteDone = 'Eaten';
  static const chatLogged = 'Logged';
  static const chatCorrected = 'Corrected';
  static const chatDeleted = 'Removed';
  static const chatUndone = 'Undone';
  static String optionNumbers(int kcal, int protein) =>
      '${_n(kcal)} kcal, $protein g protein';
  static String recentMeal(String text, int kcal) => '$text, ${_n(kcal)} kcal';
  static String chatForDay(LocalDate d) =>
      'Sent ${shortDate(d)}. Counts for that day.';
  static const trainingPage = 'Training';
  static const musclesPanel = '[MUSCLES]';
  static const musclesNote =
      'Sets in the last 7 days. A helping muscle gets half a set.';
  static const muscleNothing = 'Nothing trained in the last 7 days.';
  static const musclesDone = 'All muscles on goal.';
  static const muscleNone = 'No sets in the last 7 days.';
  static String muscleName(Muscle m) =>
      '${m.name[0].toUpperCase()}${m.name.substring(1)}';

  /// 4 or 4.5, never 4.0.
  static String setCount(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
  static String _sets(double v) => '${setCount(v)} ${v == 1 ? 'set' : 'sets'}';
  static String muscleLine(MuscleWeek w) {
    if (w.isEmpty) return muscleNothing;
    final m = w.furthestBehind;
    if (m == null) return musclesDone;
    final one = m == Muscle.chest || m == Muscle.back;
    return '${muscleName(m)} ${one ? 'is' : 'are'} furthest behind: '
        '${setCount(w.sets[m]!)} of ${w.goal} sets.';
  }

  static String muscleSpoken(String name, double sets, int goal) =>
      '$name: ${setCount(sets)} of $goal sets';
  static String exerciseShare(String name, double sets) =>
      '$name: ${_sets(sets)}';
  static String cardioSets(int n) => 'Cardio: ${_sets(n.toDouble())}';
  static String notCounted(String name, int n) =>
      'Not counted: $name, ${_sets(n.toDouble())}';
  static String questName(QuestPlan q) => switch (q.kind) {
    QuestKind.assessment => 'Hunter Assessment',
    QuestKind.penalty => 'Penalty',
    QuestKind.awakening => 'Awakening',
    _ => '${q.focus.name[0].toUpperCase()}${q.focus.name.substring(1)}',
  };
  static const trainingNone = 'no training';
  static const trainingNoKcal = 'No training in these days.';
  static const trainingKcalNote =
      'An estimate from your logged sets. It does not raise your food target.';
  static String trainingKcalAverage(int kcal, int days) =>
      'Average ~${_n(kcal)} kcal over $days training '
      '${days == 1 ? 'day' : 'days'}';
  static const tileNothing = 'Nothing trained in 7 days';
  static const tileAllGoal = 'All muscles on goal';
  static String tileMuscles(MuscleWeek w) {
    final m = w.furthestBehind;
    if (w.isEmpty) return tileNothing;
    if (m == null) return tileAllGoal;
    return '${muscleName(m)} ${setCount(w.sets[m]!)} / ${w.goal}';
  }

  static String tileMusclesNote(MuscleWeek w) =>
      w.isEmpty || w.furthestBehind == null
      ? 'Goal: ${w.goal} sets per muscle a week'
      : 'Furthest behind, sets in 7 days';
  static const maintenanceReason =
      'You reached your goal. This holds your weight where it is.';
  static const wayBackReason =
      'You changed your answer. This was your target before it.';
  static const progressPanel = '[PROGRESS]';
  static const sessionsPanel = '[SESSIONS]';
  static const bestSetPanel = '[BEST SET]';
  static const allExercises = 'All exercises';
  static const fewerExercises = 'Show fewer';
  static const showOlder = 'Show older';
  static const olderLoading = 'Reading older days...';
  static const olderFailed = 'Older days could not be read.';
  static const noSessions = 'No sessions yet.';
  static const oneSession = 'One session so far. The line starts at two.';
  static String recordUnit(RecordUnit u) =>
      u == RecordUnit.reps ? unitReps : unitSeconds;
  static String recordLine(ExerciseRecord r) {
    final unit = recordUnit(r.unit);
    return '${recordRange(r.firstValue, r.lastValue, unit)}, '
        'best ${r.bestValue}';
  }

  static String bestEver(int v, String unit) => 'Best ever: $v $unit';
  static String exerciseSpoken(List<int> best, String unit) =>
      'Best set of ${best.length} sessions, from ${best.first} to '
      '${best.last} $unit, highest ${best.reduce((a, b) => a > b ? a : b)}';

  /// The day, with its year unless it is this one.
  static String datedDay(LocalDate d, LocalDate today) =>
      d.year == today.year ? shortDate(d) : '${shortDate(d)} ${d.year}';
  static String sessionTitle(TrainingSession s, LocalDate today) =>
      '${datedDay(s.date, today)}: '
      '${s.isExtra ? 'Extra quest' : questName(s.quest)}';
  static String sessionLine(int sets, int kcal, {required bool missed}) =>
      '${_sets(sets.toDouble())}, ~${_n(kcal)} kcal'
      '${missed ? ', not cleared' : ''}';
  static const startAfterPenalty = 'Clear the penalty on Home first.';
  static const startWalkChosen = 'You chose the walk. Finish it on Home.';
  static const chatNothingChanged =
      'I could not make that change. Nothing was logged.';
  static const chatDrink = 'Drink';
  static const chatWeightNewer =
      'You entered a newer weight since, so I kept that one.';
  static const chatWeightOnCheckDay =
      'You already did the body check that day, so I kept its weight.';
  static const chatOfferClosed = 'That change is not possible right now.';
  static const chatPage = 'The System';
  static const askSystem = 'Ask the System';
  static const chatIntroAll =
      'Ask about your training, food, water, weight or steps. Tell me what you '
      'ate, drank or weigh and I log it.';
  static const chatHintAll = 'Write to the System';
  static const chatEarlier = 'Earlier days';
  static String chatDrinkLine(String container, int ml) =>
      '$container, ${_n(ml)} ml';
  static String pageName(ChatPage p) => switch (p) {
    ChatPage.home => navHome,
    ChatPage.stats => navStats,
    ChatPage.progress => navProgress,
    ChatPage.training => trainingPage,
    ChatPage.food => foodPage,
    ChatPage.water => waterPage,
    ChatPage.body => bodyPage,
    ChatPage.steps => stepsPage,
    ChatPage.appeal => appealPage,
  };
  static List<String> chatStarters(ChatPage p) => switch (p) {
    ChatPage.food => const [chatSuggest],
    ChatPage.training => const [
      'Which muscle is behind?',
      'What should I train tomorrow?',
    ],
    ChatPage.body => const [
      'Am I losing fat fast enough?',
      'Why did my weight go up?',
    ],
    ChatPage.water => const ['Am I drinking enough?', 'How was my water week?'],
    ChatPage.steps => const [
      'How much do my steps burn?',
      'How many steps should I walk?',
    ],
    _ => const ['How is my week going?', 'What should I do today?'],
  };
  static String offerTitle(OfferKind k) => switch (k) {
    OfferKind.newOrders => 'New orders for today',
    OfferKind.shorter => 'Shorter version today',
    OfferKind.heavyTomorrow => 'Tomorrow is a heavy day',
    OfferKind.target => 'New calorie target',
    OfferKind.openPage => '',
  };
  static String offerTake(OfferKind k) => switch (k) {
    OfferKind.newOrders => 'Get new orders',
    OfferKind.shorter => 'Make it shorter',
    OfferKind.heavyTomorrow => 'Plan it short',
    OfferKind.target => targetAccept,
    OfferKind.openPage => 'Open',
  };
  static String offerOpen(ChatPage p) =>
      p == ChatPage.appeal ? 'Open the appeal' : 'Open ${pageName(p)}';
  static String? offerCost(OfferKind k, int? left) => switch (k) {
    OfferKind.newOrders => '$left of 2 left today.',
    OfferKind.shorter =>
      'Push-ups, squats and high knees. Half XP. $left of 2 left this week.',
    OfferKind.heavyTomorrow => '$left of 2 left this week.',
    _ => null,
  };
  static String offerKcal(int kcal) => '${_n(kcal)} kcal';
  static const offerNotNow = 'Not now';
  static const offerTaken = 'Done';
  static const offerClosed = 'No longer open';
  static const chatPartly =
      'Not everything could be changed. Check the list below.';
  static const fuelSwapsLabel = 'Lighter or higher-protein options';
  static const fuelNeedsProfile =
      'Set height, age and sex to receive a daily target.';
  static const fuelNeedsWeight =
      'Record a body check to receive a daily target.';
  static const extraTitle = '[EXTRA QUEST]';
  static const extraBody =
      'Optional. This covers part of today\'s excess; the rest evens out over '
      'the week. Skipping it costs nothing.';
  static const extraSkip = 'Not today';
  static const extraDone = 'Extra quest cleared. +20 XP.';
  static const profileTitle = 'Body profile';
  static const profileButton = 'Set body profile';
  static const profileBody =
      'Height, age and sex set your daily calorie target. Weight comes from '
      'the weekly body check.';
  static const heightField = 'Height (cm)';
  static const heightError = 'Enter 120-220 cm.';
  static const ageField = 'Age';
  static const ageError = 'Enter 18-100.';
  static const sexMale = 'Male';
  static const sexFemale = 'Female';
  static String fuelTotal(int eaten, int? target) => target == null
      ? '${_n(eaten)} kcal'
      : '${_n(eaten)} / ${_n(target)} kcal';
  static String fuelProtein(int g, int? target) =>
      target == null ? 'Protein: $g g' : 'Protein: $g / $target g';
  static String fuelMeal(int low, int high, int proteinG) =>
      '${_n(low)}-${_n(high)} kcal, $proteinG g protein';
  static String kcal(int v) => '~${_n(v)} kcal';
  static String exerciseSets(String name, int sets) => '$name x $sets';
  static String burned(int v) => 'Burned ~${_n(v)} kcal';
  static String dayBurn(int total, int workout, int steps) => [
    'Full-day burn ~${_n(total)} kcal',
    if (workout > 0) 'workout $workout',
    if (steps > 0) 'steps $steps',
  ].join(', ');
  static const dietTitle = '[DIET]';
  static const dietProtein = 'Protein target hit';
  static const dietNoSugar = 'No sugary drinks';
  static String dietWindow(String window) => 'Ate within $window';
  static String proteinTarget(int g) => 'Protein target: $g g';
  static const proteinUnknown = 'Log a body check to set your protein target.';
  static const bodyCheckTitle = '[BODY CHECK]';
  static const bodyCheckBody =
      'Weekly measurement due. Waist at the navel, then weight.';
  static const bodyCheckButton = 'Record';
  static const waistField = 'Waist at the navel (cm)';
  static const weightField = 'Weight (kg)';
  static const bodyCheckInvalid =
      '[SYSTEM] Waist must be 40-200 cm and weight 30-300 kg.';
  static const weightPanel = '[WEIGHT]';
  static const waistPanel = '[WAIST]';
  static const forecastPanel = '[1 FEB 2027]';
  static const entriesPanel = '[ENTRIES]';
  static const weighIn = 'Weigh in';
  static const last90 = '90 days';
  static const allDays = 'All';
  static const yes = 'Yes';
  static const no = 'No';
  static const skip = 'Skip';
  static const bellyQuestion = 'Is belly fat still visible?';
  static const weightLimits = 'Weight must be 30-300 kg.';
  static const average7 = 'Average of the last 7 days';
  static const weightFromCheck = "Today's weight comes from your body check.";
  static const weightChartNote = 'Dots are days, the line is the average.';
  static const fewWeights = 'Fewer than two weights in these days.';
  static const bodyFirst = 'No weight yet.';
  static const bodyFirstBody =
      'Weigh in on any day you like. Four weights over two weeks show a trend.';
  static const waistFirst = 'Your weekly body check adds your waist.';
  static const ifContinues = 'If this continues.';
  static const forecastNeeds =
      'A weight forecast appears once there is a trend.';
  static const noForecastHolding =
      'No weight forecast: your weight is holding.';
  static const noForecastUp = 'No weight forecast: your weight is going up.';
  static const forecastWeighIn = 'Weigh in again to see a weight forecast.';
  static const latestCheckUsed =
      'Your calorie, protein and water targets use this check.';
  static const tooFast =
      'This is faster than needed. Eat up to your calorie target.';
  static const fromCheck = 'Body check';
  static const fromWeighIn = 'Weigh-in';
  static const fromHealth = 'Apple Health. Change it in the Health app.';
  static const noEntries = 'Nothing entered yet.';
  static const removeEntryTitle = 'Remove this entry?';
  static const removeEntry = 'Remove';
  static String removeNamed(String entry) => 'Remove $entry';
  static String centimetres(double cm) => '${cm.toStringAsFixed(1)} cm';
  static String _kiloChange(double a, double b) =>
      '${a.toStringAsFixed(1)} → ${kilos(b)}';
  static String waistChange(double a, double b) =>
      '${a.toStringAsFixed(1)} → ${centimetres(b)}';
  static String _more(int n, String one, String many) =>
      '$n more ${n == 1 ? one : many} for a trend.';
  static String _weekly(double v, String unit) => v.abs() < holdingPerWeek
      ? 'Holding.'
      : '${v < 0 ? 'Down' : 'Up'} ${v.abs().toStringAsFixed(1)} $unit a week.';
  static String bodyLine(BodyTrend t) {
    final v = t.weeklyKg;
    if (v != null) return _weekly(v, 'kg');
    if (!t.hasWeights) return bodyFirst;
    if (t.weightsMissing > 0 && t.daysMissing > 0) {
      return '${t.weightsMissing} more '
          '${t.weightsMissing == 1 ? 'weigh-in' : 'weigh-ins'} over '
          '${t.daysMissing} more ${t.daysMissing == 1 ? 'day' : 'days'} '
          'for a trend.';
    }
    return t.weightsMissing > 0
        ? _more(t.weightsMissing, 'weigh-in', 'weigh-ins')
        : _more(t.daysMissing, 'day', 'days');
  }

  static String waistLine(BodyTrend t) {
    final v = t.weeklyWaistCm;
    return v != null
        ? _weekly(v, 'cm')
        : _more(t.checksMissing, 'body check', 'body checks');
  }

  static String weightSpoken(int days, double a, double b) =>
      'Weight on $days days, from ${a.toStringAsFixed(1)} to ${kilos(b)}';
  static String waistSpoken(int checks, double a, double b) =>
      'Waist at $checks checks, from ${a.toStringAsFixed(1)} to '
      '${centimetres(b)}';
  static String chartRange(double hi, double lo) =>
      'Highest ${hi.toStringAsFixed(1)}, lowest ${lo.toStringAsFixed(1)}';
  static String daysLeft(int d) => d == 1 ? '1 day left' : '$d days left';

  /// Null when there is nothing to say.
  static String? forecast(double? kg, double? cm) => kg == null && cm == null
      ? null
      : [
          if (kg != null) '~${kilos(kg)}',
          if (cm != null) '~${cm.round()} cm',
        ].join(', ');
  static String goalResult(BodyCheck a, BodyCheck b) =>
      '${_kiloChange(a.weightKg, b.weightKg)}, '
      '${waistChange(a.waistCm, b.waistCm)}';
  static String nextCheck(LocalDate d, LocalDate today) =>
      'Next check on ${datedDay(d, today)}.';
  static String weightEntry(String day, double kg) => '$day: ${kilos(kg)}';
  static String checkEntry(String day, BodyCheck c) =>
      '${weightEntry(day, c.weightKg)}, waist ${centimetres(c.waistCm)}';
  static const waterOnPace = 'On pace.';
  static String waterBehind(int ml) =>
      '${_n(math.max(50, (ml / 50).round() * 50))} ml behind';
  static String waterCatchUp(int ml, WaterContainer c) =>
      '${waterBehind(ml)} pace. One ${c.name} or so.';
  static String waterSpoken(int ml, int target, int? behind) => [
    waterOf(ml, target),
    if (behind == 0)
      'on pace'
    else if (behind != null)
      '${waterBehind(behind)} pace',
  ].join(', ');
  static const waterPaceMark =
      'The gold mark is where an even day would be now.';
  static const waterNoDrinks = 'Nothing logged today.';
  static const waterNoAverage = 'An average appears after the first full day.';
  static const waterAverageNote =
      'Leaves out today and days with nothing logged.';
  static const waterNoHistory = 'Nothing logged in these days.';
  static const waterNotLogged = 'not logged';
  static String waterRemove(String container, String time) =>
      'Remove $container at $time';
  static String waterAverage(int ml, int onTarget, int logged) =>
      'Average ${_n(ml)} ml. On target $onTarget of $logged '
      '${logged == 1 ? 'day' : 'days'}.';
  static const editContainers = 'Edit containers';
  static const settingsPage = 'Settings';
  static String clock(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';
  static const waterDone = 'Target reached.';
  static const waterRemindersToggle = 'Water reminders';
  static const waterRemindersBody =
      'Gentle nudges at 10:00, 13:00, 16:00 and 19:00 when behind.';
  static const containersLabel = 'Water containers';
  static const eatingWindowLabel = 'Eating window';
  static const save = 'Save';
  static const movementTitle = '[MOVEMENT]';
  static const movementDone = 'Target reached. +20 XP, AGI +1.';
  static String movementProgress(int now, int goal) =>
      '${_n(now)} / ${_n(goal)} steps';
  static String movementMinutes(int now, int goal) => '$now / $goal min';
  static String _n(int v) => v.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static String shortDate(LocalDate d) => '${d.day} ${_months[d.month - 1]}';
  static String dayValue(
    LocalDate d,
    int? value,
    int? target,
    String unit, {
    String noValue = 'no data',
  }) => [
    '${shortDate(d)}: ${value == null ? noValue : '${_n(value)} $unit'}',
    if (target != null) 'target ${_n(target)}',
  ].join(', ');
  static const todayLabel = 'Today';
  static const last7 = '7 days';
  static const last30 = '30 days';
  static const historyPanel = '[HISTORY]';
  static const averageNote = 'Averages leave out today and days without data.';
  static const notRecorded = 'Not recorded';
  static String kcalPlain(int v) => '${_n(v)} kcal';
  static const stepsPage = 'Steps';
  static const stepsToday = '[TODAY]';
  static const stepsUnit = 'steps';
  static const stepsCalories = '[CALORIES BURNED]';
  static String stepsLeft(int n) => '${_n(n)} steps to go';
  static const stepsDone = 'Step goal reached.';
  static const stepsAppleNote =
      'Active calories from Apple Health. They cover all movement, workouts '
      'included.';
  static String stepsEstimate(int kcal, {required bool inApple}) =>
      'From your steps, about ${_n(kcal)} kcal.'
      '${inApple ? ' Already part of the number above, not extra.' : ''}';
  static String stepsAverage(int n) => 'Average ${_n(n)} steps a day';
  static String activeAverage(int n) => 'Average ${_n(n)} kcal a day, active';
  static String stepsBest(LocalDate d, int n) =>
      'Best day: ${_n(n)} steps on ${shortDate(d)}';
  static const stepsNoHistory = 'No steps recorded for these days.';
  static const stepsNoData =
      'Apple Health has nothing for today yet. Pull down to refresh.';
  static const distance = 'Distance';
  static const workout = 'Workout';
  static const healthPanel = '[APPLE HEALTH]';
  static const healthTitle = 'Apple Health';
  static const healthBody =
      'Read-only steps, distance, workouts and weight. The System uses '
      'daily totals to set your movement target.';
  static const healthConnect = 'Connect Apple Health';
  static const healthConnected = '[SYSTEM] Apple Health connected.';
  static const healthDenied = '[SYSTEM] Apple Health access was not granted.';
  static const eatingWindowInvalid =
      '[SYSTEM] The eating window must start before it ends.';
  static const account = 'Account';
  static const signOut = 'Sign out';
  static const navHome = 'Home';
  static const navStats = 'Stats';
  static const navProgress = 'Progress';
  static const navSettings = 'Settings';
  static const actionFailed = '[SYSTEM] The action was rejected.';
  static const loadFailed = '[SYSTEM] The status window could not be loaded.';
  static String questSummary(int sets, int minutes) =>
      '$sets sets · ~$minutes min';

  /// Controller StateError messages mapped to the System voice.
  static const _errors = {
    'That offer is closed': '[SYSTEM] That offer is closed. Ask again.',
    'Log at least one set before finishing':
        '[SYSTEM] Log at least one set before reporting completion.',
    'Penalty Zone: clear the penalty quest first':
        '[SYSTEM] The Penalty Zone must be survived first.',
    'Today is already cleared': "[SYSTEM] Today's quest is already recorded.",
    'Emergency quest unlocks at 22:00':
        '[SYSTEM] The Emergency Quest opens at 22:00.',
    'Rest check-in opens at 23:30': '[SYSTEM] Rest check-in opens at 23:30.',
    'Say what is happening': '[SYSTEM] Say what is happening.',
    'Appeal too long': '[SYSTEM] Too many words. 500 at most.',
    'Already spoke today': '[SYSTEM] You have spoken today. The ruling stands.',
    'Too late to appeal':
        '[SYSTEM] The day is already recorded. It is too late.',
    'The System is already listening':
        '[SYSTEM] The System is listening. Wait.',
    'No appeal to follow up': '[SYSTEM] There is nothing to add to.',
    'Already followed up': '[SYSTEM] You have had your word.',
    'Tired opens at 17:00': '[SYSTEM] The Tired option opens at 17:00.',
    'Reduced days used up: 2 per 7 days':
        '[SYSTEM] Two reduced days this week. Finish the quest in full.',
    'The Hunter Assessment cannot be reduced':
        '[SYSTEM] The Hunter Assessment cannot be shortened.',
    'The System is preparing the quest':
        '[SYSTEM] The quest is not yet issued. Wait.',
    'No more new orders today': '[SYSTEM] Two new orders a day. No more.',
    'The System has closed for today':
        '[SYSTEM] The System issues no new orders tonight.',
    'Too late for new orders': '[SYSTEM] The orders changed. Try again.',
    'Today already uses a reduced path':
        '[SYSTEM] Today is already on a reduced path.',
    'This quest cannot be re-rolled': '[SYSTEM] This quest stands.',
  };

  /// User-facing text for an action error: StateError message, never
  /// a raw "Bad state:" prefix.
  static String errorMessage(Object e) {
    if (e is StateError) return _errors[e.message] ?? '[SYSTEM] ${e.message}.';
    return actionFailed;
  }

  /// Sign-in failure copy for a FirebaseAuth error code. Null means stay
  /// silent (the player cancelled Apple sign-in).
  static String? authErrorMessage(String? code) => switch (code) {
    'canceled' || 'web-context-canceled' || 'web-context-cancelled' => null,
    'wrong-password' || 'invalid-credential' =>
      '[SYSTEM] Credentials rejected. Verify and try again.',
    'user-not-found' => '[SYSTEM] No Player is registered under that email.',
    'email-already-in-use' =>
      '[SYSTEM] That email is already bound to a Player. Sign in instead.',
    'network-request-failed' =>
      '[SYSTEM] The System cannot be reached. Check your connection.',
    _ => '[SYSTEM] Sign-in failed. Try again.',
  };
}
