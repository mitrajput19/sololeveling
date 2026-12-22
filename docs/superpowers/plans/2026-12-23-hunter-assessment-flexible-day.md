# Hunter Assessment + Flexible Day Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the meaningless Stats/rank system with repeatable benchmark assessments, and make the daily quest fit a tired office day (morning availability, blocks, tired button, plan-ahead, late walk).

**Architecture:** New pure domain modules (`assessment.dart`, `day_paths.dart`) with unit tests; `GameController` wires them into existing quest/rollover/consult flows; old Rank Trial / Job Change / Monarch / weekly-review code is deleted; Stats screen and Home are rebuilt; notification slots change.

**Tech Stack:** Flutter/Dart, Riverpod 3, Firestore + local repo, Gemini, `health` package (already added).

**Spec:** `docs/superpowers/specs/2026-12-23-hunter-assessment-flexible-day-design.md` (read the "Decisions settled after review" section; it overrides earlier text).

## Global Constraints

- No core/ab exercises anywhere (assessment has no plank).
- Rank standards table (spec §1) verbatim: D 15/20/30/70%, C 25/30/40/80%, B 35/40/50/85%, A 45/50/60/90%, S 55/60/70/90%, National 65/70/80/95%, Monarch 75/80/90/95% (push-ups / goblet squat 25 lb / burpees in 3 min / SEN).
- Rank never decreases. Promotion may jump several ranks.
- Assessment every 14 days; 7 days after an assessment that failed the next-rank standards.
- Tired + walk + appeal-reduced share one cap: 2 per rolling 7 days. Plan-ahead: separate 2 per rolling 7 days. Excused: existing 2/7.
- Reduced paths (tired, walk, appeal reduced) clear the day, streak +1, XP half.
- Walk can be chosen 21:30–22:30 only; finishes any time before the day closes (01:00). Default target 4,000 steps or 40 min; manual minimum 30 min.
- Tired button available from 17:00. Plan-ahead from 18:00 to day close.
- Game day ends at 01:00. Player doc migration to `schemaVersion` 3, failure-tolerant like v2.
- New JSON fields optional on read. Work on main, no branches. No Co-Authored-By trailer.

## Review Focus

1. Player at E with no assessments ever → Stats shows the intro card, Home offers the assessment, nothing crashes (Task 4 widget test).
2. Old player docs with `trialRetryAfter`, `jobChangeDone`, rankTrial/jobChange quests stored in past days → load fine, history renders (Task 1 test).
3. Assessment left unfinished at 01:00 → carries over; streak/penalty rules as for a normal unfinished quest (Task 2 test).
4. Quest partly done in the morning, tired button in the evening → morning sets stay logged and count toward records; only remaining sets are replaced (Task 5 test).
5. Walk chosen at 22:25, steps reached at 00:40 → day clears; reached at 01:05 → day closed as missed (Task 6 test).

---

### Task 1: Assessment domain + removal of old trials

**Files:**
- Create: `lib/domain/assessment.dart`, `test/domain/assessment_test.dart`
- Delete: `lib/domain/trials.dart`, `test/domain/trials_test.dart`
- Modify: `lib/domain/models.dart` (QuestKind, PlayerState), `lib/domain/progression.dart`, `lib/domain/quest_generator.dart`, `lib/domain/system_copy.dart`, and every remaining reference (grep `rankTrial|jobChange|trialRetryAfter|buildTrial|monarchTrial`)

**Interfaces:**
- Produces:
  - `QuestKind.assessment` (new). `QuestKind.rankTrial` and `QuestKind.jobChange` remain in the enum **only for reading old JSON** (never created); mark with a comment.
  - `class RankStandard { final int pushUps, gobletSquats, burpees3min; final double sen; }` and `const Map<Rank, RankStandard> rankStandards` (table verbatim).
  - `class AssessmentResult { LocalDate date; int pushUps; int? kneePushUps; int gobletSquats; int burpees3min; double sen; double? waistCm; int? avgSteps; Rank rankAfter; }` with JSON.
  - `QuestPlan buildAssessment(ExerciseLibrary lib)` — sets: push-ups AMRAP (reps), goblet squat 25 lb AMRAP (reps), burpees `targetSeconds: 180` logged as reps count (use `loggedReps` for count). Uses library ids; add `goblet_squat_25lb` to the library if missing.
  - `AssessmentResult scoreAssessment(QuestPlan done, {required LocalDate date, required double sen, double? waistCm, int? avgSteps, required Rank current})`.
  - `Rank promotedRank(Rank current, {required int pushUps, required int gobletSquats, required int burpees3min, required double sen})` — highest rank whose standard is fully met, never below `current`.
  - `LocalDate nextAssessmentDue(List<AssessmentResult> history, LocalDate today)` — none → today; last passed next rank → last+14; else last+7.
  - `double senScore(Map<LocalDate, DayRecord> days, {required LocalDate today, required LocalDate createdAt})` — last 14 closed days from max(createdAt, today-14) to yesterday; (cleared incl. reduced + excused) / days; 0 days → 0.
  - `({String test, int current, int target})? weakestLink(AssessmentResult last, Rank current)` — largest % gap among push-ups/goblet/burpees to next rank; tie → push-ups, then goblet, then burpees; null at Monarch.
  - `PlayerState.assessments: List<AssessmentResult>` (default `[]`); remove `trialRetryAfter`, `jobChangeDone` from the model (ignored on read).

