# Water and Body Pages (Stage 3) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Full Water and Body pages: pace, drinks and history; weigh-ins, trends and a forecast for 2027-02-01.

**Architecture:** Pace, trend and forecast are pure functions in `lib/domain`. Weigh-ins are stored on the Player record; Apple Health weights are read in one query and only merged for display and trend. The controller gives the System the same numbers the pages draw. The calorie target keeps reading `bodyChecks` only.

**Tech Stack:** Flutter, Riverpod 3, Firestore, `health`, Gemini over `http`. No new packages.

**Spec:** `docs/superpowers/specs/2026-12-30-water-body-pages-design.md`

## Global Constraints

- Work on `main`, no feature branch. No Co-Authored-By line in commits.
- Old saved records must load. New JSON fields (`weighIns`, `bellyVisible`) are optional and written only when set.
- Weigh-ins and Apple Health weights never change calorie target, protein, water target or burn: those read `bodyChecks` only.
- No target changes until the Player accepts it.
- Weight limits 30-300 kg, waist 40-200 cm (existing constants). One weight per day; order: weekly check, own weigh-in, Apple Health.
- Pace: even from 07:00 to 22:00 (`waterDayFraction`); within 150 ml is on pace.
- 7-day average uses the days that have a weight. Weight trend: last 28 days, at least 4 weights over at least 14 days. Waist trend: checks of the last 8 weeks, at least 3.
- Forecast date `fatLossGoalDate`; always "~" and "if this continues"; only while going down.
- Apple Health weights: last 90 days, never copied into the Player record.
- Never sent to the AI: name, email, account id, sign-in details.
- No AI call and no slow read may hold the `_serial` queue. Never call `_serial` inside `_lookup`.
- All visible text goes in `SystemCopy`. Use `AriseSpace` / `AriseColors`, `SystemPanel`, `FeaturePage`. Tap targets at least 48 px; colour never carries meaning alone. Lines on a panel use `textPrimary`; accent is hard to see there.
- Pages with something to open or switch use a `SingleChildScrollView`, not a lazy list, which closes it again when scrolled away.
- UI tasks (5-7): use the `ui-ux-pro-max` skill first; `dataviz` for the charts.

## Review Focus

1. **A wrong weight typed in (705 for 70.5, or a comma as decimal point):** out of range is refused with a message, `70,5` is read as 70.5, and a wrong but possible value can be removed, after which average and trend recover. Pinned in Tasks 3 and 6.
2. **Weights on one day from several sources, or long gaps between them:** one value per day, no made-up days, no division by zero. Pinned in Task 2.
3. **The page left open past the 01:00 day change:** drinks, pace and "due" follow the new day, and a removal never touches yesterday. Pinned in Tasks 3 and 5.
4. **"No" to belly fat while an older suggestion waits, or when already at maintenance:** one open suggestion at most, none when nothing would change. Pinned in Task 3.
5. **Opened on or after 2027-02-01:** no negative day count and no forecast into the past. Pinned in Tasks 2 and 6.

## Running checks

Full check, from the repo root (about 35 s). Run one `flutter test` at a time; parallel ones have hung on this computer.

```bash
(dart analyze > /tmp/analyze.log 2>&1) & timeout 100 flutter test > /tmp/test.log 2>&1; wait
tail -1 /tmp/analyze.log; tail -1 /tmp/test.log
```

Expected: `No issues found!` and `All tests passed!` (560 before this plan).

## File map

| File | Responsibility |
|---|---|
| `lib/domain/wellness.dart` | gains `WeighIn`, `BodyCheck.bellyVisible`, pace |
| `lib/domain/water_history.dart` (new) | days for the water chart, average, days on target |
| `lib/domain/body_trend.dart` (new) | merged weights, averages, trend, forecast |
| `lib/domain/calorie_target.dart` | gains `maintenanceSuggestion` |
| `lib/services/health_service.dart`, `lib/state/health_range.dart` | one query for weights; its provider |
| `lib/state/game_controller.dart` | weigh in, remove entries and drinks, belly answer |
| `lib/domain/system_record.dart` | body trend and water pace for the System |
| `lib/ui/screens/water/` (new) | `water_screen.dart`, `water_history_panel.dart` |
| `lib/ui/screens/body/` (new) | `body_screen.dart`, `body_check_dialog.dart`, `trend_panels.dart`, `entries_panel.dart` |
| `lib/ui/screens/home_tiles.dart` | new details on the two tiles |

