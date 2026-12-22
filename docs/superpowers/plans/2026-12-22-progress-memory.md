# Progress Memory Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the System remember every exercise, show real progress, enforce sane AI quests, add rest/set timing, AI Awakening, body/diet/water tracking toward the 2027-02-01 fat-loss goal, appeals, Apple Health, and a useful Progress tab.

**Architecture:** Pure domain functions in `lib/domain/` (records, body/diet/water, appeals) with unit tests; `GameController` wires them into existing commit paths (`_finishQuest`, `_logSet`, `_fetchOrders`); `brainContext` and Gemini prompts/schemas in `system_brain.dart` carry the new data; UI in `lib/ui/screens/`.

**Tech Stack:** Flutter/Dart, Riverpod 3, Firestore + local repo, Gemini over HTTP, `health` package (new), `flutter_local_notifications`.

**Spec:** `docs/superpowers/specs/2026-12-22-progress-memory-design.md`

## Global Constraints

- Goal date: `2027-02-01`. Never prescribe fasting or calorie numbers; flag loss > 1% bodyweight/week.
- No direct core/ab exercises anywhere (existing `isCoreExercise` filter applies to all AI quests incl. awakening).
- Per-quest AI stat award clamped to `0..5` per stat.
- Quest minimums: normal `>=4` distinct exercises and `>=10` sets; recovery `3`/`6`; penalty and awakening `>=3` distinct exercises.
- Rest defaults: 60 s strength, 30 s timed, 90 s after AMRAP, none after last set.
- Water target = 35 ml × latest weight, round to 0.25 L, clamp 2.5–4.0 L, +0.5 L if Daily Quest cleared. Containers default "Office bottle" 750 ml, "Home glass" 300 ml.
- Protein target = 1.6 g × latest weight. Eating window default 12:00–20:00.
- Excused appeals: max 2 per rolling 7 days, enforced in code (third → reduced).
- Only daily summary numbers from Health go to Gemini.
- Existing stats are not reset. Commits carry no Co-Authored-By trailer.
- New JSON fields must be optional on read (old Firestore docs must load).

## Review Focus

1. Old player/day docs without new fields → load with defaults, no crash (test in Tasks 2, 5, 8).
2. Same movement named differently by AI ("Push-ups" / "Push-Up") → one record (Task 1 key test).
3. Quest finished with some sets unlogged → unlogged sets never create or change records (Task 1).
4. App killed mid-rest / mid-set → timestamps already saved are kept; resuming shows next set (Task 5 test on `logSet` persistence).
5. Day rollover after an appeal or water taps → entries stay on the day they were made (Tasks 8, 9 tests with fake clock across midnight).

---

### Task 1: Exercise records domain

**Files:**
- Create: `lib/domain/records.dart`
- Test: `test/domain/records_test.dart`

**Interfaces:**
- Produces:
  - `enum RecordUnit { reps, seconds }`
  - `class ExerciseRecord { String key, name; RecordUnit unit; LocalDate firstDate, lastDate, bestDate; int firstValue, lastValue, bestValue, sessions; List<RecordSession> recent; toJson/fromJson; copyWith }` — `recent` capped at 5, newest last.
  - `class RecordSession { LocalDate date; List<int> values; }`
  - `String exerciseKey(String name)` — lowercase, `kg/lb` loads kept (`25 lb`→`25-lb`), punctuation→space, collapse spaces to `-`, strip trailing `s` from each word longer than 3 chars except words ending `ss`.
  - `Map<String, ExerciseRecord> applyQuest(Map<String, ExerciseRecord> records, QuestPlan quest, LocalDate date, String Function(ExerciseSet) nameOf)`
  - `Map<String, ExerciseRecord> rebuildRecords(Map<LocalDate, DayRecord> days, String Function(ExerciseSet) nameOf)` — applies every day's `quest` then `penaltyQuest` in date order.
  - `enum RecordEventKind { newRecord, firstClear }`; `class RecordEvent { kind, name, unit, value, int? previous }`
  - `List<RecordEvent> recordEvents(Map<String, ExerciseRecord> before, Map<String, ExerciseRecord> after)`

- [ ] **Step 1: Write failing tests**

