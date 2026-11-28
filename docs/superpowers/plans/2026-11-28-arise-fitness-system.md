# ARISE Fitness System Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A personal Flutter iOS app that acts as a Solo-Leveling-style "System": daily home-fitness quests, XP/levels/stats/ranks over a 4–6 month program, penalties for missed days, synced to Firebase.

**Architecture:** All game rules live in a pure-Dart `domain/` layer (no Flutter, no Firebase imports) driven by an injectable `Clock`, so rollover/penalty/progression logic is fully unit-tested. A `GameRepository` interface persists state; the Firestore implementation (offline persistence on) is the only cloud touchpoint and never decides outcomes. Riverpod wires domain + repository + notifications into the UI.

**Tech Stack:** Flutter (stable, Dart ≥3.5), flutter_riverpod, firebase_core, firebase_auth, cloud_firestore, sign_in_with_apple, flutter_local_notifications, timezone, flutter_timezone, google_fonts, flutter_test.

**Spec:** `docs/superpowers/specs/2026-11-28-arise-fitness-system-design.md`

## Global Constraints

- iOS only target (iOS 15+); run from Xcode on the user's Mac with their paid Apple Developer account. No TestFlight/App Store setup.
- Must work fully offline after first sign-in; Firestore offline persistence enabled.
- All game logic on-device from the device's local calendar date; Firestore is storage only.
- `lib/domain/**` must not import `package:flutter`, `firebase_*`, or `cloud_firestore`.
- Equipment universe: bodyweight, dumbbells 2 kg, 5 kg, 11.3 kg (25 lb). No bar, no bench.
- Main quest ≤ 35 min estimated; Fatigued ≈ 12 min; Emergency ≈ 7 min; Penalty ≈ 10 min.
- XP loss never reduces level. Penalties never stack beyond one.
- Dark mode only. Original "System window" visuals; no copied Solo Leveling art, logos, or character names.
- 1-year program: S-rank ~week 22–26, National Level ~week 33–39, Monarch ~week 44+, Level 100 ≈ week 49–52, Day-365 Monarch Trial.
- Every 6th program week (weeks since `createdAt`) is a Recovery Period: sets × 0.6, rounded up, min 1.
- Final set of every strength exercise is AMRAP ("stop 1–2 reps before failure"); reps range 8–25.
- All user-facing System text lives in `lib/domain/system_copy.dart`, original lines in the spec §11b voice (no verbatim show script).
- No nutrition/protein features.

## Review Focus

1. Fresh install restoring data last saved weeks ago → exactly one Return of the Hunter, XP loss applied once (Task 5 test `long gap collapses to single return`).
2. Quest started 23:50, finished 00:40 → counts for the previous date; finished 01:05 → does not (Task 2 test `midnight grace`).
3. App foregrounded twice the same morning → rollover idempotent, no double XP loss (Task 5 test `rollover is idempotent`; Task 9 test `applyRollover twice`).
4. App killed mid-quest → logged sets restored on relaunch (Task 9 test `in-progress quest survives reload`).
5. First launch offline (sign-in impossible) → clear "Connect to awaken the System" screen with retry, no crash (Task 10 widget test `offline first launch shows connect screen`).

---

## File Structure

```
pubspec.yaml
assets/exercises.json                 # exercise library + ladders (bundled data)
lib/main.dart                         # Firebase init, ProviderScope
lib/app.dart                          # MaterialApp, theme, routing by auth/state
lib/core/clock.dart                   # Clock interface + SystemClock
lib/core/local_date.dart              # LocalDate value type + questDateFor()
lib/domain/models.dart                # PlayerState, DayRecord, Stats, enums, QuestPlan, ExerciseSet
lib/domain/progression.dart           # XP curve, level, rank gates, rewards, XP loss
lib/domain/rollover.dart              # catch-up rollover → today's status + XP delta
lib/domain/exercise_library.dart      # parse exercises.json, Ladder, ExerciseDef
lib/domain/ladder.dart                # ladder advancement from logged reps
lib/domain/quest_generator.dart       # rotation + quest plans (normal/fatigued/emergency/penalty/return/trial/job change)
lib/domain/trials.dart                # rank-up trial thresholds + evaluation, job change, Monarch Trial
lib/domain/system_copy.dart           # every System message string (created in Task 11)
lib/data/game_repository.dart         # abstract repository
lib/data/memory_repository.dart       # in-memory impl (tests)
lib/data/firestore_repository.dart    # Firestore impl
lib/services/auth_service.dart        # Apple / email / anonymous sign-in
lib/services/notification_service.dart# schedule System messages
lib/state/game_controller.dart        # Riverpod Notifier: load, rollover, start/log/finish quest, allocate stats
lib/state/providers.dart
lib/ui/theme/tokens.dart              # colors, type scale, spacing, radii
lib/ui/widgets/system_panel.dart      # glowing translucent panel + open animation
lib/ui/widgets/system_message.dart    # "[SYSTEM]" typed text
lib/ui/screens/connect_screen.dart
lib/ui/screens/sign_in_screen.dart
lib/ui/screens/home_screen.dart
lib/ui/screens/quest_runner_screen.dart
lib/ui/screens/stats_screen.dart
lib/ui/screens/progress_screen.dart
lib/ui/screens/settings_screen.dart
lib/ui/overlays/level_up_overlay.dart
test/...                              # mirrors lib/
```

