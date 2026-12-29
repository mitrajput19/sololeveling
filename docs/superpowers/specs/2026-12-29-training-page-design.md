# Training page (stage 2)

Date: 2026-12-29. Status: draft for approval.

Items marked (call) are the builder's proposals, not the Player's requests.
Follows stage 1 in `2026-12-29-feature-pages-food-chat-design.md`.

## Why

The app counts total sets only. Neither the Player nor the System can see that
a muscle is being neglected, and progress on an exercise is hidden after five
sessions. The Player wants a complete, easy training page, and wants the
System to make better training decisions from all their data.

## Goals

- One page answers: what is today's quest, which muscles are behind, am I
  getting stronger, what did I do before, and what did it burn.
- The System plans quests from the same muscle numbers the Player sees
  (chosen 2026-12-29).

## Non-goals

- Editing past workouts, writing your own plan, new equipment.
- Changes to XP, ranks, penalties or the assessment.
- Direct core work. The Player chose none, so core is not shown as a gap.

## Anti-goals

- More volume at any price. The weekly goal is a direction, not a debt: missed
  sets are never added on top later.
- Guessed numbers shown as facts.

## Approaches

1. **Show only.** Quests do not change. Simple, but gaps stay.
2. **The System plans with it.** Weakest muscles first, up to a goal by rank.
   The AI decides how, so it can still ease off.
3. **Fixed weekly plan.** Predictable, but breaks on missed or tired days.

**The Player chose 2.**

## Design

### Counting muscles

- Eight muscles: chest, back, shoulders, biceps, triceps, quads, hamstrings,
  glutes (call).
- A finished set counts 1 for its main muscle and a half for each helping one
  (call). A push-up set is 1 chest and half triceps.
- Burpees, jumps, runs and walks count as conditioning, on a line of their
  own, not as muscle sets (call).
- Sets from daily, penalty and extra quests all count: the work was done
  (call). Assessment sets count too. Unlogged sets never count.
- The window is the last 7 days, today included, on the page and for the
  System (call). A Monday-to-Sunday week would look empty every Monday.
- Weekly goal per muscle, by rank, as in the backup quests: E 6, D and C 10,
  B 14, A and above 17.

### Where the muscles come from

- Each new System exercise carries its main muscle, helping muscles and
  whether it is conditioning. The app accepts only the names above.
- Library exercises already have theirs. "Legs" and "full body" moves in it
  are conditioning.
- Older System exercises, and any without a usable tag, are matched by name:
  first the library, then common words such as "row", "squat" or "curl".
- What still cannot be matched is listed as "Not counted" with its number of
  sets. It is never guessed and never silently dropped.

### The System's planning

- Every training request gets sets per muscle, the goal and what is missing,
  plus when each muscle was last trained.
- Its orders: fill the muscles furthest below goal first; stop adding to a
  muscle at its goal; no muscle hard two days in a row; spread the gap over
  the coming days instead of forcing it into one session.
- Existing rules win over the gap: heavy day, eating well under target,
  recovery, penalty and appeal rulings, the 90 minute limit, the weakest
  assessment test, no core, and only the equipment the Player owns.
- The brief on Home may name the gap: "Back: 4 of 10 sets. Rows today."
- The backup quest used without the AI is unchanged (call).

### The page

Opens from a full-width Training tile above the four tiles on Home: the
muscle furthest behind, or "All muscles on goal" (call).

```
Training
Back is furthest behind: 4 of 10 sets.

[TODAY]     Pull, 14 sets, ~45 min      [ Start / Resume ]
[MUSCLES]   last 7 days
            Back        ####......   4 / 10
            Chest       ########..   8 / 10
            ...
            Conditioning  9 sets
            Not counted: Bear Complex, 3 sets
[PROGRESS]  Push-Up      12 -> 21 reps    best 21
            Goblet Squat 10 -> 18 reps    best 20
            All exercises >
[CALORIES]  7 or 30 days as bars, average per training day
[SESSIONS]  27 Dec  Push   14 sets  ~180 kcal   >
            Show older
```

1. One plain line on the biggest gap.
2. Today: focus, sets, minutes, and one button that starts or resumes, under
   the same rules as Home. After clearing it shows the System's verdict. With
   a penalty owed or the System still preparing, it says so.
3. Muscles, furthest behind first. Number and bar, never colour alone.
   Tapping a muscle lists the exercises that filled it.
4. Progress: the exercises trained most recently, first against latest best
   set. Tapping one opens its chart: the best set of every session, best
   ever, and the sets of each day. Different dumbbells stay separate, because
   the weight is in the name (call).
5. Calories burned by training, as the app's estimate, labelled as one.
6. Past sessions. Tapping one opens the existing day page.

The records card stays on Progress.

### Loading

- The last 60 days are already in memory and show at once.
- An exercise's chart and "Show older" read the older days once, when first
  opened. If that fails, the page shows what it has, says older days could
  not be read, and offers Retry.
- With no training yet, each panel says so in one line.

### A repair first

After more than 60 days away, the app rewrites the oldest unclosed day as
missed without having loaded it, so that day's data can be lost. Loading will
start from the oldest unclosed day (call). This is done before the rest,
because the page depends on complete history.

### Look and access

Existing tokens, panels and bars. Tap targets of at least 48 px, spoken labels
for bars and charts, nothing cut off at 320 px wide and twice the text size.

## Testing

- Unit: counting and halves, the 7-day window, conditioning, name matching for
  library and typical System names, unknown names, tag parsing with bad input,
  goals by rank, session progress, and the 60-day repair.
- Controller: the numbers sent to the System equal those on the page; tags are
  saved with the quest; old saved quests still load.
- Widget: each panel empty and filled, Start under every Home condition,
  older days loading, failing and retrying, large text.
- On the iPhone: a few real quests, to see that gaps shrink and sessions do
  not become too long.

## Left to the builder

File layout, the exact word list for matching, chart details and wording.