```dart
test('key merges naming variants', () {
  expect(exerciseKey('Push-ups'), exerciseKey('Push-Up'));
  expect(exerciseKey('Goblet Squat (25 lb)'), 'goblet-squat-25-lb');
  expect(exerciseKey('Goblet Squat (25 lb)'), isNot(exerciseKey('Goblet Squat (5 kg)')));
  expect(exerciseKey('Press'), 'press');
});
test('session value is best logged set; unlogged sets ignored', () {
  // quest: push-ups logged 12, 15, null → one session value 15, values [12,15]
});
test('first, last, best and sessions update across days', () {
  // day1 12, day2 18, day3 16 → first 12, last 16, best 18 (bestDate day2), sessions 3
});
test('recent keeps last 5 sessions', () { /* 7 days → 5, oldest dropped */ });
test('seconds sets record in seconds unit', () {});
test('events: first clear and new record with previous', () {
  // before {push 16}, after {push 18, burpee 10} → [newRecord push 18 prev 16, firstClear burpee 10]
});
test('equal to best is not a new record', () {});
test('rebuildRecords equals applying days in order', () {});
test('json round trip', () {});
```

- [ ] **Step 2:** Run `flutter test test/domain/records_test.dart` — expect FAIL (file missing).
- [ ] **Step 3:** Implement `lib/domain/records.dart` per Interfaces. A set counts only if `s.done` and has `loggedReps ?? loggedSeconds`.
- [ ] **Step 4:** Run `flutter test test/domain/records_test.dart` — expect PASS.
- [ ] **Step 5:** Commit `feat: exercise records domain`.

### Task 2: Records on PlayerState, migration, quest clear

**Files:**
- Modify: `lib/domain/models.dart` (PlayerState), `lib/domain/ai_system.dart` (SystemMemory if needed), `lib/state/game_controller.dart` (`_finishQuest` ~585-610, load path)
- Test: `test/domain/models_test.dart`, `test/state/game_controller_test.dart`

**Interfaces:**
- Consumes: Task 1.
- Produces:
  - `PlayerState.records: Map<String, ExerciseRecord>` (default `{}`), `PlayerState.schemaVersion: int` (default `1` when absent).
  - `String exerciseName(ExerciseSet s, ExerciseLibrary lib)` in `records.dart` → `s.name ?? lib.byId(s.exerciseId).name`.
  - Controller events: `'record:<name>:<value>:<previous>'` and `'firstClear:<name>:<value>'` appended to the existing events list on quest clear.
  - Migration on load when `schemaVersion < 2`: `records = rebuildRecords(all stored days)`, `memory.rulebook = null`, `schemaVersion = 2`, saved once.

- [ ] **Step 1: Failing tests**
  - `PlayerState.fromJson` without `records`/`schemaVersion` → `records` empty, `schemaVersion == 1`.
  - Controller: player v1 with 3 stored cleared days and a rulebook → after load, `records` non-empty, `rulebook == null`, `schemaVersion == 2`; loading again does not rebuild (rulebook set after first load survives).
  - Controller: finishing a quest with push-ups logged above previous best emits a `record:` event and updates the record.
- [ ] **Step 2:** Run `flutter test test/domain/models_test.dart test/state/game_controller_test.dart` — FAIL.
- [ ] **Step 3:** Add fields + JSON; in `_finishQuest` compute `applyQuest` next to `_advanceLadders`; diff with `recordEvents` into `extraEvents`; migration in the controller's load/`_sync` path. Load days for backfill with `loadDays(from: player.createdAt date)`.
- [ ] **Step 4:** Run the same tests — PASS; run `flutter test` — all PASS.
- [ ] **Step 5:** Commit `feat: store exercise records and migrate past days`.

### Task 3: AI quest minimums and reward caps

**Files:**
- Modify: `lib/domain/ai_system.dart` (`parseAiQuest` 69-120)
- Test: `test/domain/ai_system_test.dart`

**Interfaces:**
- Produces: `parseAiQuest(raw, {required QuestKind kind, required Focus focus, int? baseXp})` — returns `null` when below the Global Constraints minimum for kind/focus (distinct = distinct `exerciseKey`); stats clamped `0..5`; when `baseXp != null`, xp clamped to `[baseXp ~/ 2, baseXp * 2]`.