---

### Task 1: Project scaffold

**Files:** Create: Flutter project at repo root (`d:\Mit Projects\sololeveling`), `pubspec.yaml`, `.gitignore`, `analysis_options.yaml`, `lib/core/clock.dart`, `test/core/clock_test.dart`

**Interfaces:**
- Produces: `abstract class Clock { DateTime now(); }`, `class SystemClock implements Clock`, `class FixedClock implements Clock { FixedClock(this.time); DateTime time; }` (in `clock.dart`, used by all tests).

- [ ] **Step 1:** `git init`; run `flutter --version` (expect stable ≥3.24). If missing, stop and tell the user to install Flutter.
- [ ] **Step 2:** `flutter create --org com.arise --project-name arise --platforms ios .` (keep `docs/`).
- [ ] **Step 3:** Add dependencies listed in Tech Stack via `flutter pub add`; add `assets/exercises.json` to pubspec assets; set iOS deployment target 15.0 in `ios/Podfile` and Xcode project.
- [ ] **Step 4:** Write `clock_test.dart`: `FixedClock(DateTime(2026,1,1,20)).now() == DateTime(2026,1,1,20)`. Implement `clock.dart`. Delete the counter template test.
- [ ] **Step 5:** `flutter test` → PASS; `flutter analyze` → no issues.
- [ ] **Step 6:** Commit `chore: scaffold ARISE flutter project`.

### Task 2: LocalDate and quest-date attribution

**Files:** Create `lib/core/local_date.dart`, `test/core/local_date_test.dart`

**Interfaces:**
- Produces: `class LocalDate implements Comparable<LocalDate>` with `year, month, day`, `LocalDate.fromDateTime(DateTime)`, `LocalDate.parse('2026-11-28')`, `String toKey()` (yyyy-mm-dd), `LocalDate addDays(int)`, `int daysUntil(LocalDate other)`, `int get weekday` (1=Mon), `==`/`hashCode`.
- Produces: `LocalDate questDateFor({required DateTime startedAt, required DateTime finishedAt})`.

- [ ] **Step 1: Write failing tests**

```dart
test('addDays crosses month/year and DST safely', () {
  expect(LocalDate(2026,12,31).addDays(1), LocalDate(2027,1,1));
  expect(LocalDate(2026,3,7).addDays(2), LocalDate(2026,3,9));
});
test('daysUntil', () => expect(LocalDate(2026,11,28).daysUntil(LocalDate(2026,12,3)), 5));
test('midnight grace', () {
  final s = DateTime(2026,11,28,23,50);
  expect(questDateFor(startedAt: s, finishedAt: DateTime(2026,11,29,0,40)), LocalDate(2026,11,28));
  expect(questDateFor(startedAt: s, finishedAt: DateTime(2026,11,29,1,5)), LocalDate(2026,11,29));
  expect(questDateFor(startedAt: DateTime(2026,11,29,0,10), finishedAt: DateTime(2026,11,29,0,30)), LocalDate(2026,11,29));
});
```

- [ ] **Step 2:** `flutter test test/core/local_date_test.dart` → FAIL (undefined).
- [ ] **Step 3:** Implement. Date arithmetic via `DateTime.utc(y,m,d)` to avoid DST. Grace rule: if started date < finished date and finishedAt ≤ 01:00 of finished date → started date; else finished date.
- [ ] **Step 4:** Tests PASS.
- [ ] **Step 5:** Commit `feat: LocalDate and midnight-grace quest dating`.

### Task 3: Domain models

**Files:** Create `lib/domain/models.dart`, `test/domain/models_test.dart`

