# Progress Memory: real numbers, visible progress, rest, Apple Health

Date: 2026-12-22. Status: draft for approval.

## Why

The Player trains almost daily but feels no progress. Root causes in the code:

1. The AI never sees past performance. `brainContext` sends 14 days of history
   as outcome + "setsDonePct" only; logged reps exist only for today's
   not-yet-done quest. The AI cannot progress what it cannot see.
2. Ladders (and therefore the rank rulebook, which cites ladder steps) only
   advance when a logged set's `exerciseId` equals the ladder's library id.
   AI quests use `ai:<slug>` ids, so after 12 clears every ladder still shows
   `hitStreak 0`. Rank-up is effectively unreachable.
3. `parseAiQuest` clamps AI stat awards to `0..2^20`, which is how VIT reached
   1111. Stats are meaningless as a result.
4. Nothing enforces a minimum quest size; the AI sometimes issues one exercise.
5. Awakening is a fixed template; rest between sets is estimated but never
   enforced.

Success for the Player: **seeing numbers go up ("push-ups 12 → 18") and doing
things they could not do before.**

Primary goal (set 2026-12-22): **visible belly-fat loss by 2027-02-01**
(about 6 weeks). Belly fat cannot be spot-reduced and comes mainly from a
modest calorie deficit; training preserves muscle; walking adds burn. A
realistic target is 0.5–1% bodyweight per week and a smaller waist, not a
flat stomach. The app must not push crash dieting.

## Goals

- Every exercise the Player logs is remembered by name, with first / last /
  best values, and sent to the AI.
- The Player sees progress: before → now per exercise, and a clear moment when
  a record is broken or an exercise is done for the first time.
- Rank is judged on real records and consistency, and is reachable.
- Rest timer between sets.
- Awakening varies and progresses.
- Steps / walking / workouts from Apple Health feed the AI and can be quests.
- AI quests have a sane minimum size and sane stat awards.
- Fat-loss tracking toward 2027-02-01: weekly waist + weight, daily light
  diet check-in, steps target; the AI adjusts from these.

## Non-goals

- Calorie or macro counting, meal logging, food databases.
- Android Health Connect. Writing data to Apple Health.

## Anti-goals

- Progress numbers that lie (double-counting, records from unfinished sets).
- Sending raw health data anywhere beyond the daily summary numbers the AI needs.
- Encouraging extreme deficits, fasting, or weight-loss targets faster than
  1% bodyweight per week.

## Approaches considered

- **A. Track every exercise by name (chosen by the Player).** Per-exercise
  records keyed by normalized name; ladders become context, not the gate.
  Keeps AI variety and dumbbell freedom.
- B. Force the AI onto ladder exercises. Ladders/rank work as built, but loses
  variety and free dumbbell use. Rejected.

## Design

### 1. Exercise records (domain + storage)

- New `ExerciseRecord { key, name, unit (reps|seconds), firstDate, firstValue,
  lastDate, lastValue, bestValue, bestDate, sessions, recent: [{date, values}] }`
  with `recent` capped at the last 5 sessions.
- Key: normalized slug of the display name (lowercase, strip punctuation,
  collapse whitespace, singularize trailing "s", keep the load e.g.
  `goblet-squat-25-lb`). Library exercises use their library name so built-in
  and AI quests share records.
- A session's value = best logged set of that exercise in that quest (reps or
  seconds). Only completed sets count. One update per exercise per quest.
- Stored on `PlayerState` as `records: Map<String, ExerciseRecord>` (player
  doc in Firestore + local repo, same path as ladders today).
- **Backfill:** on first load after the update, rebuild records from all stored
  `DayRecord`s so past training counts.
- Updated in the same commit that clears a quest (where `_advanceLadders` runs
  now). Ladders keep advancing as today, but nothing depends on them.

### 2. AI context and prompts

- `brainContext` adds `exercises`: each record as `{name, first, last, best,
  sessions, recent}` (most recent 30 exercises by `lastDate` to bound size).
- `history` days gain `sets: [{name, target, logged}]` for the last 7 days.
- Orders prompt: "Reuse exact exercise names from `exercises` when prescribing
  the same movement. Progress from `last`/`best`: beat them when the last
  session hit target; hold when it missed."