- [ ] **Step 1: Failing tests**
  - one-exercise normal quest → `null`
  - 4 exercises / 10 sets normal → non-null; 3 exercises / 9 sets normal → `null`
  - recovery 3 exercises / 6 sets → non-null
  - awakening 3 exercises → non-null; 2 → `null`
  - stats `{vit: 1000}` → `vit == 5`
  - xp 99999 with `baseXp: 100` → 200; xp 1 → 50
- [ ] **Step 2:** Run `flutter test test/domain/ai_system_test.dart` — FAIL.
- [ ] **Step 3:** Implement; pass `baseXp: rewardXp(kind, streak: _player.streak)` from `game_controller.dart:233,242`.
- [ ] **Step 4:** Tests PASS; full `flutter test` PASS.
- [ ] **Step 5:** Commit `fix: reject thin AI quests and cap AI rewards`.

### Task 4: AI context and prompts use records

**Files:**
- Modify: `lib/domain/system_directive.dart` (`brainContext` ~180-240), `lib/services/system_brain.dart` (`_persona`, `_ordersTask`, `_reviewTask`, `_verdictTask`)
- Test: `test/domain/system_directive_test.dart`, `test/services/system_brain_test.dart`

**Interfaces:**
- Consumes: `PlayerState.records`, `exerciseName`.
- Produces: `brainContext(..., ExerciseLibrary? lib)` adds:
  - `'exercises'`: up to 30 records by `lastDate` desc, each `{name, unit, first, last, best, sessions, recent:[{date, values}]}`
  - history entries for the last 7 days add `'sets': [{name, target, logged}]`

- [ ] **Step 1: Failing tests:** context contains `exercises` with first/last/best; 31 records → 30 sent, oldest dropped; history day 3 ago has `sets` with logged values; day 10 ago has no `sets`. In `system_brain_test`, the orders prompt text contains `exercises` guidance ("Reuse exact exercise names") and the review prompt no longer mentions "ladder".
- [ ] **Step 2:** Run both test files — FAIL.
- [ ] **Step 3:** Implement. Prompt text to add:
  - `_ordersTask`: "exercises lists every movement the Player has logged with first, last and best. Reuse the exact name when prescribing the same movement. If the last session met target, raise reps, seconds or load above last; if it missed, hold. Today's quest must have at least 4 different exercises and 10 sets (recovery: 3 and 6)."
  - `_persona`: replace "no encouragement" rule with: "No cheerleading. When the record shows improvement, state it as fact with numbers, e.g. 'Push-ups: 12 → 18.'"
  - `_reviewTask`: "Judge by exercises records, consistency, and the other signals in the record. Never by ladder steps."
  - `_verdictTask`: "Compare to exercises best/last and name any improvement with numbers."
- [ ] **Step 4:** Tests PASS; full suite PASS.
- [ ] **Step 5:** Commit `feat: send exercise records to the System`.

### Task 5: Set timing log and rest values

**Files:**
- Modify: `lib/domain/models.dart` (ExerciseSet, QuestPlan), `lib/state/game_controller.dart` (`_logSet` 458-480), `lib/domain/ai_system.dart`, `lib/services/system_brain.dart` (`_setSchema`), `lib/domain/quest_generator.dart` (estimate 62-75)
- Test: `test/domain/models_test.dart`, `test/state/game_controller_test.dart`, `test/domain/quest_generator_test.dart`

**Interfaces:**
- Produces:
  - `ExerciseSet` optional fields: `DateTime? startedAt, finishedAt; int? restSeconds, restTakenSeconds`; getter `int? get durationSeconds`.
  - `int restAfter(QuestPlan q, int index)` in `quest_generator.dart`: `set.restSeconds` if set, else defaults from Global Constraints; `0` for last index.
  - `GameController.startSet(int index)` records `startedAt = _now()` and `restTakenSeconds` = seconds since previous set's `finishedAt` (null for first set). `logSet` sets `finishedAt = _now()` (and `startedAt` if missing).
  - `_setSchema` gains `restSeconds` (INTEGER); `parseAiQuest` keeps it clamped `10..300`.