`WaterCard`, `BodyCheckCard` and `lib/ui/screens/{water,body}_screen.dart` go away; `DietCard` and `GoalCard` stay.

---

### Task 1: Water pace and history

**Files:** Modify `lib/domain/wellness.dart`; create `lib/domain/water_history.dart`; test `test/domain/wellness_test.dart`, `test/domain/water_history_test.dart`.

**Interfaces:**
- Consumes: `waterDayFraction`, `waterTargetMl`, `weightOn`, `isClearedOutcome`.
- Produces:
  - `const waterPaceSlackMl = 150;`
  - `int? waterBehindMl({required int loggedMl, required int targetMl, required DateTime at})`: null before 07:00; 0 when on pace; else the gap.
  - `int waterTargetOn(DayRecord d, PlayerState p)`
  - `List<({LocalDate date, int? ml, int target})> waterDays(Map<LocalDate, DayRecord> days, PlayerState p, LocalDate today, int count)`, oldest first, `ml` null when nothing was logged.
  - `({int? averageMl, int onTarget, int logged}) waterSummary(list)`

- [ ] **Step 1: Failing tests.** Target 3000: at 06:59 null; at 14:30 (half) with 1500 → 0, 1350 → 0, 1349 → 151, 0 → 1500; at 23:00 with 2000 → 1000; over target → 0. `waterDays`: 7 entries ending today, a missing day and a day without drinks both null; a cleared day has 500 more target; a day before the first check uses the unknown-weight target. Summary leaves nulls out; all null gives `averageMl` null.
- [ ] **Step 2: Run** `flutter test test/domain/wellness_test.dart test/domain/water_history_test.dart`. Expected: FAIL, names not defined.
- [ ] **Step 3: Implement.** Use `waterTargetOn` in `GameController._waterTarget` too if it reads the same weight; keep today's behaviour.
- [ ] **Step 4: Full check, then commit** `feat: water pace and history numbers`.

### Task 2: Weigh-ins, trend and forecast

**Files:** Modify `lib/domain/wellness.dart`, `lib/domain/models.dart`; create `lib/domain/body_trend.dart`; test `test/domain/body_trend_test.dart`, `test/domain/models_test.dart`.

**Interfaces:**
- Produces:
  - `class WeighIn {LocalDate date; double weightKg}` with JSON; `PlayerState.weighIns` (`List<WeighIn>`, default empty); `BodyCheck.bellyVisible` (`bool?`).
  - `enum WeightSource { check, own, health }`
  - `Map<LocalDate, ({double kg, WeightSource source})> mergedWeights(PlayerState p, Map<LocalDate, double> health)`, sorted by date.
  - `double? averageOn(Map<LocalDate, double> kg, LocalDate day)`: that day and the six before.
  - `class BodyTrend { double? averageKg, weeklyKg, forecastKg, weeklyWaistCm, forecastWaistCm; int weightsMissing, daysMissing, checksMissing; int daysLeft; bool get tooFast; }`
  - `BodyTrend bodyTrend(PlayerState p, Map<LocalDate, double> health, LocalDate today)`

Trend: least-squares line through (day number, value), times 7. Weight forecast = `averageKg + weeklyKg / 7 * daysLeft`; waist forecast starts from the latest check. Null unless the slope is below -0.05 per week and `daysLeft > 0`. `daysLeft` is never below 0. `averageKg` null when the last 7 days hold no weight. `tooFast`: weekly loss above 1% of `averageKg`. `weightsMissing` / `daysMissing` / `checksMissing` say what is still needed, 0 when enough.