- [ ] **Step 1: Failing tests:** `promotedRank(e, 19, 15, 27, .86)` → `e` (goblet 15 < 20); `(e, 26, 31, 41, .81)` → `c`; `(c, 10,10,10,.1)` → `c` (no demotion); `nextAssessmentDue([], t)` → `t`; passed last → +14; failed → +7; `senScore` with 10 cleared, 2 excused, 2 missed in window → `12/14`; createdAt 5 days ago → denominator 5; `weakestLink` ties → push-ups; old PlayerState JSON with `trialRetryAfter`/`jobChangeDone` loads; old DayRecord with `kind: 'rankTrial'` quest loads.
- [ ] **Step 2:** `flutter test test/domain/assessment_test.dart` — FAIL.
- [ ] **Step 3:** Implement; delete trial code and its UI/event paths (`rankTrialAvailable`, job change screens/buttons, Monarch km prompt in the runner); keep titles.
- [ ] **Step 4:** Focused tests PASS; `flutter test` and `flutter analyze` clean.
- [ ] **Step 5:** Commit `feat: assessment domain, remove rank trials`.

### Task 2: Assessment in the controller + rank flow

**Files:** Modify `lib/state/game_controller.dart`, `lib/domain/rollover.dart` (if needed), `lib/domain/system_directive.dart`, `lib/services/system_brain.dart`, `lib/ui/screens/events.dart`. Test `test/state/game_controller_test.dart`, `test/services/system_brain_test.dart`.