- [ ] **Step 1: Failing tests:** JSON round trip with/without timing fields; `restAfter` defaults (strength 60, timed 30, after amrap 90, last 0, explicit 45 wins); controller with fake clock: `startSet(0)` at 10:00:00, `logSet(0)` at 10:00:40 → duration 40; `startSet(1)` at 10:01:40 → `restTakenSeconds == 60`; timestamps persisted (reload controller from repo → same values); estimate uses `restAfter`.
- [ ] **Step 2:** Run tests — FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Tests PASS; full suite PASS.
- [ ] **Step 5:** Commit `feat: log set timing and per-set rest`.

### Task 6: Rest timer in the quest runner

**Files:**
- Modify: `lib/ui/screens/quest_runner_screen.dart`, `lib/services/notification_service.dart`, `lib/domain/system_copy.dart`
- Test: `test/ui/screens_test.dart`

**Interfaces:**
- Consumes: `restAfter`, `startSet`, `logSet` (Task 5).
- Produces: `NotificationService.scheduleRestEnd(Duration in)` / `cancelRestEnd()`.

- [ ] **Step 1: Failing widget tests:** after logging set 0 of a 3-set quest, a rest panel shows `REST`, a countdown starting at the rest value, the next set's name, `SKIP` and `+15s`; tapping `+15s` adds 15; tapping `SKIP` starts set 1 (`startSet(1)` called); after the last set no rest panel appears.
- [ ] **Step 2:** Run `flutter test test/ui/screens_test.dart` — FAIL.
- [ ] **Step 3:** Implement: full-width panel using existing `SystemPanel` and tokens; countdown driven by a stored end time (not tick counting) so backgrounding stays correct; schedule rest-end notification when app pauses, cancel on resume/skip. When countdown hits 0, call `startSet(next)`.
- [ ] **Step 4:** Tests PASS.
- [ ] **Step 5:** Commit `feat: rest timer between sets`.

### Task 7: AI-chosen Awakening

**Files:**
- Modify: `lib/services/system_brain.dart` (`_ordersSchema`, `_ordersTask`, `DailyOrders`), `lib/state/game_controller.dart` (`_fetchOrders` ~222-253, awakening start path), `lib/domain/models.dart` (DayRecord)
- Test: `test/services/system_brain_test.dart`, `test/state/game_controller_test.dart`

**Interfaces:**
- Produces: `DailyOrders.awakening: Object?` (raw); `DayRecord.awakeningQuest: QuestPlan?` (optional JSON). Awakening runner uses `awakeningQuest ?? buildQuest(QuestKind.awakening, ...)`. Awakening sets feed records via `applyQuest` when done.

- [ ] **Step 1: Failing tests:** orders with valid `awakening` (3+ exercises) stored on today's record when awakening not done; invalid/core-only awakening → fallback template kept; not replaced after awakening done; prompt mentions "awakening: 10 minutes or less, vary daily, progress from exercises".
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** Implement; parse with `parseAiQuest(kind: QuestKind.awakening, ...)` and reject if estimate > 10 min.
- [ ] **Step 4:** PASS; full suite PASS.
- [ ] **Step 5:** Commit `feat: System chooses the daily Awakening`.

### Task 8: Body checks, diet check-in, water

**Files:**
- Create: `lib/domain/wellness.dart`
- Modify: `lib/domain/models.dart` (PlayerState, DayRecord), `lib/state/game_controller.dart`, `lib/state/settings.dart`, `lib/domain/system_directive.dart`, `lib/services/system_brain.dart`, `lib/ui/screens/home_screen.dart`, `lib/ui/screens/settings_screen.dart`, `lib/domain/system_copy.dart`, `lib/services/notification_service.dart`
- Create test: `test/domain/wellness_test.dart`

