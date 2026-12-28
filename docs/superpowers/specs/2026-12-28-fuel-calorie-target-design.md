# Fuel: meal logging, one calorie target, extra work when over

Date: 2026-12-28. Status: approved 2026-12-28. Stage 1 built.

Items marked (call) are the builder's proposals, not the Player's requests.

## Why

The Player wants to lose fat until no belly fat is visible, and to know daily
whether what they eat and burn is getting them there. Weekday meals repeat
(tiffin: rotis, bhaji, rice, dal); weekends are unpredictable. Food is mostly
Mumbai / Indian home and street food.

## Goals

- Type a meal in plain words; the AI estimates its calories.
- One fixed daily calorie target, simple to remember.
- Before the next meal, the System says what fits in what is left.
- Over the target: the System offers extra work.
- Every exercise shows the calories it burns.
- Show whether fat is really being lost.

## Non-goals

- Food database, barcode or photo logging, carb/fat macro tracking.
- Android Health Connect.

## Anti-goals

- Fasting, skipped meals or crash dieting.
- Exercise as punishment for eating.
- Promising that fat comes off the belly first.

This lifts the "no calorie counting" non-goal and the "never calorie numbers"
prompt rule of 2026-12-22. The bans on fasting and crash diets stay.

## Approaches

1. **AI does everything (chosen by the Player).** Least to build. Trade-off:
   estimates can vary between days and need internet.
2. AI reads food, app does the maths and remembers regular meals. More
   consistent, partly offline, more to build.
3. Built-in Indian food list. Offline, slower to log, misses irregular meals.

To steady approach 1 (call): the last 14 days of meals go with each request,
and the AI is told to reuse its earlier number for the same meal.

## Design

### Target

- Settings gains height, age and sex. Weight comes from the latest body check.
- Starting target (call) = resting burn (Mifflin-St Jeor) x 1.2, + 400 for the
  usual steps and workout, - 650 until 2027-02-01 (the Player wants the most
  progress by then), - 500 after it, rounded to 50.
- It does not change with the day's activity.
- Adjusted at the weekly body check only (call): 100 lower if waist and weight
  were both flat for 2 checks; 150 higher if loss exceeded 1% of bodyweight in
  a week. Never below resting burn rounded to 50.
- Missing profile or weight: meals still log; the card asks for the details.

### Goal

- The end point is the Player's own yes to "Is belly fat still visible?",
  asked at each body check (call). On "no", offer a maintenance target (+500).
- 2027-02-01 stays the deadline for the current push. If belly fat is still
  visible then, the goal continues at the gentler target (call). Progress shows
  the expected waist and weight on 2027-02-01 and an estimated finish from the actual weekly trend once there are 3 body checks.

### Logging a meal

- Home gets a [FUEL] card: eaten / target, today's meals, what is left, the
  System's next-meal advice, and a text field "What did you eat?".
- New AI request `meal`, outside the daily-orders cutoff. Input: the text
  (untrusted data), today's meals, last 14 days of meals, target, protein
  target, burn, time of day. Output: items (name, portion, kcal, protein g),
  a low-high range for the meal, next-meal advice, optional extra work.
- Prompt assumes Mumbai home portions and Indian dishes unless told otherwise.
- The middle of the range counts; the range is shown beside each meal.
- Advice also names up to 3 Indian branded products or foods that add protein
  or save calories (requested 2026-12-28).
- A meal can be deleted, or corrected by editing its text (re-estimated).
- AI unavailable: the text is kept as "not counted yet" and retried on the
  next app open. It is never silently counted as zero.
- Meals are stored on `DayRecord` as `meals`.

### Calories per exercise

- The orders schema gains `kcal` per set, estimated by the AI from exercise,
  target and body weight. Fallback quests use a simple time-based estimate.
- The quest list and runner show kcal per exercise; quest clear shows the
  total for sets actually logged.
- Day burn = everyday burn + steps + logged workout. Apple Health active
  calories may already include the workout, so it is never added twice.

### Over the target

- Under 100 over: nothing but a note.
- 100 or more over: an optional [EXTRA QUEST] with exercises or a walk, each
  with its kcal. At most 30 minutes, one per day (call). It covers part of the
  excess; the System says the rest evens out over the week.
- Declining has no penalty, streak loss or warning (call). Clearing gives the
  same small XP as the movement quest.
- Not offered on excused days, in the Penalty Zone, or after 22:00 (call).
- No core work, as elsewhere in the app.
- It is a tick list on Home, not a timed quest (call). An untouched offer goes
  away if editing meals brings the day back under. After an appeal today, only
  a walk is offered (call).
- The advice never says to skip or shrink the next day's meals.

### Am I losing fat?

- Progress shows 7-day average eaten and burned, and days logged.
- The verdict comes from waist and weight across body checks, not from calorie
  totals. Days without meals are excluded, not treated as zero.
- The existing diet card and its three switches stay unchanged (call).

## Limits enforced in code, whatever the AI says

- Meal 0-4,000 kcal; target within its floor; extra quest at most 30 minutes,
  core exercises removed.

## Testing

Unit tests for the target formula, adjustments and floor, meal parsing and
clamps, unlogged days, extra-quest eligibility, double counting, and loading
old day records. Widget tests for the Fuel card states.

## Left to the builder

Layout within existing tokens, prompt wording, exact System copy.

## Build order

1. Profile, target, meal logging, Fuel card and next-meal advice.
2. Calories per exercise and day burn.
3. Extra quest.
4. Progress averages, target adjustment and goal question.
