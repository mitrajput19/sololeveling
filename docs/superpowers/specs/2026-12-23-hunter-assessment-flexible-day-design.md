# Hunter Assessment + Flexible Day

Date: 2026-12-23. Status: draft for approval. Builds on
`2026-12-22-progress-memory-design.md` (records, body checks, water, diet,
appeals, Apple Health, Progress tab — all shipped on main).

## Why

1. The Stats screen is useless to the Player: STR/AGI/VIT/SEN are spendable
   points with no link to real ability (VIT reached 1111). The Player wants it
   to answer **"am I actually getting stronger, and what should I improve?"**
   Daily quest numbers can't answer that because the AI varies exercises,
   sets and reps; only repeated identical tests can.
2. The Player misses workouts because **they are tired after office or get
   unavoidable work** (office 9:15–18:45, wakes 07:00, home ~19:15–19:30).
   Today the quest notification lands at 19:50, warnings escalate to 23:30,
   the quest must be done in one sitting, and the only tired-day option is
   arguing with the System (appeal).

## Goals

- Stats becomes a **Hunter Assessment**: same tests every 14 days, test
  history, gap to next rank, and an automatic weakest link the AI trains.
- Rank is earned by passing published standards in an assessment.
- The daily quest fits a real workday: available from morning, splittable
  into blocks, a one-tap tired option, a plan-ahead option, and a late walk
  (21:30–22:30) as a valid way to finish the day.

## Non-goals

- Changing records, body checks, diet, water, appeals or Health (reuse them).
- Leaderboards, social features, streak freezes for sale.

## Anti-goals

- No core/ab work in assessment (existing Rank Trial plank is removed).
- Tired mode must not become the default: hard weekly cap.
- Never force a morning; morning is a bonus, never required.

## Approaches considered

Stats:
- **Hunter Assessment (chosen).** Repeated benchmark tests; stats = test
  scores; rank = pass standards; weakest link drives AI focus.
- Stats derived from daily records. Rejected: daily numbers vary with
  programming, so trends are noisy.
- Keep game points + add a report. Rejected: two sets of numbers, one
  meaningless.

Daily attendance:
- **Flexible day (chosen).** Morning unlock, two blocks, tired button,
  plan-ahead, late walk.
- Morning-first. Rejected: Player unsure; a missed morning risks the day.
- Evening-only softening. Rejected: still trains at lowest energy daily.

## Design

### 1. Hunter Assessment

- **Tests** (same every time, no core):
  - STR: max Push-ups in one set (full push-ups; knee push-ups allowed and
    recorded separately until the Player reaches 10 full); max Goblet Squat
    (25 lb) in one set.
  - AGI: Burpees completed in 3 minutes.
  - VIT: waist (cm) from the latest body check; plus average daily steps over
    the last 14 days when Apple Health is connected.
  - SEN: share of days in the last 14 that were cleared or excused.
- **Schedule:** first assessment offered the next day after this ships (sets
  the baseline). Then every 14 days. On assessment day the Assessment
  replaces the main Daily Quest (it clears the day; ~15 min plus warm-up).
  If missed, it stays available on following days until done (the day's
  normal quest still applies).
- **Rank standards** (my call, editable in code as one table; tuned for
  bodyweight + 2 kg / 5 kg / 25 lb dumbbells): to reach the next rank the
  Player must meet all STR/AGI standards and SEN in one assessment.

  | Rank | Push-ups | Goblet Squat 25 lb | Burpees/3 min | SEN |
  |---|---|---|---|---|
  | D | 15 | 20 | 30 | 70% |
  | C | 25 | 30 | 40 | 80% |
  | B | 35 | 40 | 50 | 85% |
  | A | 45 | 50 | 60 | 90% |
  | S | 55 | 60 | 70 | 90% |
  | National | 65 | 70 | 80 | 95% |
  | Monarch | 75 | 80 | 90 | 95% |

  VIT (waist/steps) is shown with progress toward the fat-loss goal but does
  not gate rank (body composition shouldn't block strength ranks).
- **Replaces:** the existing Rank Trials (`lib/domain/trials.dart`,
  `QuestKind.rankTrial`, `trialRetryAfter`, `rankTrialAvailable` event) and the
  weekly AI rank review (`_reviewRank`, rulebook). Job Change and Monarch
  trial flows: builder keeps them only if they don't depend on the removed
  pieces; otherwise remove and note it. Past titles stay.
- **Stats migration:** STR/AGI/VIT/SEN become derived values for display
  (latest assessment scores); stored `stats` and `unspentPoints` are kept in
  the player doc but no longer shown or granted; point allocation UI removed.
  XP/levels stay.
- **Weakest link:** the STR/AGI test with the largest % gap to the next rank
  standard (tie → STR first). Sent to the AI as `focus: {test, current,
  target}`; orders prompt: "bias the next 14 days toward the weakest link
  without dropping other patterns." Shown on Stats and Home.
- **AI context:** `assessments` (all results) and `nextRank` standards.

### 2. Stats screen (rebuilt)

```
[HUNTER ASSESSMENT]   next test in 5 days
STR  Push-ups      12 → 16 → 19    D: 15 ✓
     Goblet Squat  10 → 14 → 15    D: 20  ▓▓▓▓▓▓▓░ 5 to go
AGI  Burpees/3min  18 → 22 → 27    D: 30  ▓▓▓▓▓▓▓▓ 3 to go
SEN  Showed up     71% → 86%       D: 70% ✓
VIT  Waist 94 → 91 cm · steps 5.2k → 6.8k/day
[WEAKEST LINK] Goblet Squat. The System is adding squat volume.
Level 12 · E-Rank · Streak 4 · XP bar
```

Before the first assessment: a card explaining the test and a Start button.

### 3. Flexible day

- **Morning availability:** AI daily orders are requested from 06:00 (today
  they are fetched later; keep the existing cutoff logic for replacing an
  unstarted quest). Quest is startable from 06:00.
- **Blocks:** a quest can be done in parts. The runner allows "Pause for
  later" after any set; progress persists (sets already store timing). The
  day clears when all sets are done, by any number of sittings before the
  day closes (01:00). Home shows `% of today's quest done` and minutes left.
- **Morning block:** the existing Awakening becomes the "Morning block": the
  first ~15 min of today's quest (the AI orders mark which sets are the
  morning block; fallback = first sets up to ~15 min). Doing it is optional;
  it shortens the evening. Awakening's separate reward is dropped; XP comes
  from the quest.