**Interfaces:**
- Produces:
  - `class BodyCheck { LocalDate date; double waistCm; double weightKg; }`; `PlayerState.bodyChecks: List<BodyCheck>` (default `[]`).
  - `bool bodyCheckDue(List<BodyCheck> checks, LocalDate today)` → true if none or last ≥ 7 days ago.
  - `class DietCheck { bool protein, noSugar, window; }`; `DayRecord.diet: DietCheck?`.
  - `class WaterEntry { String container; int ml; DateTime at; }`; `DayRecord.water: List<WaterEntry>` (default `[]`).
  - `int waterTargetMl({required double? weightKg, required bool questCleared})` — weight null → 3000 base.
  - `int proteinTargetG(double weightKg)`.
  - `class WaterContainer { String name; int ml; }`; settings provider `waterContainersProvider` (defaults per Global Constraints), `eatingWindowProvider` (default 12:00–20:00), `waterRemindersProvider` (bool, default false).
  - Controller: `addBodyCheck(double waistCm, double weightKg)` (validates 40–200 / 30–300, throws `ArgumentError`), `setDiet(DietCheck)` (XP + SEN 1 at most once per day for ≥1 yes), `addWater(WaterContainer)`, `undoWater()`; hitting target first time in a day → small XP + VIT 1 once.
  - `brainContext` adds `goal: {type: 'fatLoss', by: '2027-02-01', daysLeft}`, `bodyChecks`, and per-history-day `diet`, `waterMl`.
  - Orders prompt adds the fat-loss rules from spec §9 (flat 2 checks → raise steps/tighten diet; >1%/week → ease off; never fasting/calorie numbers).

- [ ] **Step 1: Failing tests:** `waterTargetMl(weightKg: 85, questCleared: false) == 3000` (2975→3000), `(85, true) == 3500`, `(60,false) == 2500` (clamp), `(130,false) == 4000`; `proteinTargetG(85) == 136`; `bodyCheckDue` cases; controller: diet reward granted once even if `setDiet` called twice; water over target grants VIT once; `addWater` at 23:59 then clock to 00:01 → entry stays on previous day; invalid waist throws; old JSON without fields loads.
- [ ] **Step 2:** Run `flutter test test/domain/wellness_test.dart test/state/game_controller_test.dart` — FAIL.
- [ ] **Step 3:** Implement domain + controller + context/prompt. Home: water card (two tap buttons with container names, undo, `x.x / y.y L`, "N more bottles or M glasses"), diet card (three toggles, protein grams), body-check prompt card when due. Settings: container names/volumes, eating window, water reminders toggle. Water reminders at 10:00/13:00/16:00/19:00 only when behind pace (`logged < target × elapsedFractionOf(07:00–22:00)`).
- [ ] **Step 4:** PASS; full suite PASS.
- [ ] **Step 5:** Commit `feat: body checks, diet check-in and water tracking`.

### Task 9: Appeals (talk to the System)

**Files:**
- Create: `lib/domain/appeals.dart`
- Modify: `lib/services/system_brain.dart` (new `appeal` method, schema, task), `lib/domain/models.dart` (DayRecord), `lib/state/game_controller.dart`, `lib/ui/screens/home_screen.dart`, `lib/domain/system_copy.dart`, `lib/domain/rollover.dart` (outcomes)
- Test: `test/domain/appeals_test.dart`, `test/state/game_controller_test.dart`, `test/services/system_brain_test.dart`

**Interfaces:**
- Produces:
  - `enum AppealOutcome { excused, reduced, denied }`; `class Appeal { String text; String reply; AppealOutcome outcome; DateTime at; String? followUp; String? followUpReply; }`; `DayRecord.appeal: Appeal?`.
  - `SystemBrain.appeal(Map<String, dynamic> context) → Future<AppealReply?>` with `AppealReply { outcome, reply, Object? quest }`; `NoopSystemBrain` returns `null`.
  - `AppealOutcome enforceExcuseLimit(AppealOutcome o, Map<LocalDate, DayRecord> days, LocalDate today)` — excused → reduced if 2 excused in previous 6 days.
  - Controller: `appeal(String text)` (≤500 chars, only before quest started and once per day; follow-up via `appealFollowUp(String text)` once); excused → `DayOutcome` rest day: no penalty, streak unchanged; reduced → replace quest with parsed AI quest (10–20 min, min 2 exercises) or a built-in short quest, clears count for streak, XP halved; denied → nothing changes. Brain unavailable → show a System line "The System is silent. The quest stands." and store nothing.
  - Appeals for last 30 days included in `brainContext` as `appeals`.

- [ ] **Step 1: Failing tests:** limit enforcement (2 excused in last 6 days → reduced; 2 excused 8 days ago → excused allowed); controller excused → rollover at midnight yields no penalty and streak unchanged; reduced → quest replaced and clearing it increments streak; second `appeal` same day throws; appeal after `startedAt` throws; text >500 throws; prompt contains "never order training through pain".
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** Implement; add a rollover outcome for excused days (extend the existing outcome enum, keep old values readable).
- [ ] **Step 4:** PASS; full suite PASS.
- [ ] **Step 5:** Commit `feat: appeal to the System when training is not possible`.

