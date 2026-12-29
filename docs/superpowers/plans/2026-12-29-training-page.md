# Training Page (Stage 2) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Training page with sets per muscle, progress, calories and past sessions, and a System that plans quests from the same muscle numbers.

**Architecture:** Counting and history are pure functions in `lib/domain`. Each AI set stores its muscles; older sets are matched by name when read. The controller sends the same `MuscleWeek` to the AI that the page draws. Older days are read by a provider only when asked for.

**Tech Stack:** Flutter, Riverpod 3, Firestore, Gemini over `http`. No new packages.

**Spec:** `docs/superpowers/specs/2026-12-29-training-page-design.md`

## Global Constraints

- Work on `main`, no feature branch. No Co-Authored-By line in commits.
- Old saved records must load. New JSON fields are optional and written only when set.
- AI output is untrusted: parse defensively, never throw. A bad muscle tag never rejects a quest.
- Muscles: chest, back, shoulders, biceps, triceps, quads, hamstrings, glutes. Main counts 1, each helping one 0.5.
- Window: the last 7 days, today included. Goal: `weeklySetTarget(rank)`.
- Unlogged sets never count. Unknown exercises are listed, never guessed or dropped.
- Missed sets are never carried over as a debt. No direct core work; core is never shown as a gap.
- Never sent to the AI: name, email, account id, sign-in details.
- No AI call and no slow read may hold the `_serial` queue. Never call `_serial` inside `_lookup`.
- All visible text goes in `SystemCopy`. Use `AriseSpace` / `AriseColors`, `SystemPanel`, `FeaturePage`. Tap targets at least 48 px; colour never carries meaning alone.
- UI tasks (5-8): use the `ui-ux-pro-max` skill first; Tasks 6 and 7 also `dataviz` for the bars and the chart.

## Review Focus

1. **An exercise name holding two muscle words** ("Romanian Deadlift to Row", "Close-Grip Push-Up", "Leg Curl"): the longest match wins, so "Leg Curl" is hamstrings, not biceps. Pinned in Task 2.
2. **A quest saved before this change, half finished on the day of the update:** it loads, counts and can be finished. Pinned in Task 2.
3. **The phone is offline when older days are opened:** what is known stays visible, with Retry. Pinned in Task 7.
4. **Start tapped twice, or while a quest started on Home is open:** one runner only. Pinned in Task 5.
5. **Everything on goal, or nothing trained for a week:** the lines read sensibly, no division by zero, no "furthest behind" when nothing is. Pinned in Task 6.

## Running checks

Full check, from the repo root (about 35 s). Run one `flutter test` at a time; parallel ones have hung on this computer.

```bash
(dart analyze > /tmp/analyze.log 2>&1) & timeout 100 flutter test > /tmp/test.log 2>&1; wait
tail -1 /tmp/test.log; tail -3 /tmp/analyze.log
```

Expected: `All tests passed!` and `No issues found!`. Format first with `dart format lib test`.

## File map

| File | Responsibility |
|---|---|
| `lib/domain/muscles.dart` | `Muscle`, `ExerciseTag`, name matching, `MuscleWeek` |
| `lib/domain/training_history.dart` | Sessions, exercise series, calories per day |
| `lib/state/older_days.dart` | `allDaysProvider`, the full history on demand |
| `lib/ui/quest_start.dart` | Which quest can start now, and opening the runner once |
| `lib/ui/screens/training/training_screen.dart` | The page and its Today and Calories panels |
| `lib/ui/screens/training/muscle_panel.dart` | Muscle bars and the exercises behind one |
| `lib/ui/screens/training/progress_panel.dart` | Progress list, all exercises |
| `lib/ui/screens/training/exercise_screen.dart` | One exercise's chart and days |
| `lib/ui/screens/training/sessions_panel.dart` | Past sessions, Show older |

---

### Task 1: Long absences keep their data

**Files:**
- Modify: `lib/state/game_controller.dart` (`_load`)
- Test: `test/state/resilience_test.dart`

**Interfaces:** none new.

- [ ] **Step 1: Failing test** `'after 70 days away the oldest unclosed day keeps its data'`: seed `lastClosedDate = today - 71` and a `cleared` day with one logged meal at `today - 70`; build the controller; expect the stored day still has outcome `cleared` and one meal.
- [ ] **Step 2: Run** `flutter test test/state/resilience_test.dart`. Expected: FAIL, outcome is `missed`.
- [ ] **Step 3: Implement.** Load from the earlier of `today - 60` and the first unclosed day (`lastClosedDate + 1`, or the created date when null).
- [ ] **Step 4: Full check, then commit** `fix: a long absence no longer overwrites a saved day`.