- **Tired button** (Home + runner, evening only, from 17:00): replaces the
  remaining sets with a 15–20 min version (reuse the reduced-quest builder
  from appeals) that clears the day for streak, XP halved. **Max 2 per rolling
  7 days**, enforced in code; shares the cap with appeal "reduced" outcomes
  (together ≤ 2/week). Then the button shows when it's available again.
- **Plan ahead** (Home, 18:00–01:00): "Tomorrow is heavy" → tomorrow's orders
  get `heavyDay: true`; AI makes a ~15-min morning block + ~15-min evening
  block (or one 20-min session) and the evening notification moves to 19:30
  with a short-quest message. Max 2 per rolling 7 days.
- **Late walk (21:30–22:30):** if the day isn't cleared by 21:30, the Player
  can choose "Finish with a walk": remaining sets are replaced by a walk of
  N steps/minutes (AI sets N from history; default 4,000 steps or 40 min).
  Auto-completes from Apple Health steps (counting steps taken after the
  choice); without Health, a manual "Walk done (minutes)" with a minimum of
  30 min. Clears the day with reduced XP. Counts against the tired cap.
- **Notifications:** replace the 19:50 "quest arrived" with: 07:00 morning
  block available (only if orders ready), 19:30 evening reminder showing what
  is left, 21:30 "finish with a walk" if not cleared. Keep emergency /
  penalty warnings at 22:30/23:30 but skip them if the walk is in progress.
  The existing evening escalation copy is shortened.

## Constraints

- All new JSON fields optional on read; player doc migration via
  `schemaVersion` 3 (guarded like v2, failure-tolerant).
- Game day still ends at 01:00.
- No Co-Authored-By trailer on commits; work on main.

## Left to the builder

- Exact UI layout within existing SystemPanel/tokens (use ui-ux-pro-max).
- How the AI marks morning-block sets (schema field per set or a count).
- Whether Job Change/Monarch trials survive the removal.
- Copy wording in the System voice.

## Decisions settled after review (my calls, Player said "start coding")

1. **Rank promotion.** Current rank is kept (E today). On completing an
   assessment, the controller promotes to the highest rank whose STR, AGI and
   SEN standards are all met in that assessment (can jump several). Rank is
   permanent: no demotion. Rank is independent of level/XP.
2. **Baseline counts.** The first assessment can promote. Failed standards:
   the next assessment unlocks after 7 days instead of 14. No minimum floor.
3. **Old trials removed.** Rank Trials, Job Change and Monarch trials are
   removed (they gate on the old flow and include a plank). Titles already
   earned stay.
4. **Day-clearing rules.**

   | Path | Clears day | Streak | SEN | XP | Cap |
   |---|---|---|---|---|---|
   | Full quest (any number of blocks) | yes | +1 | yes | full | — |
   | Tired button | yes | +1 | yes | half | shared 2 / rolling 7 days |
   | Finish with a walk | yes | +1 | yes | half | shared (same 2) |
   | Appeal reduced | yes | +1 | yes | half | shared (same 2) |
   | Appeal excused | rest day | held | yes | none | existing 2 / 7 |
   | Assessment | yes | +1 | yes | full | — |

   On an assessment day the Assessment is the quest. It can be paused and
   resumed like any quest. Tired and walk are not offered on that day. If it
   isn't done, it carries to the next day and that day's normal quest is
   replaced by it. Plan-ahead has its own cap of 2 per rolling 7 days.
5. **SEN.** Window = the last 14 closed game days, starting no earlier than
   the player's createdAt. SEN = (cleared + excused days) ÷ days in window.
   Today is excluded.
6. **Walk.** Steps are counted from the moment "Finish with a walk" is
   chosen (Health total-steps query from that time to now). 21:30–22:30
   gates when the walk can be *chosen*; it can be finished any time before
   the day closes at 01:00.
7. **Plan ahead.** Stored on the player as `heavyDayFor: LocalDate`. Read
   when that date's orders are built. If orders for that date already exist
   and the quest hasn't started, they are rebuilt.
8. **Fallbacks.** If AI orders fail, the built-in quest is used. Morning
   block = first sets up to about 15 minutes. The weakest-link bias adds
   one extra set of that movement when it exists in the library.
9. **Other features on assessment days.** Water, diet, movement and body
   checks all still apply. Notification times are fixed in code, so no
   user settings need migrating.
