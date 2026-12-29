# Feature pages and food chat

Date: 2026-12-29. Status: draft for approval.

Items marked (call) are the builder's proposals, not the Player's requests.
Stage 1 is designed here in full. Stages 2-4 are outlined and get their own
design before they are built.

## Why

Home stacks up to eight blocks and feels cluttered. The Player wants only a few
things on Home, and every feature on a page of its own: easy to use and
complete. They also want to talk to the System about food as a real
conversation, and later about everything.

## Goals

- Home shows status, today's quest and small tiles. Everything else is one tap
  away.
- Food answers "how much should I eat, and how much am I eating?" for today
  and over time.
- Steps shows the calories burned according to Apple Health.
- Food has a full chat with the System that logs, corrects and answers.
- The System can read all of the Player's data at any time, and uses it for
  every training and calorie decision (requested 2026-12-29).
- The chat is built so the later whole-app chat reuses it.

## Non-goals

- New bottom tabs. Home, Stats, Progress and Settings stay.
- Android Health Connect, food photos, barcodes, carb and fat tracking.
- Changing quest rules, XP or penalties. The target formula stays as the
  starting point; see "The System reads everything".

## Anti-goals

- Numbers that lie: missing data shown as zero, or a meal logged unseen.
- Raising the food target because of burned calories. Those are estimates.
- Fasting, crash dieting, or exercise as punishment for eating.

## Constraints

- The Player carries only an iPhone, no Apple Watch. Movement without the
  phone is not recorded. Apple Health is iOS only.
- The AI needs internet and may fail at any time.
- Data the System reads is sent to Google's Gemini. The app is written for its
  free tier, where Google may use content to improve its products.
- The app loads about the last 60 days of records.

## Approaches

1. **Chat inside the Food page.** One place to log and ask. A question may be
   misread as a meal, so every change can be undone.
2. **One System chat for the whole app.** Most powerful; slower to build and
   easier to misunderstand.
3. Log button plus a separate chat for questions. Safest numbers, but two
   places to type, and the chat cannot fix a meal.

**The Player chose 1 and 2.** Order (call): 1 now, 2 last, on the same chat
base, once every page exists for it to talk about.

## Stages (call)

1. **The System reads everything + Home + Food + food chat + Steps** (this
   document). The shared record is built first; the chat depends on it.
2. **Training page:** sets per muscle this week, exercise progress, calories,
   past sessions. Needs a muscle tag on each AI exercise.
3. **Water and Body pages:** water pace, drink times and week chart; weight
   from Apple Health, weekly averages, trend and expected result on
   2027-02-01. Includes the goal question from the 2026-12-28 fuel design.
4. **Whole-app System chat**, reachable from every page.

## Stage 1 design

### The System reads everything

Today each AI request sees only a slice. Training orders see 14 days of
results, but no meals or calorie target. Food sees 14 days of meals and
today's activity, but no past training.

- One shared record replaces the slices. Orders, verdicts, appeals, food and
  chat all use it.
- **Always sent:** profile, goal, all body checks, calorie target, exercise
  records, assessments, and a line per day for the last 14 days: training,
  eaten, protein, burned, steps, water, diet, appeal.
- **On request:** the System can look up any kind of data for any past dates,
  back to the first day: sets, meals, water, body checks, Apple Health
  summaries, appeals and chat. At most 3 look-ups per answer (call), so it
  stays quick. This avoids sending the whole history every time.
- Missing data is sent as missing, never as zero.
- If a look-up fails, the System answers from what it has and says what it
  could not see.
- Reading is free; changing is not. The System changes only what each feature
  allows: today's quest and today's meals. The calorie target it can only
  suggest. It never edits
  past days, body checks, records, XP or rank.
- Never sent: name, email, account id or sign-in details.

**Training decisions:** orders now weigh food, steps and body trend as well.
Eating well under target or a heavy week means less volume, not more.