### Task 2: Counting muscles

**Files:**
- Create: `lib/domain/muscles.dart`
- Modify: `lib/domain/models.dart` (`ExerciseSet`)
- Test: `test/domain/muscles_test.dart`

**Interfaces:**
- Produces:

```dart
enum Muscle { chest, back, shoulders, biceps, triceps, quads, hamstrings, glutes }
enum TagKind { muscles, conditioning, other } // other: known, trains none of the eight (core, mobility)

class ExerciseTag {
  const ExerciseTag.muscles(Muscle main, [List<Muscle> helping]);
  const ExerciseTag.conditioning();
  const ExerciseTag.other();
  final TagKind kind; final Muscle? main; final List<Muscle> helping;
  Map<String, dynamic> toJson();                    // {main, helping} or {conditioning: true}
}
ExerciseTag? parseTag(Object? raw);                 // null when unusable
ExerciseTag? tagOf(ExerciseSet s, ExerciseLibrary lib); // stored tag, library, words, else null

class MuscleWeek {
  final int goal, conditioningSets;
  final Map<Muscle, double> sets;                   // all eight, 0.0 when none
  final Map<Muscle, LocalDate> lastTrained;         // main muscle only
  final Map<Muscle, Map<String, double>> byExercise; // name -> share, most first
  final Map<String, int> unknown;                   // name -> sets
  double missing(Muscle m);                         // never below 0
  List<Muscle> get ranked;                          // most missing first, enum order on a tie
  Muscle? get furthestBehind;                       // null when all are on goal
}
MuscleWeek muscleWeek(Map<LocalDate, DayRecord> days, LocalDate today, Rank rank, ExerciseLibrary lib);
```

- `ExerciseSet` gains `ExerciseTag? tag` (JSON key `tag`; in `copyWith`, `==`, `hashCode`).

- [ ] **Step 1: Failing tests**, each with exact values:
  - 3 logged `push_up` sets: chest 3, triceps 1.5, others 0; core is not a muscle here.
  - A set without a log counts nothing. Quest, penalty, awakening and extra sets count.
  - `today - 6` counts, `today - 7` does not.
  - `burpees`, `run`, `high_knees`, `mountain_climbers`, `jump_squats` are conditioning. `plank` and `mobility_flow` are `other` and appear nowhere.
  - Names without a stored tag, as `(name, main)`: `Bent-Over Row (25 lb)` back; `Romanian Deadlift (25 lb)` hamstrings; `Goblet Squat (25 lb)` quads; `Reverse Lunge` quads; `Hammer Curl (5 kg)` biceps; `Leg Curl` hamstrings; `Close-Grip Push-Up` triceps; `Pike Push-Up` shoulders; `Overhead Press` shoulders; `Overhead Triceps Extension` triceps; `Hip Thrust` glutes; `Reverse Fly (2 kg)` shoulders; `Dumbbell Floor Press` chest; `Jump Squat` conditioning; `Skater Jump` conditioning.
  - `Bear Complex` is unknown and listed with its sets.
  - `parseTag`: unknown main gives null; unknown helping names and a helping name equal to main are dropped; non-maps give null.
  - Goals: rank E 6, C 10, B 14, S 17.
  - `ranked`, `missing` and `furthestBehind` with one muscle over goal and all on goal.
  - A set stored without `tag` loads, and saves without the key.
- [ ] **Step 2: Run** `flutter test test/domain/muscles_test.dart`. Expected: FAIL, file missing.
- [ ] **Step 3: Implement.** Library lookup by `exerciseId`, then by `exerciseKey` of the name with any bracketed load removed. Library muscles map `legs`, `full body` or `heart` to conditioning (except `mobility_flow`), and ignore `core`, `obliques`, `balance`, `forearms`, `hip flexors`. The word list is ordered longest phrase first and matches whole words; conditioning words are tried before muscle words.
- [ ] **Step 4: Full check, then commit** `feat: count finished sets per muscle`.

### Task 3: The System plans with it

**Files:**
- Modify: `lib/services/system_brain.dart` (`_setSchema`, `_ordersTask`, `_extraRules`), `lib/domain/ai_system.dart` (`parseAiQuest`), `lib/domain/system_record.dart`, `lib/state/game_controller.dart` (`_context`)
- Test: `test/domain/ai_system_test.dart`, `test/domain/system_record_test.dart`, `test/services/system_brain_test.dart`, `test/state/game_controller_test.dart`