**Interfaces (Produces):**
- `enum StatType { str, agi, vit, sen }`
- `enum Rank { e, d, c, b, a, s, national, monarch }`
- `enum Focus { push, legs, pull, recovery }`
- `enum QuestKind { normal, fatigued, emergency, penalty, returnOfHunter, rankTrial, jobChange, awakening }`
- `enum DayOutcome { cleared, clearedFatigued, clearedEmergency, missed }`
- `enum TodayStatus { normal, penaltyZone, returnOfHunter }`
- `class Stats { final int str, agi, vit, sen; Stats add(StatType t, int n); Map toJson(); factory fromJson }`
- `class ExerciseSet { final String exerciseId; final int? targetReps; final int? targetSeconds; final int? loggedReps; final int? loggedSeconds; bool get done; }`
- `class QuestPlan { final QuestKind kind; final Focus focus; final List<ExerciseSet> sets; final int estimatedMinutes; }`
- `class DayRecord { final LocalDate date; final DayOutcome? outcome; final QuestPlan? quest; final QuestPlan? penaltyQuest; final bool penaltyCleared; final DateTime? startedAt; final DateTime? finishedAt; final String timeZone; final bool awakeningDone; final bool restCheckIn; }`
- `class PlayerState { final int totalXp; final Stats stats; final int unspentPoints; final Rank rank; final int streak; final int totalClears; final int rotationIndex; final Map<String,LadderPosition> ladders; final Set<String> titles; final LocalDate? lastClosedDate; final TodayStatus todayStatus; final LocalDate? trialRetryAfter; final bool jobChangeDone; final DateTime createdAt; }`
- `class LadderPosition { final int step; final int reps; final int hitStreak; }`
- All with `copyWith`, `toJson`/`fromJson` (dates as `toKey()` strings, enums as `.name`).

