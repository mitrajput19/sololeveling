# Water and Body pages (stage 3)

Date: 2026-12-30. Status: draft for approval.

Items marked (call) are the builder's proposals, not the Player's requests.
Follows stage 1 in `2026-12-29-feature-pages-food-chat-design.md` and the goal
section of the 2026-12-28 fuel design.

## Why

Both pages still show only the cards that left Home. Drinks are saved with
their time, and body checks are kept from the first one, but neither can be
seen. The Player wants every feature to be complete, and to know whether fat
is really being lost.

## Goals

- Water answers: am I on pace, what did I drink and when, how were my days.
- Body answers: is my weight going down, is my waist, how fast, and where will
  I be on 2027-02-01.
- Weighing in takes seconds, on any day, and skipping days costs nothing.

## Non-goals

- Weigh-in reminders, BMI, body fat estimates, photos.
- Drinks other than water. Writing to Apple Health.

## Anti-goals

- Judging a single day's weight. Daily ups and downs are mostly water.
- A target that moves on its own because of a weigh-in.
- Promising that fat comes off the belly first.

## Approaches

1. **Weekly check only.** Nothing new, but one odd day bends the trend.
2. **Weigh in whenever you like**, averaged by week, plus Apple Health.
3. **Daily weigh-in with a reminder.** Most data, most effort.

**The Player chose 2.**

## Water page

```
400 ml behind pace. One Home glass or so.
[WATER]     1.4 / 3.0 L   bar with a mark where the pace is now
            [+ Office bottle 750 ml] [+ Home glass 300 ml]
[TODAY]     13:10  Home glass    300 ml   remove
            09:05  Office bottle 750 ml   remove
[HISTORY]   7 or 30 days as bars with the target line
            average per day, days on target
```

- Pace is the existing one the reminders use: an even spread from 07:00 to
  22:00. Within 150 ml counts as on pace (call). Before 07:00 nothing is said.
- Being behind never asks for more than one container at a time (call).
- Any of today's drinks can be removed; this replaces "Undo". XP already paid
  for reaching the target stays, as now. Past days cannot be changed (call).
- A bar's target is the one for that day's weight and cleared quest. A day
  with nothing logged shows as "not logged", not as zero, and is left out of
  the average (call).
- Containers are still edited in Settings; the page links there (call).

## Body page

```
Down 0.4 kg a week.
[WEIGHT]    70.1 kg, average of the last 7 days     [ Weigh in ]
            30 or 90 days or all: dots are weigh-ins, line is the average
[WAIST]     94.0 -> 91.5 cm     line of every check
[1 FEB]     33 days left. If this continues: ~68.6 kg, ~89 cm
[CHECK]     Due today / next on 4 Jan               [ Record ]
[ENTRIES]   each weigh-in and check, newest first, remove
```

### Weigh-ins

- One weight per day; a second one replaces it. Limits as in the body check
  (30 to 300 kg). A weekly check counts as that day's weigh-in.
- Order when a day has more than one source: weekly check, own weigh-in, Apple
  Health (call).
- Apple Health weights are read for the last 90 days when the page opens. They
  are shown and averaged but not copied into the Player's record (call).
- Entries can be removed after a confirmation; this fixes typing mistakes. Apple
  Health entries say where they come from and are removed there (call).
- Removing a check recalculates nothing in the past: stored daily targets stay.

### What uses which weight

- Calorie target, protein, water and burn keep using the **weekly check**.
  Weigh-ins never move them.
- The check form starts with the 7-day average instead of a single Apple
  Health value, so the weekly number is the steady one (call).

### Trend and forecast

- The average on a day covers that day and the six before it, using the days
  that have a weight.
- Change per week is a straight line through the last 28 days of weights. It
  needs at least 4 weights over at least 14 days (call). Before that the page
  says how much is missing.
- Waist needs 3 checks, over all checks of the last 8 weeks (call).
- The forecast continues that line to 2027-02-01, always with "~" and "if this
  continues". It is not shown when weight is not going down; the page then
  says it is holding or rising.
- Losing more than 1% of body weight a week gets one line: faster than needed,
  eat up to your target (call).
- After 2027-02-01 the panel shows the result reached and an estimated finish
  is no longer guessed (call).

### Is belly fat still visible?

- Asked in the check form: Yes / No / Skip (call). The answer is saved with
  the check.
- "No" offers the maintenance target as a suggestion on the Body and Food
  pages. It works like every other suggestion: nothing changes until the
  Player accepts. It is the one suggestion that may move more than 150 kcal at
  once (call).
- "Yes" changes nothing.

## The System

- The shared record gains: weigh-ins of the last 30 days, 7-day average,
  weekly change, forecast, the latest belly answer, and today's water pace.
- Look-ups of body checks also return weigh-ins.
- The page and the System use the same numbers. Nothing else is newly sent.

## Home

- The Body tile shows the 7-day average when there is one, else the last
  check. "Check due" stays.
- The Water tile's detail says "400 ml behind" when behind pace, else what is
  left. Its + button stays.

## Data

- The Player record gains `weighIns` (date, kg); a check gains `bellyVisible`
  (optional). Old records load unchanged; no migration.
- Water needs no new data. Days older than 60 are not read for its charts.

## When something is missing

- No weights: the page explains the first weigh-in and shows no empty charts.
- One weight: the number and no line.
- Apple Health off, denied or failing: own entries only, no error.
- Offline: entries are saved on the phone and sent later, as now.

## Tests

- Domain: pace, averages with gaps, source order, trend and forecast limits,
  rising and flat weight, dates around the goal.
- Controller: weigh in, replace, remove; the target does not move; the "No"
  suggestion and its acceptance; removing one drink.
- Pages: every state above, 320 px at twice the text size, spoken labels.
- On the iPhone: Apple Health weights show up, and weighing in is quick.