- Persona: the System may state records factually ("Record broken: Push-ups 18.
  Previous: 16.") — recognition, still no cheerleading.
- Verdict prompt receives the records for today's exercises so it can name
  improvements.

### 3. Rank

- Rank-review prompt judges on `exercises` records + consistency, never ladder
  steps. Because the stored rulebook cites ladder steps, it is cleared once on
  migration so the AI writes a new records-based rulebook at the next review.
  Past verdicts are kept.

### 4. Quest validation and stat caps

- Normal daily quest: at least 4 distinct exercises and 10 sets; recovery
  day: 3 exercises / 6 sets; penalty and awakening: 3 exercises. Otherwise
  reject and keep the built-in fallback quest.
- Per-quest stat award clamped to 0..5 per stat; XP clamped to a sane band
  around the built-in reward for that kind (builder picks the band).
- Existing inflated stats are left as is (the Player can see them; resetting
  progress is not ours to decide). Called out to the Player.

### 5. Progress UI

- Progress screen: new "Records" section replacing the ladder section. Each row:
  exercise name, `first → best` (e.g. `12 → 18 reps`), sessions count, and a
  small trend of the `recent` values. Sorted by most recently trained.
- Quest-clear screen: a `[NEW RECORD]` line per broken record (`Push-ups 18
  (was 16)`) and `[FIRST CLEAR]` for an exercise done for the first time; plays
  the existing level-up sound.
- Follows the app's existing System-panel visual style and tokens.

### 6. Rest timer

- `ExerciseSet` gains optional `restSeconds`; AI schema includes it per set.
  Defaults when absent: 60 s for strength sets, 30 s for timed/conditioning,
  90 s after an AMRAP set; none after the last set.
- Quest runner: after a set is logged, a full-width rest countdown with Skip and
  +15 s, showing the next set's name. A local notification fires when rest ends
  if the app is backgrounded.
- Time estimates use the same rest values.

### 7. Awakening by AI

- Daily orders schema adds `awakening` (same quest schema, ≤10 min, no core).
  Prompt: vary it daily, progress from its records.
- Parsed and stored like the main quest if Awakening is not started; fixed
  template remains the fallback.

### 8. Apple Health (iOS)

- `health` Flutter package; HealthKit capability + `NSHealthShareUsageDescription`;
  read-only: steps, walking/running distance, active energy, workouts.
- Permission asked once from Settings ("Connect Apple Health"), not at launch.
- Daily context adds `health: { last7: [{date, steps, distanceKm, activeKcal,
  workouts:[{type, minutes}]}], today: {...} }`. Only these summary numbers are
  sent to Gemini.
- Daily orders schema adds optional `movement: {steps?, minutes?, label}`
  side quest (e.g. "Walk 7,000 steps"). Shown on Home with live progress from
  Health; auto-completes when Health reaches the target; awards a small fixed
  XP + AGI 1. Not required for the Daily Quest or penalties.
- Without permission or on Android, the movement quest is simply hidden.

### 9. Fat-loss tracking (goal: 2027-02-01)

- **Weekly body check** (once per week, from Home when due): waist in cm at the
  navel, weight in kg (pre-filled from Apple Health body mass if available).
  Stored as `BodyCheck { date, waistCm, weightKg }` list on `PlayerState`.
  Progress screen shows `start → now` for both, days left to the goal date,
  and weekly change. Sanity-check inputs (waist 40–200 cm, weight 30–300 kg).
- **Daily diet check-in** (any time that day, on Home): three yes/no items:
  protein target hit, no sugary drinks, ate within the planned window. Protein
  target = 1.6 g × latest weight, shown in grams. Each "yes" = small XP + SEN 1
  max per day. Stored on `DayRecord` as `diet: {protein, noSugar, window}`.
  Eating window defaults to 12:00–20:00, editable in Settings.
- **Steps:** movement quest (section 8) is the main lever; AI sets the target
  from the last 7 days, raising it gradually (about +500/week) toward ~8–10k.
- **AI context** adds `goal: {type: fatLoss, by: 2027-02-01, daysLeft}`,
  `bodyChecks`, and last-7-day `diet` results. Orders prompt: favour
  conditioning density and full-body work; if waist/weight flat for 2 checks,
  raise steps or tighten diet orders before adding training volume; if loss
  exceeds 1%/week, say so and ease off. Never prescribe fasting or calorie
  numbers.
- Brief and verdict may cite body checks ("Waist 94 → 91 cm. 24 days remain.").
- Rank rulebook may count consistency of diet check-ins and steps alongside
  training records.

### 10. Talking to the System (appeals)

- Home shows "Speak to the System" until the Daily Quest is started or the
  day closes. The Player writes what is happening and why they cannot train
  (free text, max 500 chars). One appeal per day plus one follow-up reply.
- The AI receives the appeal, the record (recent misses, past appeals and
  their outcomes for 30 days, body checks, health) and returns one of:
  - **excused**: genuine reason (illness, injury, travel, emergency). Today
    becomes a rest day: no penalty, streak held (not increased), Daily Quest
    removed. May attach a light optional task (e.g. walk 4,000 steps).
  - **reduced**: tired, busy, sore. Quest replaced with a shorter one
    (10–20 min) that counts as a full clear for streak, reduced XP.
  - **denied**: no real reason, or appeals overused. Quest stands; normal
    penalties apply. The System states why.
- The System's reply is shown in its voice. Appeals and verdicts are stored on
  `DayRecord` (`appeal: {text, reply, outcome, at}`) and in AI context, so
  frequent excuses are noticed. Injury or illness mentions: the System says to
  rest and see a doctor if serious, never orders training through pain.
- Builder's guardrail: at most 2 "excused" per rolling 7 days, enforced in
  code regardless of AI output (a third becomes "reduced").

### 11. Detailed set log

- Each `ExerciseSet` records `startedAt`, `finishedAt` (local timestamps),
  derived `durationSeconds`, and `restTakenSeconds` (actual rest before it,
  incl. skips/+15s). Quest records `startedAt`/`finishedAt` already partly
  exist; add total active vs rest time.
- AI context gets per-exercise recent sets with duration and rest taken, plus
  the time of day trained, so it can note e.g. "rest is running long" or
  "you train best at 07:00".
- Quest-clear screen and day history show: start/end time, total time, each
  set with value, time taken and rest taken.

### 12. Water

- Two containers, set in Settings with volumes: "Office bottle" (Milton steel
  bottle, default 750 ml) and "Home glass" (steel glass, default 300 ml). The
  Player can edit names and volumes.
- Home shows a water card: two big tap buttons (+1 bottle, +1 glass), an undo,
  and `1.8 / 3.0 L`. Stored on `DayRecord` as `water: [{container, ml, at}]`.
- Daily target = 35 ml × latest weight, rounded to 0.25 L, clamped 2.5–4 L;
  +0.5 L on days with a Daily Quest cleared. Shown as containers left
  ("2 more bottles or 4 glasses").
- Hitting the target = small XP + VIT 1 (once per day). Included in AI context
  (last 7 days) and the rank rulebook's consistency signals.
- Optional gentle reminders (10:00, 13:00, 16:00, 19:00) only if behind pace;
  toggle in Settings.

### 13. Progress tab redesign (replaces heatmap + ladders screen)

Purpose: answer "am I getting better, and what do I fix this week?" Top to
bottom:

1. **Goal card:** days left to 2027-02-01; waist and weight `start → now`
   with change; a small line chart of body checks.
2. **This week vs last week:** training days, total sets, total reps/volume,
   avg steps, diet check-ins hit, water days hit. Each with ↑/↓ arrow.
3. **Records:** section 5 list (first → best, trend), newest records first,
   with a "Records broken this week: N" header.
4. **History calendar:** month grid, each day coloured by outcome (cleared,
   reduced, excused, missed, penalty) with small dots for diet/water/steps hit.
   Tapping a day opens **Day detail**: start/end time, every set with value,
   time and rest, steps, diet answers, water total, any appeal and the
   System's reply.
5. Trials and titles collapsed at the bottom.

Stats tab stays as is apart from the stat cap fix.

## Left to the builder

- Exact normalization edge cases and tests for the slug.
- XP band for AI quests.
- Layout details of the Records list and rest screen within existing tokens.
- Refresh cadence for Health on Home (on resume is enough).

## Build order

1. Records + backfill + AI context + prompts + quest validation + stat caps.
2. Progress UI + new-record moments + rank rulebook reset.
3. Rest timer.
4. AI Awakening.
5. Apple Health + movement quest.
6. Body checks + diet check-in + water + goal in AI context.
7. Appeals.
8. Set timing log.
9. Progress tab redesign.

Because of the Feb 1 deadline, the builder may move step 6 (minus the Health
weight prefill) to right after step 1.