- [ ] **Step 1:** Failing test: `PlayerState.initial(DateTime(2026,11,28))` round-trips through `toJson`/`fromJson` equal (all fields); `DayRecord` round-trip incl. nested `QuestPlan`. Initial: totalXp 0, stats all 5, rank e, rotationIndex 0, streak 0.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement (hand-written json, no codegen). **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat: domain models`.

### Task 4: Progression (XP curve, levels, ranks, rewards)

**Files:** Create `lib/domain/progression.dart`, `test/domain/progression_test.dart`

**Interfaces (Produces):**
- `int xpToNext(int level)` = `200 + 2 * level`
- `int cumulativeXpForLevel(int level)` (XP needed to reach `level` from 1; level 1 = 0)
- `int levelForXp(int totalXp)` capped at 100
- `int xpIntoLevel(int totalXp)`
- `const rankLevelGates = {Rank.d: 10, Rank.c: 21, Rank.b: 35, Rank.a: 47, Rank.s: 60, Rank.national: 78, Rank.monarch: 92}`
- `int programWeek(PlayerState p, LocalDate today)` (1-based weeks since createdAt) and `bool isRecoveryWeek(int week)` = `week % 6 == 0`
- `Rank? nextRankEligible(PlayerState p)` — next rank whose level gate is met (trial still required)
- `int rewardXp(QuestKind kind, {required int streak})`: base normal 100, fatigued 70, emergency 30, penalty 20, returnOfHunter 60, rankTrial 150, jobChange 200, awakening 10; multiplier `1 + min(streak, 10) * 0.02`, rounded. Penalty/awakening not multiplied.
- `int xpLoss(int totalXp)` = `min(xpIntoLevel(totalXp), 100)` (never de-levels)
- `Stats statGainsFor(QuestKind kind, Focus focus)`: push/pull → str+1; legs → str+1, agi+1; recovery → vit+1, sen+1; emergency/fatigued → +1 to focus's primary stat only; penalty → vit+1; awakening → sen+1.
- `const pointsPerLevel = 3`

- [ ] **Step 1: Failing tests**

```dart
test('curve', () {
  expect(cumulativeXpForLevel(1), 0);
  expect(cumulativeXpForLevel(2), 202);
  expect(levelForXp(201), 1); expect(levelForXp(202), 2);
  expect(levelForXp(9999999), 100);
});
test('pacing hits spec rank windows at ~110 xp/clear, 5.5 clears/week', () {
  double week(int lvl) => cumulativeXpForLevel(lvl) / 110 / 5.5;
  expect(week(10), inInclusiveRange(3, 4.5));
  expect(week(21), inInclusiveRange(7, 9.5));
  expect(week(35), inInclusiveRange(12, 14.5));
  expect(week(47), inInclusiveRange(17, 19.5));
  expect(week(60), inInclusiveRange(22, 26));
  expect(week(78), inInclusiveRange(33, 39));
  expect(week(92), inInclusiveRange(42, 47));
  expect(week(100), inInclusiveRange(47, 52));
});
test('recovery weeks', () {
  expect([for (var w = 1; w <= 18; w++) if (isRecoveryWeek(w)) w], [6, 12, 18]);
});
test('reward with streak bonus caps at +20%', () {
  expect(rewardXp(QuestKind.normal, streak: 0), 100);
  expect(rewardXp(QuestKind.normal, streak: 30), 120);
  expect(rewardXp(QuestKind.penalty, streak: 30), 20);
});
test('xp loss never de-levels', () {
  final xp = cumulativeXpForLevel(5) + 40;
  expect(xpLoss(xp), 40);
  expect(levelForXp(xp - xpLoss(xp)), 5);
  expect(xpLoss(cumulativeXpForLevel(5) + 150), 100);
});
```

- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. (If pacing test fails, adjust only the `xpToNext` constants, not the test windows.)
- [ ] **Step 5:** Commit `feat: progression curve and rewards`.

### Task 5: Rollover engine

**Files:** Create `lib/domain/rollover.dart`, `test/domain/rollover_test.dart`

**Interfaces:**
- Consumes: Task 3 models, Task 4 `xpLoss`.
- Produces: `class RolloverResult { final PlayerState player; final List<DayRecord> closedDays; }` and `RolloverResult rollover({required PlayerState player, required Map<LocalDate, DayRecord> days, required LocalDate today})`.

Algorithm (spec §10b rules 1, 2, 8):
```
if player.lastClosedDate == null: lastClosed = createdAt date - 1 day (first day can't be missed before it starts)
if lastClosed >= today - 1: return unchanged (idempotent)
for d in (lastClosed+1 .. today-1):
  rec = days[d]; cleared = rec?.outcome in {cleared, clearedFatigued, clearedEmergency}
  wasPenaltyDay = (status entering d was penaltyZone)
  if !cleared: mark rec outcome=missed; misses++ (consecutive)
  if cleared: misses = 0; (penalty-day clear requires rec.penaltyCleared, else treated as missed)
final status:
  trailing consecutive misses == 0 → normal (unless status carried was penaltyZone and today not yet resolved)
  == 1 and previous status was not penaltyZone → penaltyZone
  >= 2, OR 1 miss on a penaltyZone day → returnOfHunter
XP loss applied once if new status != normal; streak = 0 if any miss.
lastClosedDate = today - 1
```

- [ ] **Step 1: Failing tests** (helper `cleared(d)` / no record = missed)

```dart
test('no gap → unchanged', ...);               // lastClosed = yesterday
test('one miss → penaltyZone, xp loss once, streak 0', ...);
test('two misses → returnOfHunter, single xp loss', ...);
test('long gap collapses to single return', ...); // 40 days, totalXp drops by exactly xpLoss(original)
test('missed penalty day → returnOfHunter', ...); // status penaltyZone, day had outcome cleared but penaltyCleared=false
test('miss then clear → normal', ...);          // misses not trailing
test('rollover is idempotent', () {
  final r1 = rollover(player: p, days: days, today: t);
  final r2 = rollover(player: r1.player, days: {...days, for (final d in r1.closedDays) d.date: d}, today: t);
  expect(r2.player.totalXp, r1.player.totalXp);
  expect(r2.closedDays, isEmpty);
});
test('first day after install is never a miss', ...); // createdAt today
test('level never decreases', ...);
```

- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat: catch-up rollover engine`.

### Task 6: Exercise library and ladders

**Files:** Create `assets/exercises.json`, `lib/domain/exercise_library.dart`, `lib/domain/ladder.dart`, tests for both.

**Interfaces (Produces):**
- `class ExerciseDef { id, name, cue, muscles, equipment ('bodyweight'|'db2'|'db5'|'db11'), measure ('reps'|'seconds'), stat }`
- `class Ladder { id, family ('push'|'squat'|'hinge'|'pull'|'core'|'conditioning'|'shoulder'|'arms'), List<String> steps }`
- `class ExerciseLibrary { static ExerciseLibrary fromJson(String); ExerciseDef byId(String); Ladder ladder(String id); List<Ladder> ladders; }`
- `int repCeilFor(String equipment)` = 25 for `db2`/`db5`, 20 for bodyweight/`db11`; `const repFloor = 8; const secondsFloor = 20, secondsCeil = 120;`
- `LadderPosition advance(LadderPosition pos, Ladder ladder, {required int finalSetAmrap, required List<int> loggedPerSet, required bool timed})` — target sets all met and `finalSetAmrap ≥ target + 3` → target +1 rep (or +5 s); final-set AMRAP ≥ ceil for 2 consecutive sessions (`hitStreak`) and not last step → step+1, reps = floor. Any target set missed: no change, hitStreak 0. Last step at ceil: unchanged.

Ladder content (spec §9 + 1-year table; each ≥ 8 steps so content lasts 52 weeks): push (wall, incline, knee, full, slow-tempo 3s down, decline, diamond, archer-assisted, archer, decline-archer, pseudo-planche), squat (bodyweight, goblet-5, goblet-11, split-squat, split-squat-11, bulgarian, bulgarian-11, skater squat, box pistol, assisted pistol, pistol), hinge (glute bridge, single-leg bridge, RDL-11, slow RDL-11, single-leg RDL-5, single-leg RDL-11, single-leg RDL-11 pause, nordic-negative assisted), pull (DB row-5 two-arm, row-11 two-arm, single-arm row-11, slow-eccentric row-11, table row, table row feet elevated, pause single-arm row-11, single-arm table row assisted), core (plank s, long-lever plank s, hollow hold s, dead bug, lying leg raise, hollow rock, side plank s, L-sit on chairs tuck s), conditioning (jumping jacks s, high knees s, squat thrusts, burpees, burpee-tuck, interval walk-run min, run min), shoulder (lateral raise-2, front raise-2, DB press-5, Arnold press-5, pike push-up, elevated pike push-up, wall-walk hold s, wall handstand hold s), arms (curl-5, hammer curl-5, curl-11, chair dip, close push-up, tempo curl-11, slow chair dip, diamond-to-close ladder).

- [ ] **Step 1:** Failing tests: library loads; every ladder ≥ 6 steps; every step id resolves to an ExerciseDef; only allowed equipment values. Ladder: `advance` raises reps when all sets hit; promotes after 2 ceiling sessions; resets hitStreak on a miss; never exceeds last step.
- [ ] **Step 2:** FAIL. **Step 3:** Write JSON (name + one-line form cue each) and code. **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat: exercise library and progression ladders`.

### Task 7: Quest generator

**Files:** Create `lib/domain/quest_generator.dart`, `test/domain/quest_generator_test.dart`

**Interfaces:**
- Consumes: models, library, ladders.
- Produces:
  - `const rotation = [Focus.push, Focus.legs, Focus.pull, Focus.push, Focus.legs, Focus.pull, Focus.recovery]`
  - `Focus focusFor(PlayerState p, LocalDate today, {required bool recoveryThisWeek})` — `rotation[p.rotationIndex % 7]`, except Sunday with `!recoveryThisWeek` → recovery.
  - `QuestPlan buildQuest(QuestKind kind, PlayerState p, Focus focus, ExerciseLibrary lib)`
  - `int estimateMinutes(QuestPlan q)` — reps × 3 s + seconds + 60 s rest between sets + 2 min warm-up.

Compositions:
- normal push: push ladder, shoulder ladder, core ladder, arms; legs: squat, hinge, conditioning, core; pull: pull ladder, shoulder (rear/press alternate), arms, core; recovery: fixed 15 min mobility/walk list.
- weekly sets per muscle family by rank (spec §9): E 6, D–C 10, B 14, A–monarch 17. With 2 sessions/week per focus, sets per exercise = ceil(weeklyTarget / 2 / exercisesHittingThatMuscle), max 5; if estimate > 35 min drop sets from the last exercise until ≤ 35.
- each strength exercise's last set has `amrap: true` (add `final bool amrap` to `ExerciseSet` in Task 3).
- legs quests end with a 5–8 min interval finisher from the conditioning ladder.
- recovery focus = 30-min brisk walk (single timed set) + 5 min mobility.
- recovery week (`isRecoveryWeek`) → every set count × 0.6, rounded up, min 1.
- fatigued: first 2 exercises × 1 set + 1 conditioning burst (≈ 12 min).
- emergency: fixed circuit 3 rounds of (push current step × 8, squat step × 10, plank 20 s) ≈ 7 min.
- penalty: survival circuit 4 rounds of (burpee-step × 8, bodyweight squat × 15, plank 30 s) ≈ 10 min.
- returnOfHunter: normal composition at 1 set per exercise, reps = repFloor.
- rankTrial / jobChange: built by Task 8.
- First set in every plan is the "start tiny" set (lowest-effort exercise first, e.g. squats).

- [ ] **Step 1:** Failing tests: rotation advances only via `rotationIndex`; Sunday recovery override; weekly set totals per muscle within ±2 of rank target (non-recovery week); recovery week sets = ceil(0.6×); last set of each strength exercise amrap; every normal quest for all ranks and all focuses has `estimateMinutes ≤ 35`; fatigued 9–14; emergency 5–9; penalty 8–12; all exercise ids exist and match equipment constraint.
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat: quest generator and training rotation`.

### Task 8: Trials and Job Change

**Files:** Create `lib/domain/trials.dart`, `test/domain/trials_test.dart`

**Interfaces (Produces):**
- `class TrialThreshold { final int pushReps; final int squats2min; final int plankSeconds; }`
- `const trialThresholds = { Rank.d: TrialThreshold(10, 40, 45), Rank.c: (15, 55, 75), Rank.b: (25, 70, 120), Rank.a: (35, 85, 150), Rank.s: (45, 100, 180), Rank.national: (50, 110, 210) + archerPerSide 5 + elevatedPikeReps 8 }` — push reps counted as full push-ups or harder; for D, knee push-ups count. Add optional fields `archerPerSide`, `elevatedPikeReps`, `pistolPerLeg`, `walkRunKm` (default 0).
- Monarch rank-up (level 92): `(50, 120, 240) + archerPerSide 8`.
- `bool monarchTrialUnlocked(PlayerState p, LocalDate today)` = `p.rank == Rank.monarch && programDay >= 365`; thresholds: 50 push-ups one set, `archerPerSide 10`, `pistolPerLeg 1`, `walkRunKm 5` (the 5 km may be done on a separate day within 7 days; record each component). Pass → title `"Monarch"`. This trial is the only quest allowed to exceed 35 min (because of the 5 km component).
- `QuestPlan buildTrial(Rank target)`; `bool trialPassed(Rank target, {required int pushReps, required int squats, required int plankSeconds})`
- `PlayerState applyTrialResult(PlayerState p, Rank target, bool passed, LocalDate today)` — pass: rank = target, +150 XP via `rewardXp`, title `"Rank ${target.name.toUpperCase()} Hunter"`; fail: `trialRetryAfter = today + 3 days`.
- `bool jobChangeUnlocked(PlayerState p)` = `p.totalClears >= 14 && !p.jobChangeDone`
- `QuestPlan buildJobChange(PlayerState p, ExerciseLibrary lib)` — normal quest +1 set each + 3-min max-rep burpee finisher, ≤ 35 min. Clear → title `"Job Change: Shadow Initiate"`, `jobChangeDone = true`.

- [ ] **Step 1:** Failing tests for thresholds (incl. national/monarch skill fields), pass/fail, retry date, unlock at exactly 14 clears, job change ≤ 35 min, Monarch Trial locked on day 364 and unlocked day 365 at monarch rank, Monarch Trial passes only when every component is met.
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit `feat: rank trials and job change`.

### Task 9: Repository + GameController

**Files:** Create `lib/data/game_repository.dart`, `lib/data/memory_repository.dart`, `lib/state/game_controller.dart`, `lib/state/providers.dart`, `test/state/game_controller_test.dart`

**Interfaces:**
- `abstract class GameRepository { Future<PlayerState?> loadPlayer(); Future<void> savePlayer(PlayerState p); Future<Map<LocalDate, DayRecord>> loadDays({required LocalDate from}); Future<void> saveDay(DayRecord d); }`
- `class GameView { final PlayerState player; final DayRecord today; final QuestPlan? activeQuest; final List<String> pendingEvents; }` (events: `'levelUp:12'`, `'rankTrialAvailable:d'`, `'penalty'`, `'return'`, `'jobChange'`)
- `class GameController extends AsyncNotifier<GameView>` with: `Future<void> refresh()` (load → rollover → save closed days → generate today's plan if absent), `Future<void> startQuest(QuestKind kind)` (kind ∈ normal/fatigued/emergency/returnOfHunter/rankTrial/jobChange; blocked except `penalty` while `todayStatus == penaltyZone && !today.penaltyCleared`; emergency only after 22:00), `Future<void> logSet(int index, {int? reps, int? seconds})` (persists immediately), `Future<void> finishQuest()` (dates via `questDateFor`, applies reward, stat gains, ladder advance, rotationIndex+1, streak+1, totalClears+1, level-up events, unspentPoints += 3 per level gained; cancels today's warnings), `Future<void> allocatePoint(StatType t)`, `Future<void> completeAwakening()` (+10 XP, sen+1, once/day), `Future<void> restCheckIn()` (+10 XP, vit+1, once/day, allowed 23:30–01:00 attributed to the evening's date).
- Providers: `clockProvider`, `repositoryProvider`, `libraryProvider`, `notificationServiceProvider`, `gameControllerProvider`.

- [ ] **Step 1: Failing tests** (MemoryRepository + FixedClock, notification service faked)
  - `fresh player gets normal push quest day 1`
  - `penalty zone blocks normal quest until penalty cleared, then fatigued allowed`
  - `emergency only after 22:00`
  - `finishing quest grants xp, stats, advances rotation and streak`
  - `level up adds 3 points and event`
  - `in-progress quest survives reload` (log 2 sets, new controller on same repo → sets still logged)
  - `applyRollover twice` (refresh twice → totalXp same)
  - `finish at 00:30 after 23:50 start credits previous day`
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit `feat: game controller and repository`.

### Task 10: Firebase, auth, Firestore repository

**Files:** Create `lib/data/firestore_repository.dart`, `lib/services/auth_service.dart`, `lib/ui/screens/connect_screen.dart`, `lib/ui/screens/sign_in_screen.dart`, modify `lib/main.dart`, `lib/app.dart`; Test `test/ui/connect_screen_test.dart`

**Interfaces:**
- `class FirestoreRepository implements GameRepository` — `users/{uid}` player doc, `users/{uid}/days/{yyyy-mm-dd}`. Writes are `set(merge: false)` of full objects; settings `persistenceEnabled: true, cacheSizeBytes: CACHE_SIZE_UNLIMITED`.
- `class AuthService { Stream<String?> uidChanges(); Future<void> signInWithApple(); Future<void> signInWithEmail(String email, String password, {bool create}); Future<void> signOut(); }`
- App routing: no Firebase user + offline → ConnectScreen ("Connect to awaken the System", Retry); no user + online → SignInScreen (Apple primary, email secondary); user → HomeScreen.

- [ ] **Step 1 (user action):** Ask the user to create a Firebase project, enable Auth providers Apple + Email/Password, create Firestore (production mode), then run on their machine: `dart pub global activate flutterfire_cli` and `flutterfire configure --platforms=ios` → generates `lib/firebase_options.dart`. In Xcode: add "Sign in with Apple" capability, set Team to their paid account.
- [ ] **Step 2:** Firestore rules file `firestore.rules`: `match /users/{uid}/{document=**} { allow read, write: if request.auth != null && request.auth.uid == uid; }`; tell the user to deploy it (`firebase deploy --only firestore:rules`) or paste in console.
- [ ] **Step 3:** Failing widget test `offline first launch shows connect screen` (fake auth = null, fake connectivity = offline) → expects text `Connect to awaken the System` and a `Retry` button.
- [ ] **Step 4:** Implement; test PASS; `flutter analyze` clean.
- [ ] **Step 5:** Commit `feat: firebase auth and firestore sync`.

### Task 11: Notifications

**Files:** Create `lib/services/notification_service.dart`, `test/services/notification_schedule_test.dart`

**Interfaces:**
- `class ScheduledMessage { final int id; final DateTime at; final String title; final String body; }`
- `List<ScheduledMessage> planMessages({required LocalDate from, required int days, required Set<LocalDate> clearedDates, required bool awakeningEnabled})` (pure, tested)
- `class NotificationService { Future<void> init(); Future<void> requestPermission(); Future<void> reschedule(List<ScheduledMessage> msgs); }` (uses `zonedSchedule` with local tz from `flutter_timezone`)

Messages per day (skip warnings for cleared dates), exact copy, stored in `lib/domain/system_copy.dart`:
- 07:20 (if enabled) `[AWAKENING]` / `A 2-minute ritual is available. Rise, Player.`
- 19:50 `[DAILY QUEST HAS ARRIVED]` / `Quest: Preparation to Become Strong. Begin with a single set.`
- 21:30 `[WARNING]` / `The Daily Quest remains incomplete. 2 hours remain.`
- 22:00 `[EMERGENCY QUEST]` / `Your condition is critical. Complete this before the day ends.`
- 22:30 `[WARNING]` / `Failure to complete the Daily Quest will result in an appropriate penalty.`
- 23:30 `[FINAL WARNING]` / `30 minutes remain. The Penalty Zone awaits.`

`system_copy.dart` also defines (used by Task 13): penalty `[PENALTY QUEST]` / `You have failed to complete the Daily Quest. You will now be relocated to the Penalty Zone. Survive.`; return `[THE PLAYER HAS RETURNED]` / `The System does not forget. Neither does it forgive. Begin again.`; level up `[LEVEL UP!]` / `You have reached Level {n}. {p} stat points are available.`; recovery `[RECOVERY PERIOD]` / `Your body must adapt. Reduced load this week. Do not mistake rest for weakness.`; plus job change, rank-up trial, title acquired, monarch trial, quest clear lines written in the same register.

- [ ] **Step 1:** Failing test: 7 days planned → 6 messages/day with awakening on (5 off); a cleared date keeps only its 07:20 entry (19:50, 21:30, 22:00, 22:30, 23:30 dropped); ids unique; times exact.
- [ ] **Step 2:** FAIL. **Step 3:** Implement; GameController calls `reschedule` on `refresh` and `finishQuest`; permission requested after sign-in. **Step 4:** PASS. **Step 5:** Commit `feat: system notifications`.

### Task 12: Design tokens and System panel widgets

**Files:** Create `lib/ui/theme/tokens.dart`, `lib/ui/widgets/system_panel.dart`, `lib/ui/widgets/system_message.dart`; Test `test/ui/system_panel_test.dart`

- [ ] **Step 1:** Run `ui-ux-pro-max` skill for a dark "holographic system HUD" token set (Flutter stack); record choices in `tokens.dart`: background near-black blue (#05070D-ish), panel fill cyan/blue at ~8–12% opacity, glow border accent electric blue, danger red for penalty, gold for level-up; fonts via google_fonts — display: Rajdhani or Orbitron, body: Inter, system text: JetBrains Mono; spacing 4/8/12/16/24/32; radius 4 (sharp HUD look). Body text contrast ≥ 4.5:1.
- [ ] **Step 2:** Failing widget test: `SystemPanel(title: 'QUEST INFO', child: Text('x'))` renders title and child; `SystemMessage('[SYSTEM] hi')` eventually shows full text after `pumpAndSettle`.
- [ ] **Step 3:** Implement: panel = BackdropFilter blur + border with outer glow `BoxShadow`, scale/fade open animation 250 ms, respects `MediaQuery.disableAnimations`; message = typewriter effect.
- [ ] **Step 4:** PASS. **Step 5:** Commit `feat: system HUD design tokens and panels`.

### Task 13: Screens

**Files:** Create home, quest runner, stats, progress, settings screens and `level_up_overlay.dart`; Test `test/ui/screens_test.dart`

Behavior (spec §7, §11):
- **Home:** status window (name "PLAYER", level, XP bar, rank badge, 4 stats, streak, title); today's quest card with status: normal / PENALTY ZONE (red) / RETURN OF THE HUNTER; buttons: `Begin` (normal), `I'm fatigued` (fatigued), `Emergency Quest` (visible after 22:00 if not cleared), trial/job change cards when unlocked; awakening & rest check-in chips.
- **Quest runner:** shows one set at a time (start tiny), exercise name + cue, target, rep stepper / timer, `Set complete`; progress dots; finish → reward panel (XP, stat gains) → level-up overlay if leveled.
- **Stats:** allocate unspent points (+ buttons) with confirm.
- **Progress:** 8-week calendar heatmap of outcomes, trial history, ladder steps per family, titles.
- **Settings:** awakening reminder toggle, sign-out, account email/Apple display.
- Haptics: `HapticFeedback.mediumImpact` on set complete, `heavyImpact` on level up.

- [ ] **Step 1:** Failing widget tests with fake controller: home shows `PENALTY ZONE` when status penaltyZone; `Begin` disabled until penalty cleared; quest runner shows only first set initially and advances after `Set complete`; stats `+` decrements unspent.
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit `feat: app screens`.

### Task 14: Device run and verification

- [ ] **Step 1:** `flutter test` all PASS; `flutter analyze` clean; `grep -r "package:flutter\|firebase\|cloud_firestore" lib/domain` → no matches.
- [ ] **Step 2:** Write `README.md`: Mac setup (Xcode, CocoaPods, `flutter pub get`, `cd ios && pod install`, open `ios/Runner.xcworkspace`, set Team, plug in iPhone, enable Developer Mode on iPhone, Run). Note the install lasts ~1 year with the paid account.
- [ ] **Step 3 (user):** User runs on iPhone; checks sign-in, a full quest, notification arrival (set device time or wait for 19:50), airplane-mode quest then re-sync.
- [ ] **Step 4:** Commit `docs: setup and run instructions`.