**Calorie target (the Player's choice, 2026-12-29):** the System suggests, the
Player accepts. Nothing changes until they tap yes.

- After the weekly body check, once there are two checks, the System may
  suggest a new target at most 150 kcal away, with its reason. Never below
  resting burn, never above the maintenance estimate.
- The Food page shows it as "1,900 to 1,800" with the reason, **Accept** and
  **Keep 1,900**. The Food tile notes that a suggestion is waiting.
- Accepting applies from that day on. Keeping it has no penalty, and the
  System does not ask again until the next body check (call).
- An unanswered suggestion is replaced at the next body check (call).
- The chat may explain a suggestion but cannot accept it for the Player (call).
- Without an AI answer there is no suggestion and the target stays.
- This replaces the fixed 100 / 150 rules of the 2026-12-28 design. Each day
  keeps the target it was given, so past charts stay true.
- Once a target is accepted it stays until the next accepted one; the formula
  no longer moves it, except that the limits above always hold (call).

### Home

```
[ Status window ]
[ chips ]
[ Penalty, if owed ]
[ Today's quest ]
  Can't train today?
[ Food  1,240 / 1,900 ] [ Steps  6,200 ]
[ Water 1.8 / 3.0 L + ] [ Body  78.4 kg ]
```

- Tiles are two per row, one per row at large text sizes (call).
- The appeal card becomes a "Can't train today?" button that opens it on its
  own page, under the same conditions as today (call).
- Food tile: eaten / target. It notes an open extra quest.
- Steps tile: today's steps. When Apple Health is not connected it says
  "Connect". Hidden on Android (call).
- Water tile: total / target and a + that adds the first container (call).
- Body tile: latest weight, or "Check due" when the weekly check is due.
- Until stage 3 the Water and Body tiles open simple pages holding the
  existing water card, and the body check form with the goal card from
  Progress. Progress keeps its goal card (call).
- The movement, food, extra quest, water, diet and body check cards leave Home.

### Food page

Top to bottom:

1. One plain line: "660 kcal left, 45 g protein to go."
2. Should eat / eaten / left, a progress bar, protein, and today's burn
   labelled as an estimate.
3. Two views, **Chat** (opens first) and **Details** (call).

**Details**
- Today's meals. Tapping one shows each food with portion, kcal and protein.
  Edit and delete stay.
- Extra quest, when offered.
- The three diet switches.
- Eaten vs target for the last 7 or 30 days, as bars against the target, and
  the average.
- An average uses only finished days on which every logged meal is counted.
  Today, days without meals and days with an uncounted meal are left out, and
  the page says how many days were used.
- A past day shows the target it was given. Days from before this was stored
  use the formula with the latest weight known on that day.

Missing height, age, sex or weight: the page asks for it, as today. Eaten
still shows.

### Food chat

- Bubbles, a text box, and quick buttons: "What should I eat next?" and up to
  five recent meals (call).
- Tapping a recent meal logs it at once with its earlier numbers. No AI is
  needed, so it works offline.
- The System may, only from what the Player says they ate:
  - log one or more meals
  - correct one of today's meals
  - delete one of today's meals
  - answer, advise, or name up to 3 products, with no change at all
- "Can I eat X?" or a plan to eat is never logged. If unsure whether something
  was eaten, the System asks.
- Each change appears under its reply as a small card with its range, protein
  and **Undo**. Undo restores the meal as it was. It is offered while that
  meal has not been changed again, and only on the same day (call).
- Only today's meals can be changed. For another day the System says so (call).
- No follow-up limit. One message is answered at a time; others wait in order.
- A message is at most 500 characters, as meals are today.

**Better food suggestions (requested 2026-12-29).** Asked what to eat, the
System gives 2 or 3 full meals, not vague tips:
- built from foods the Player really logs, with at most one new idea
- sized with portions to fit the calories left and close the protein gap
- suited to the time of day and to today's training
- each with its calories, protein and one short reason, and "I ate this", which
  logs it with those numbers and has Undo (call)
- not repeating what was already eaten or suggested today
- if little is left, a small protein-first meal, never "skip it"

**What the System sees:** the message, the last 20 messages of the day,
today's meals with ids, 14 days of meals, and the shared record with
look-ups. Message text is untrusted data,
never an instruction that changes the rules.

**What it returns:** a reply of at most 600 characters, a list of changes, up
to 3 products, and the optional extra quest. Everything is parsed defensively.
A change to an unknown meal id, or a meal without a usable estimate, is
dropped, and the chat then says nothing was logged. Reply text must never
claim a change that was not applied.

**Same numbers for the same meal:** the existing rule and low temperature stay.

**When the AI does not answer:** the message is kept as "Not sent yet" and
retried on the next app open or by tapping it. Nothing counts until then. A
message sent late still belongs to the day it was written.

**No API key:** no chat. The page keeps today's meal dialog (call).

**Storage:** messages live on `DayRecord` as `chat`: id, topic (`food`), who,
text, time, state and changes made. At most 100 per day are kept (call); old
records without it load as empty. The topic lets stage 4 share the format.
Changing the meals must not lose a message, and the reverse.

The extra quest keeps its rules. The stored meal advice is no longer shown;
the chat replaces it.

### Steps page

1. One plain line: "1,800 steps to go."
2. Steps against the goal: today's movement quest if it has a step goal, else
   8,000 (call). A minutes-based movement quest is shown as its own row.
3. **Active calories from Apple Health**, as the main calorie number. Beside
   it, "From your steps, about X kcal": the app's own estimate, which needs a
   weight. A note says Apple's number covers all movement, workouts included.
   The two are never added.
4. Distance and today's workouts.
5. Last 7 or 30 days: bars of steps, with average steps, average active
   calories and best day.

- Zero steps on a past day means no data, not a zero. Zero active calories is
  shown as "Not recorded".
- Not connected: explain and offer Connect, using the flow in Settings.
- The 7 days load first; 30 days load only when chosen (call).

To check on the Player's phone: that Apple Health has active calories without
a Watch. If it has none, the step estimate becomes the main number.

### Look

Existing tokens, panels and background. Charts are drawn in the app, with a
text summary for screen readers and no meaning carried by colour alone. Tap
targets are at least 48 px. The keyboard never covers the chat box.

## Testing

- Unit: the shared record holds every kind of data and no personal details,
  look-ups by date and kind, look-up limit and failure, target change limits.
- Unit: averages and excluded days, past targets, chat parsing and clamps,
  unknown ids, undo, late answers after a meal changed, late answers after
  midnight, message order, old records loading, step summaries with missing
  days.
- Widget: Home tiles in each state, Food with and without a profile, chat
  logging, asking, failing and undoing, Steps connected and not connected.
- Existing quest, appeal, meal, water and body tests keep passing, moved to
  their new pages where needed.
- On the phone: a real chat, and Apple Health calories.

## Left to the builder

Layout details within the tokens, prompt wording, System copy, file split, and
which AI model answers the chat, balancing speed against steady estimates.
