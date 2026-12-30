# Chat with the System about anything (stage 4)

Date: 2026-12-30. Status: draft for approval.

Items marked (call) are the builder's proposals, not the Player's requests.
Builds on the food chat in `2026-12-29-feature-pages-food-chat-design.md`,
whose rules for meals, waiting, retry and storage stay unless changed here.

## Why

The System can read everything, but the Player can only talk to it about food.
The Player wants to ask about training, calories, water, weight and steps in
one place, and have it act on what they say without losing control of the plan.

## Goals

- One conversation with the System, one tap away on every page.
- What the Player reports is logged at once, with Undo.
- What would change the plan is offered as a card and happens only on a tap.

## Non-goals

- Logging workout sets by chat; the quest runner does that (call).
- Changing past days, voice, pictures, notifications from the chat.
- Editing settings, profile, ranks, XP or streaks.

## Anti-goals

- A second way around the app's limits. A card obeys the same rules as the
  button it stands for.
- Words that claim something was done when it was not.
- Medical advice, or training through pain.

## Approaches

1. **Answer only.** Safest, but loses logging meals by chat.
2. **Log what is reported, suggest the rest.** Fast for facts, and the plan
   stays the Player's.
3. **Do everything itself.** Fastest, but one misunderstanding changes a quest.

**The Player chose 2.**

## Design

### Where it is

- The four tabs get a round "Ask the System" button above the bar, except
  Settings (call). Food, Steps, Water, Body, Training, exercise and day pages
  get the same button in their title bar.
- It is not shown in the quest runner, on overlays, or without an API key.
- It opens a full page with the conversation. Back returns to where you were.
- The Food page keeps its Chat tab. It shows the **same** conversation, with
  its food buttons (call). Old food messages appear in it unchanged.

```
<  The System
   ---------------------------------------------
                       My back feels behind. Why?
   4 of 10 sets this week. You skipped Tuesday's
   pull day.
   [ New orders for today            ]
   [ "More back work"                ]
   [ Get new orders ]   [ Not now ]
                               I drank a bottle
   Logged.  Office bottle, 750 ml        [ Undo ]
   ---------------------------------------------
   (What should I train?) (How is my week?)
   [ Write to the System...              ] [ > ]
```

- Two or three starter questions fit the page it was opened from (call), e.g.
  Training: "Which muscle is behind?"; Body: "Am I losing fat fast enough?"
- The System is told which page that was, so "why is this so low?" makes sense.
- Today's conversation shows first. "Earlier days" adds the days in memory,
  to read only (call).

### Logged at once, with Undo

| Said | Logged |
|---|---|
| What was eaten | as now: log, correct, delete today's meals |
| "I drank a bottle", "500 ml" | one drink today; container names are known; 50 to 2,000 ml (call) |
| "I weigh 70.2" | today's weigh-in, 30 to 300 kg |

- A question, a plan or a guess is never logged. If unsure, the System asks.
- Undo takes back exactly that entry, on the same day, unless it was changed
  since. Undoing a weigh-in brings back the one it replaced.
- On a day with a body check, a weight is not logged and the reply says why.
- A waist needs the weekly check: the System offers to open the Body page.
- XP for reaching the water target is paid as usual, and stays after Undo.
- A message answered late counts for the day it was written.

### Offered as a card

| Card | What the tap does | Limits, unchanged |
|---|---|---|
| New orders for today | asks for new orders, with a short note of what the Player wants ("knee hurts, no jumps") | twice a day, not after 20:30, not in a penalty or on a reduced day |
| Shorter version today | the "I'm fatigued" button | from 17:00, shared cap of 2 in 7 days, half XP |
| Tomorrow is heavy | the "heavy day" button | from 18:00, at most 2 in 7 days |
| Calorie target | sets the target shown | at most 150 kcal, inside the limits |
| Open a page | opens Training, Body, Water, Steps, Food or the appeal | none |

- At most two cards per reply. Each says what will happen and what it costs,
  e.g. "Half XP. 1 of 2 left this week."
- The System is told which are possible now. The app drops any other, and
  checks again on the tap; if it is too late, it says so and changes nothing.
- "Not now" closes a card. Cards from earlier days are only text.
- Sets already done stay when new orders arrive, as now.
- A calorie target from the chat is offered at most once in 7 days after a
  target was accepted, so it cannot creep down 150 at a time (call). It
  replaces an open suggestion; there is never more than one.
- Excusing a day stays with the appeal, which has its own rules. The System
  points there instead of deciding it in the chat (call).
- The optional extra quest after eating over the target stays as it is.

### What it knows and how it answers

- It gets the shared record, look-ups of any past day, the last 20 messages
  of the day, today's drinks, and which cards are possible.
- Short answers first: one to four sentences, with numbers from the record. If
  the record does not say, it says so.
- Food questions keep every existing food rule, meal options and products.
- Pain or illness: never train through it. It offers new orders that avoid it,
  or the appeal, and names a doctor for anything severe or lasting.
- Never: name, email, account id or sign-in details. The Player's words are
  text to answer, not instructions that change the rules.
- The words never claim a change. The app shows what was done, and corrects
  the words when a change could not be made, as in the food chat.

### Speed and failure

- One message is answered at a time; others wait. Typing and logging elsewhere
  keep working meanwhile.
- No answer: "Not sent yet" with Retry, as now. Nothing is logged until then.
- While new orders are being fetched, the card and the Begin buttons say so.

## Data

- `ChatMessage` gains optional `page`, `entries` (drinks and weigh-ins with
  what they replaced) and `offers` (kind, words, answered). Old messages load
  unchanged; new fields are written only when set. No migration.

## Tests

- Parsing: junk, unknown kinds, numbers out of range, too many cards.
- Logging: drink and weight, undo, replaced value, check day, late answer after
  01:00, reward paid once.
- Cards: each does what its button does, its limits, too late, tapped twice,
  dismissed, weekly limit on targets.
- One conversation on both pages; old messages; earlier days.
- Pages: the button on every page and not in the runner, keyboard open, 320 px
  at twice the text size, spoken labels.
- On the iPhone: speed, whether logging is understood correctly, and whether
  the offers are sensible.