**Interfaces:**
- Consumes: Task 1.
- Produces:
  - On load/rollover: if `nextAssessmentDue <= today` and no assessment done today, today's main quest becomes `buildAssessment` (replaces normal quest unless started; penalty day: penalty first, assessment still the main quest).
  - Finishing an assessment: `scoreAssessment` (sen from `senScore`, waist from latest body check, avgSteps from Health last 14 days if any), append to `assessments`, set `rank = promotedRank(...)`, full XP, streak +1, records updated as for any quest, events `'assessment'` and `'rankUp:<rank>'` when promoted.
  - Unfinished at day close: carries over (next day's main quest is the assessment again).
  - Remove `_reviewRank`, rulebook use, `rankReview` from SystemBrain and its schema/prompt; migration to `schemaVersion: 3` clears nothing else.
  - `brainContext` adds `assessments` (all), `nextRank` standard, `weakestLink`; orders prompt line: "Bias the next quests toward weakestLink without dropping other patterns."

- [ ] **Step 1: Failing tests:** fresh player → today's quest kind is assessment; finishing with 26/31/41 and SEN ≥ .80 → rank c, event `rankUp:c`; assessment not finished, clock past 01:00 → next day quest is assessment, streak rules as missed day; next assessment after a failed one is due in 7 days; context has `weakestLink`; SystemBrain no longer has `rankReview`.
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** PASS; full suite; analyze.
- [ ] **Step 5:** Commit `feat: hunter assessment replaces rank review`.

### Task 3: Stat points removed

**Files:** Modify `lib/ui/screens/stats_screen.dart` (allocation UI removed), `lib/state/game_controller.dart` (`allocatePoint` removed, no stat grants), `lib/domain/progression.dart` (stat gain helpers removed), `lib/domain/ai_system.dart` (AI `stats` ignored), `lib/services/system_brain.dart` (drop `stats` from quest schema). Tests accordingly.

**Interfaces:** Produces: `PlayerState.stats` and `unspentPoints` still read/written (kept, never changed). No code path grants stats.

- [ ] **Step 1: Failing test:** finishing a quest, diet, water, movement leaves `stats` and `unspentPoints` unchanged.
- [ ] **Step 2–4:** Run FAIL → implement → PASS full suite + analyze.
- [ ] **Step 5:** Commit `refactor: retire stat points`.

### Task 4: Stats screen rebuilt as Hunter Assessment

**Files:** Rewrite `lib/ui/screens/stats_screen.dart`; modify `lib/ui/screens/status_window.dart`, `lib/domain/system_copy.dart`, `lib/ui/screens/home_screen.dart` (assessment card / weakest-link line). Test `test/ui/screens_test.dart`.

**Interfaces:** Consumes Task 1–2 (`assessments`, `rankStandards`, `weakestLink`, `nextAssessmentDue`).

- [ ] **Step 1: Failing widget tests:** no assessments → intro card with Start button; three results → row `Push-ups 12 → 16 → 19` and `D: 15 ✓`; goblet row shows `5 to go`; weakest link line names Goblet Squat; next test in N days; at Monarch the gap column shows `MAX`.
- [ ] **Step 2–4:** Run FAIL → implement per spec §2 sketch using SystemPanel/tokens (invoke `ui-ux-pro-max`) → PASS + analyze.
- [ ] **Step 5:** Commit `feat: Stats screen shows the Hunter Assessment`.

### Task 5: Morning availability, blocks, tired button

**Files:** Modify `lib/state/game_controller.dart`, `lib/domain/ai_system.dart` (`pastAiCutoff`/consult timing), `lib/services/system_brain.dart` (per-set `morning: bool`), `lib/ui/screens/quest_runner_screen.dart` (Pause for later), `lib/ui/screens/home_screen.dart`, `lib/ui/screens/awakening_screen.dart` (removed or repurposed), `lib/domain/models.dart`. Create `lib/domain/day_paths.dart`. Tests: `test/domain/day_paths_test.dart`, controller and screens tests.

**Interfaces:**
- Produces:
  - `ExerciseSet.morning: bool` (default false); fallback: first sets up to 15 min estimated.
  - `int reducedPathsInLast7(Map<LocalDate, DayRecord> days, LocalDate today)` counts days whose `DayRecord.path` is `tired`, `walk`, or appeal `reduced`.
  - `enum DayPath { full, tired, walk, reduced, assessment }`; `DayRecord.path: DayPath?`.
  - Controller `useTired()`: only from 17:00, not on assessment days, cap per Global Constraints; replaces only **undone** sets with the reduced builder (from appeals) trimmed to 15–20 min; marks `path: tired`; XP half on clear.
  - Orders requested from 06:00 (consult allowed from 06:00); quest startable any time once present.
  - Runner "Pause for later" saves and pops; Home shows `% done` and minutes left.
  - Awakening: separate awakening quest, screen, reward and 07:20 slot removed; `awakeningQuest`/`awakeningDone` kept only for reading old JSON.

- [ ] **Step 1: Failing tests:** cap: 2 tired in last 6 days → `useTired` throws; tired at 16:59 throws; morning-logged sets kept after tired, records include them; clearing after tired: streak +1, XP half; pause then resume keeps progress; orders consult runs at 06:05.
- [ ] **Step 2–4:** FAIL → implement → PASS + analyze.
- [ ] **Step 5:** Commit `feat: flexible day — morning blocks, pause, tired button`.

### Task 6: Late walk and plan-ahead

**Files:** Modify `lib/state/game_controller.dart`, `lib/domain/day_paths.dart`, `lib/services/health_service.dart` (`stepsBetween(DateTime from, DateTime to)`), `lib/services/system_brain.dart` (`heavyDay` in context/prompt), `lib/domain/models.dart` (`PlayerState.heavyDayFor: LocalDate?`, `DayRecord.walk: {chosenAt, targetSteps?, targetMinutes?, done}`), `lib/ui/screens/home_screen.dart`. Tests: controller, health, screens.

**Interfaces:**
- Produces:
  - `HealthSource.stepsBetween(DateTime from, DateTime to) → Future<int?>` (Apple: `getTotalStepsInInterval`; 5 s timeout).
  - Controller `chooseWalk()`: only 21:30–22:30, not cleared, not assessment day, shared cap; target from AI orders `walkSteps` else 4,000 steps / 40 min; `refreshHealth` completes it when `stepsBetween(chosenAt, now) >= target`; manual `logWalkMinutes(int m)` requires `m >= 30` (or target minutes). Clears with `path: walk`, XP half, streak +1. After day close → no effect.
  - Controller `planHeavyDay()`: 18:00–01:00, cap 2/7; sets `heavyDayFor = tomorrow`; tomorrow's orders get `heavyDay: true`; if tomorrow's orders exist and not started, they're rebuilt. Prompt: heavy day → ~15 min morning block + ~15 min evening, or one 20-min session.

- [ ] **Step 1: Failing tests:** walk chosen 22:25, fake steps reach target at 00:40 → cleared; reached at 01:05 → that day missed; chooseWalk at 21:29 throws; manual 29 min rejected; heavy day sets flag and the orders context for tomorrow contains `heavyDay: true`; third plan-ahead in 7 days throws.
- [ ] **Step 2–4:** FAIL → implement → PASS + analyze.
- [ ] **Step 5:** Commit `feat: finish with a walk and plan a heavy day`.

### Task 7: Notifications for the flexible day

**Files:** Modify `lib/services/notification_service.dart` (`_Slot` list), `lib/domain/system_copy.dart`, `lib/domain/system_directive.dart` (warning keys), `lib/services/system_brain.dart` (warnings schema). Test `test/services/notification_schedule_test.dart`.

**Interfaces:** Slots become: 07:00 morning block (only if orders ready, not on cleared days), 19:30 evening ("what is left"), 21:30 "finish with a walk" (only if not cleared and walk available), 22:30 penalty warning and 23:30 final warning (skipped if a walk is in progress or day cleared/excused). 19:50, 22:00 emergency-quest slot and 07:20 awakening slot removed.

- [ ] **Step 1: Failing tests:** schedule for an uncleared normal day contains exactly 07:00, 19:30, 21:30, 22:30, 23:30; cleared day → none; walk in progress → no 22:30/23:30; assessment day → no 21:30 walk slot.
- [ ] **Step 2–4:** FAIL → implement → PASS + analyze.
- [ ] **Step 5:** Commit `feat: reminders follow the flexible day`.