- [ ] **Step 1: Failing tests.** Same day from three sources → the check's value; own over Health. Average over days with gaps uses only real days. A steady 0.1 kg a day loss over 28 days → `weeklyKg` -0.7, forecast exact to 0.01. 3 weights, or 4 within 13 days → no trend, right missing counts; all weights on one day → no crash. Flat and rising → weekly value, forecast null. Weights older than 28 days ignored. Waist: 2 checks → `checksMissing` 1; checks older than 8 weeks ignored. Today = 2027-02-01 and 2027-03-01 → `daysLeft` 0, no forecast. 1.0 kg a week at 70 kg → `tooFast`; 0.6 → not. JSON: old Player and check load; new fields round-trip and are absent when unset.
- [ ] **Step 2: Run** `flutter test test/domain/body_trend_test.dart test/domain/models_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.** Add `weighIns` to `copyWith`, `==`, `hashCode`, JSON.
- [ ] **Step 4: Full check, then commit** `feat: weigh-ins, body trend and forecast`.

### Task 3: Controller actions

**Files:** Modify `lib/state/game_controller.dart`, `lib/domain/calorie_target.dart`; test `test/state/body_water_test.dart` (new), `test/domain/calorie_target_test.dart`.

**Interfaces:**
- Produces:
  - `Future<void> addWeighIn(double weightKg)`, `removeWeighIn(LocalDate date)`, `removeBodyCheck(LocalDate date)`, `removeWater(WaterEntry entry)`
  - `Future<void> addBodyCheck(double waistCm, double weightKg, {bool? bellyVisible})`
  - `TargetSuggestion? maintenanceSuggestion(PlayerState p, LocalDate today, String reason)`: null when the target already is `maintenanceKcal` or is unknown.
- `undoWater` is removed with its last caller in Task 5.

- [ ] **Step 1: Failing tests.** Weigh-in saved, replaced on the same day, refused at 29.9, 300.1 and NaN; `currentTarget`, protein and water target identical before and after. Removing a weigh-in, or one that is gone, is safe. Removing the only check leaves target unknown and closes an open suggestion dated that day; stored `targetKcal` of past days is unchanged. `removeWater` takes exactly one of two equal drinks, reschedules reminders, keeps XP and `waterRewarded`; an entry of yesterday after the 01:00 change does nothing. "No" → one open suggestion at maintenance, replacing an older open one, no AI call, target unchanged until `answerTarget(true)`; already at maintenance → none; "No" recorded again on a day already answered → none. "Yes" and null → the AI suggestion as before.
- [ ] **Step 2: Run** `flutter test test/state/body_water_test.dart test/domain/calorie_target_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** in the `_serial` pattern of `_addBodyCheck`.
- [ ] **Step 4: Full check, then commit** `feat: weigh in, remove entries, maintenance offer`.

### Task 4: Apple Health weights and the System

**Files:** Modify `lib/services/health_service.dart`, `lib/state/health_range.dart`, `lib/domain/system_record.dart`, `lib/state/game_controller.dart`; test `test/domain/system_record_test.dart`, `test/state/body_water_test.dart`.

**Interfaces:**
- Produces:
  - `HealthSource.weights(LocalDate from, LocalDate to) → Future<Map<LocalDate, double>>`: one query, latest sample per game day; empty without access or on failure. `NoHealthSource` returns `{}`.
  - `healthWeightsProvider`: `FutureProvider<Map<LocalDate, double>>`, last 90 days; read again after access is granted and on the 01:00 day change.
  - `systemRecord(..., BodyTrend? body, Map<LocalDate, double> weights, int? waterBehind)` adds `weights` (last 30 days: date, kg), `bodyTrend` (average, weekly change, forecasts), `bellyVisible` (latest answer) and `waterBehindMl`; each only when known.