### Task 10: Apple Health and movement quest

**Files:**
- Modify: `pubspec.yaml` (add `health`), `ios/Runner/Info.plist` (`NSHealthShareUsageDescription`), `ios/Runner/Runner.entitlements` (HealthKit), Xcode capability
- Create: `lib/services/health_service.dart`
- Modify: `lib/state/providers.dart`, `lib/state/game_controller.dart`, `lib/domain/system_directive.dart`, `lib/services/system_brain.dart`, `lib/ui/screens/settings_screen.dart`, `lib/ui/screens/home_screen.dart`, `lib/domain/models.dart`
- Test: `test/services/health_service_test.dart`, `test/state/game_controller_test.dart`

**Interfaces:**
- Produces:
  - `abstract class HealthSource { Future<bool> requestAccess(); Future<HealthDay?> day(LocalDate d); }`; `HealthDay { int steps; double distanceKm; int activeKcal; List<({String type, int minutes})> workouts; double? weightKg; }`; `AppleHealthSource` (uses `health`), `NoHealthSource` (Android/denied → `null`).
  - Context `health: {today, last7: [...]}` only summary numbers.
  - `DailyOrders.movement: {int? steps, int? minutes, String label}`; `DayRecord.movement` + `movementDone`.
  - Controller `refreshHealth()` called on app resume: completes movement once target reached → fixed 20 XP + AGI 1 once. Body-check form pre-fills weight from `HealthDay.weightKg`.

- [ ] **Step 1: Failing tests** with a fake `HealthSource`: movement 7000 steps, fake returns 6500 → not done; 7100 → done, reward once even after second refresh; `NoHealthSource` → no `health` key in context and movement hidden; prompt mentions raising steps about +500/week toward 8–10k.
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** Implement; "Connect Apple Health" button in Settings calls `requestAccess` (never at launch). Health types: steps, distance walking/running, active energy, workouts, body mass.
- [ ] **Step 4:** PASS; full suite PASS; `flutter build ios --no-codesign` succeeds (on a Mac/CI; note in commit if not runnable on Windows).
- [ ] **Step 5:** Commit `feat: Apple Health steps and movement quest`.

### Task 11: Progress tab redesign and record moments

**Files:**
- Modify: `lib/ui/screens/progress_screen.dart` (rewrite), `lib/ui/screens/events.dart` (record events), quest-clear UI, `lib/domain/system_copy.dart`
- Create: `lib/domain/weekly_summary.dart`, `lib/ui/screens/day_detail_screen.dart`
- Test: `test/domain/weekly_summary_test.dart`, `test/ui/screens_test.dart`

**Interfaces:**
- Consumes: records (T1–2), timing (T5), wellness (T8), appeals (T9), health (T10).
- Produces: `WeekSummary weekSummary(Map<LocalDate, DayRecord> days, LocalDate weekStart, {Map<LocalDate,HealthDay>? health})` with `trainingDays, totalSets, totalReps, avgSteps?, dietDays, waterDays, recordsBroken`.

- [ ] **Step 1: Failing tests:** `weekSummary` counts for a fixture week (cleared+reduced count as training days; excused not); widget tests: Progress shows goal card with days left to 2027-02-01 and waist `start → now`; Records rows show `12 → 18 reps`; calendar day tap opens Day detail listing each set with value, time and rest, water total, diet answers and the appeal reply; a `record:` event shows `[NEW RECORD] Push-ups 18 (was 16)` and a `firstClear:` event shows `[FIRST CLEAR]`.
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** Implement layout per spec §13 using existing `SystemPanel` and tokens (invoke `ui-ux-pro-max` for spacing/type decisions); this week vs last week with ↑/↓; calendar month grid with outcome colours and small dots for diet/water/steps; trials and titles collapsed at the bottom; remove ladder section. Record events play the existing level-up sound.
- [ ] **Step 4:** PASS; full `flutter test` PASS; `flutter analyze` clean.
- [ ] **Step 5:** Commit `feat: useful Progress tab with records, goal and day detail`.