**Interfaces:**
- Consumes: `parseTag`, `muscleWeek`.
- Produces: `systemRecord(..., MuscleWeek? muscles)`, adding `muscles` to every request:

```json
{"goalPerMuscle": 10, "window": "last 7 days",
 "perMuscle": {"back": {"sets": 4, "missing": 6, "lastTrained": "2026-12-26"}},
 "conditioningSets": 9}
```

`lastTrained` is absent when unknown. All eight muscles are always listed.

- [ ] **Step 1: Failing tests:** a set with `muscles: {main: 'back', helping: ['biceps']}` keeps its tag; a set with a bad tag keeps the set without one; `conditioning: true` is kept; the context's `muscles` equals `muscleWeek` for the same days; the schema lists only the eight names; the orders prompt contains `goalPerMuscle`; tags survive a controller save and reload.
- [ ] **Step 2: Run** the four files in one command. Expected: FAIL.
- [ ] **Step 3: Implement.** In the set schema add `muscles` `{main, helping, conditioning}`, with `main` and `helping` as enums. Add to `_ordersTask`:

```text
- muscles on every set: main (one) and helping (0 to 3), from chest, back,
  shoulders, biceps, triceps, quads, hamstrings, glutes. For burpees, jumps,
  runs and other cardio set conditioning=true instead.
- muscles in the record: finished sets per muscle in the last 7 days against
  goalPerMuscle (a helping muscle counts half). Fill the muscles missing most
  first. Add no more to a muscle at its goal. Do not train a muscle hard if
  lastTrained was yesterday. Spread what is missing over the coming days: it
  is a direction, not a debt, and never a reason for a longer session.
  heavyDay, eating well under target, recovery, status, penalties, appeals and
  weakestLink come first. The brief may name the gap with its numbers.
```

  Add the first bullet to `_extraRules` too. The verdict and food prompts do not change.
- [ ] **Step 4: Full check, then commit** `feat: the System plans from sets per muscle`.

### Task 4: Training history

**Files:**
- Create: `lib/domain/training_history.dart`, `lib/state/older_days.dart`
- Test: `test/domain/training_history_test.dart`, `test/state/older_days_test.dart`

**Interfaces:**
- Produces:

```dart
class TrainingSession { final LocalDate date; final Focus? focus; final DayOutcome? outcome; final int sets, kcal; }
/// Days with at least one finished set, newest first.
List<TrainingSession> trainingSessions(Map<LocalDate, DayRecord> days, PlayerState p);
/// Sessions of one exercise, oldest first; quest and penalty sets, as records count them.
List<RecordSession> exerciseSeries(String key, Map<LocalDate, DayRecord> days, ExerciseLibrary lib);
/// One entry per day, oldest first; null where nothing was trained.
List<({LocalDate date, int? kcal})> trainingKcal(Map<LocalDate, DayRecord> days, PlayerState p, LocalDate today, int count);
/// Every saved day since the Player began. autoDispose; loaded days win over read ones.
final allDaysProvider = FutureProvider.autoDispose<Map<LocalDate, DayRecord>>(...);
```

- [ ] **Step 1: Failing tests:** sessions skip days with no finished set and sum all four quests; kcal uses `weightOn` that day; the series keys names with `exerciseKey`, merges quest and penalty sets of one day, and drops unlogged sets; `trainingKcal` gives null, never 0, for untrained days; `allDaysProvider` returns a day 100 days old together with today's unsaved-to-repo state, and rebuilds after a user switch.
- [ ] **Step 2: Run** both files. Expected: FAIL.
- [ ] **Step 3: Implement.** The provider watches `repositoryProvider`, reads `loadDays(from: created date)` once, and overlays `GameView.days` and today.
- [ ] **Step 4: Full check, then commit** `feat: training sessions and exercise history`.

### Task 5: One way to start a quest

**Files:**
- Create: `lib/ui/quest_start.dart`
- Modify: `lib/ui/screens/home_screen.dart`
- Test: `test/ui/quest_start_test.dart`; `test/ui/screens_test.dart` stays green unchanged

**Interfaces:**
- Produces:

```dart
enum QuestAction { start, resume, none }
class QuestStart { final QuestAction action; final QuestKind? kind; final String label; final String? reason; }
/// The main quest's button now. `reason` says why it is `none`: penalty owed,
/// the System still preparing, walk chosen, cleared, rest day.
QuestStart questStart(GameView v);
/// Runs [QuestStart]; ignores taps while one is in flight.
Future<void> runQuest(BuildContext context, WidgetRef ref, QuestStart s);
```

- [ ] **Step 1: Failing tests:** the result for normal, assessment, return day, in progress with and without logged sets, penalty owed, awaiting the System, walk pending, cleared, excused. Double tap opens one runner.
- [ ] **Step 2: Run** `flutter test test/ui/quest_start_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** by moving the decision and the in-flight guard out of `home_screen.dart`; Home uses both. No change in what Home shows.
- [ ] **Step 4: Full check, then commit** `refactor: Home and Training start quests the same way`.

### Task 6: Training page: today, muscles, calories

**Files:**
- Create: `training_screen.dart`, `muscle_panel.dart` (in `lib/ui/screens/training/`), `test/ui/training_screen_test.dart`
- Modify: `lib/domain/system_copy.dart`

**Interfaces:**
- Consumes: `muscleWeek`, `questStart`, `runQuest`, `trainingKcal`, `DayBars`, `RangePicker`.
- Produces: `TrainingScreen()`, `SystemCopy.muscleLine(MuscleWeek)`.

Lines: `Back is furthest behind: 4 of 10 sets.` / `All muscles on goal.` / with nothing trained in 7 days: `Nothing trained in the last 7 days.` Halves show as `4.5`, whole numbers without a decimal.

- [ ] **Step 1: Failing widget tests:** each of the three lines; Today shows focus, sets, minutes and Start, which opens the runner; the reason replaces the button when it is `none`; the verdict shows after clearing; muscles are listed furthest behind first with `4 / 10`; tapping one lists its exercises; conditioning and "Not counted" lines appear only when there are any; calories switch 7 / 30, are labelled an estimate, and give the average per training day; over goal the bar is full, not overflowing; 320 px wide at twice the text size has no overflow; every bar has a spoken label.
- [ ] **Step 2: Run** `flutter test test/ui/training_screen_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Full check, then commit** `feat: Training page with sets per muscle`.

### Task 7: Progress and past sessions

**Files:**
- Create: `progress_panel.dart`, `exercise_screen.dart`, `sessions_panel.dart` (in `lib/ui/screens/training/`), `test/ui/training_history_test.dart`
- Modify: `training_screen.dart`, `lib/domain/system_copy.dart`

**Interfaces:**
- Consumes: `PlayerState.records`, `exerciseSeries`, `trainingSessions`, `allDaysProvider`, `DayDetailScreen`.
- Produces: `ExerciseScreen({required String recordKey})`.

- [ ] **Step 1: Failing widget tests:** the five most recently trained exercises show first, latest and best with their unit; "All exercises" lists the rest; tapping one opens its page with the best set per session, best ever and each day's sets; one session shows its numbers and no line; the last 7 sessions show with focus, sets and kcal, and open the day page; "Show older" adds days beyond 60; a failed read keeps what is known, says older days could not be read, and Retry works; empty history says so; 320 px wide at twice the text size has no overflow; the chart has a spoken summary.
- [ ] **Step 2: Run** `flutter test test/ui/training_history_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.** The list uses `player.records` (whole history, no read). The exercise page starts with the loaded days and fills in when `allDaysProvider` answers.
- [ ] **Step 4: Full check, then commit** `feat: exercise progress and past sessions`.

### Task 8: Home tile and a look at the result

**Files:**
- Modify: `lib/ui/screens/home_tiles.dart`, `lib/domain/system_copy.dart`, `test/ui/home_tiles_test.dart`

- [ ] **Step 1: Failing widget tests:** a full-width Training tile stands above the others with `Back 4 / 10`, or `All muscles on goal`, or `Nothing trained in 7 days`; it opens `TrainingScreen`; it has a spoken label; the other four stay two per row.
- [ ] **Step 2: Run** `flutter test test/ui/home_tiles_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Render** Home, Training and an exercise page at 390 px with a real font in a temporary test, look at the images, fix what is wrong, delete the test.
- [ ] **Step 5: Full check, then commit** `feat: Training tile on Home`.
- [ ] **Step 6: Report as open until the Player confirms on the iPhone:** new quests fill the gaps without getting too long; few exercises land in "Not counted"; "Show older" loads quickly.