- [ ] **Step 1: Failing tests.** The keys and values above; absent when unknown; a `bodyChecks` look-up also returns `weighIns` in range; a failing Health read still sends own weights; the context never holds name or email (extend the existing test). Weights are read outside `_serial`.
- [ ] **Step 2: Run** the two test files. Expected: FAIL.
- [ ] **Step 3: Implement.** Read weights in `_warmHealth`, cached for the day. One sentence in the shared prompt: judge the trend, never one day's weight.
- [ ] **Step 4: Full check, then commit** `feat: the System sees weight trend and water pace`.

### Task 5: Water page

**Files:** Create `lib/ui/screens/water/water_screen.dart`, `water_history_panel.dart`; delete `lib/ui/screens/water_screen.dart` and `WaterCard`; modify `system_copy.dart`, imports; test `test/ui/water_screen_test.dart`, move the water cases out of `simple_pages_test.dart`.

- [ ] **Step 1: Failing widget tests.** Line: `On pace.` / `400 ml behind pace. One Home glass or so.` / `Target reached.` / nothing before 07:00; a gap larger than any container still names one container, the largest. Bar with a pace mark and a spoken label. Both containers add. Today's drinks newest first with time, each removable with a named button; none → says so. 7/30 days chart, `not logged` for null days, average and days on target; nothing logged at all → one line, no chart. "Edit containers" opens Settings. The clock passing 01:00 shows an empty new day after a refresh. 320 px at 2x text fits.
- [ ] **Step 2: Run** `flutter test test/ui/water_screen_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement;** remove `undoWater`, its copy and its tests if nothing uses them (Food chat has an undo of its own; leave it).
- [ ] **Step 4: Full check, then commit** `feat: Water page with pace, drinks and history`.

### Task 6: Body page

**Files:** Create the four files in `lib/ui/screens/body/`; delete `lib/ui/screens/body_screen.dart`, `BodyCheckCard` and its dialog; modify `system_copy.dart`; test `test/ui/body_screen_test.dart`, move the body cases out of `simple_pages_test.dart`.

- [ ] **Step 1: Failing widget tests.** Line: `Down 0.4 kg a week.` / `Holding.` (within 0.05) / `Up 0.3 kg a week.` / what is still missing, e.g. `2 more weigh-ins for a trend.` Weigh in: `70,5` is accepted, `705` and letters show the limits, today's value is pre-filled when there is one. 30 / 90 days / all: dots for days, line for the average, spoken summary; one weight → number and no line; none → explains the first weigh-in. Waist line of every check. Forecast `~68.6 kg` with `if this continues`; not going down → no forecast; after the date → result reached, no day count. Too fast → the line about eating up to the target. Check: due / next date, weight pre-filled with the 7-day average, Yes / No / Skip; "No" shows `TargetCard` here. Entries newest first with source, removal after a confirmation; Apple Health rows have no remove button and say so. Health failing → own entries, no error. 320 px at 2x text fits.
- [ ] **Step 2: Run** `flutter test test/ui/body_screen_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.** Reuse `TargetCard`. A small painter for dots and line, sharing one scale.
- [ ] **Step 4: Full check, then commit** `feat: Body page with weigh-ins, trends and forecast`.

### Task 7: Home tiles and a look at the result

**Files:** Modify `lib/ui/screens/home_tiles.dart`, `test/ui/home_tiles_test.dart`.

- [ ] **Step 1: Failing widget tests.** Body shows the 7-day average with detail `7-day average`, else the last check; `Check due` wins. Water detail `400 ml behind` when behind, else what is left; + still works.
- [ ] **Step 2: Run** `flutter test test/ui/home_tiles_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.** The tile uses weights already read; Home starts no Health query of its own beyond `healthWeightsProvider`.
- [ ] **Step 4: Render** Home, Water and Body at 390 px with a real font, icons and shadows in a temporary test, look at the images, fix what is wrong, delete the test.
- [ ] **Step 5: Full check, then commit** `feat: Water and Body tiles show pace and average`.
- [ ] **Step 6: Report as open until the Player confirms on the iPhone:** Apple Health weights appear; weighing in is quick; pace feels right.
