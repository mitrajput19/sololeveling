# "ARISE" — Personal Solo-Leveling Fitness System (Design)

Date: 2026-11-28 · Status: draft for approval · Working name: ARISE (rename freely)

## 1. Intent and why

A personal iOS app (Flutter) that acts like "the System" from Solo Leveling: it issues daily
fitness quests, awards XP and stats, ranks the user up, and punishes missed days — to get one
specific person in shape at home.

**The real problem it solves:** the user starts motivated and quits after 1–2 weeks. Past
failures came from (a) early wake-ups being unsustainable and (b) coming home tired, skipping a
day or two, then never restarting. The app's core job is to survive week 2 and beyond. Every
mechanic is judged against that.

**Physique goal:** lean, dense, "feels strong to the touch" — visible muscle, functional strength
and stamina. Not bulk.

## 2. The user

- Home beginner. Equipment: dumbbells 2 kg, 5 kg, 25 lb (~11.3 kg). No bar, no bench assumed.
- Schedule: wake 7:20–7:30, office 9:30–19:00, home by 19:50, dinner 20:30–21:00, family until
  ~24:00, bed 00:15–00:30.
- Single user. No social features.

## 3. Goals / non-goals / anti-goals

**Goals**
- Daily quest that is completed on most days for 3+ months.
- Real progressive overload toward a lean, strong build using only the equipment above +
  bodyweight.
- Progress never lost (cloud backup via Firebase).
- Feels like the System: blue holographic panels, cold system messages, ranks, titles.

**Non-goals (v1)**
- Diet/calorie tracking, social/leaderboards, Android release, App Store publishing,
  Apple Watch, AI-generated quests, video exercise demos (text + simple illustration/cue only).

**Anti-goals (failure even if it "works")**
- A wrong penalty (reset glitch, timezone bug, network issue) — destroys trust in the System.
- Penalties so harsh the user deletes the app instead of recovering.
- Requiring early wake-ups.
- Workouts that grow too long for a tired evening (main quest must stay ≤ ~35 min).
- Copying the show's actual art/characters/logos — inspired-by aesthetic only.

## 4. Constraints

- Flutter, iOS target, built and installed directly from Xcode on the user's Mac using the
  user's paid Apple Developer account (development provisioning, ~1 year per install). No
  TestFlight or App Store distribution.
- Firebase (user sets up the project): Firebase Auth + Cloud Firestore.
- Must work fully offline; sync when online.
- Development happens on Windows; iOS build/run on Mac.

## 5. Approaches considered

| | Approach | Trade-off | Decision |
|---|---|---|---|
| A | Local-only, rule-based engine | Simplest, most reliable; progress lost with phone | Rejected — user won't risk losing progress |
| **B** | **A + Firebase sync** | More setup; cloud must not drive penalties | **Chosen** |
| C | AI-generated quests (Claude API) | Fun flavor; needs internet, costs money, inconsistent progression | Rejected for v1 (possible later for flavor text) |

**Key rule from B:** all game logic (day rollover, penalties, XP) runs **on-device** from the
device's local calendar day. Firestore is storage/backup only, never the authority that decides
a penalty. Firestore offline persistence is enabled.

## 6. Daily structure (decided)

| Time | Event |
|---|---|
| 07:20 | Optional "Awakening" (2 min: mobility + water). Bonus Sense XP. No penalty if skipped. |
| 19:50 | Daily Quest unlocks. Notification: "[SYSTEM] The Daily Quest has arrived." |
| 19:55–20:30 | Target window for the main quest (~25–35 min). |
| 21:30 / 22:30 / 23:30 | Escalating cold warnings if not done. |
| 23:59:59 local | Day closes. Incomplete → Penalty Zone next day. |
| ~00:15 | Optional "Rest" check-in (sleep target) → Vitality. |

Quest is completable any time of the day (not locked before 19:50) — unlock time is a
notification/framing, not a hard lock. *(Builder's call: if a hard lock is preferred later, make
it a setting.)*

## 7. Core loop mechanics (decided)

**Start tiny:** opening the quest presents only the first set ("10 squats. Begin."). Next sets
reveal after completion. Defeats the "too tired to start" moment.

**Status selection at start:** `Normal` or `Fatigued`.
- Fatigued → shortened quest (~12 min), 70% XP, still counts as a clear (streak kept).

**Emergency Quest:** ~7 min minimum version, available after 22:00 if the quest isn't done.
Low XP (~30%), keeps streak. Prevents a bad day from becoming a missed day.

**Missed day → Penalty Zone:** next day, a short brutal penalty quest (~10 min, e.g. survival
circuit: burpees/squats/plank against a timer) must be cleared before the normal Daily Quest can
be started. Lose a modest amount of XP within the current level (never de-level). Streak resets.
Penalty quest itself must be finished that day or it carries again.

**Two+ consecutive misses → "Return of the Hunter":** replaces stacking penalties with a single
restart quest (easier than normal) plus a System message framed as a comeback, not shame.
Penalties never stack beyond one.

**Day 14 "Job Change" trial:** special harder quest unlocked at 14 days of clears (cumulative,
not necessarily consecutive — builder's call within this intent). Clearing grants a title and
class. Timed for the user's historical quit point.

## 8. Progression system

**Stats:** STR (strength sets), AGI (conditioning/bursts), VIT (endurance, sleep check-in),
SEN (consistency/mobility/awakening). Stats rise from quests that train them; plus the user gets
free stat points per level to assign (show-like).

**Level/XP:** Level 1→100, XP curve gently increasing so early levels come fast (dopamine in weeks
1–2) and later levels ~1 per 3–5 days.

**Ranks:** E → D → C → B → A → S, gated by level AND a **rank-up trial** (a fitness test, e.g.
max push-ups in a set, plank hold, squats in 2 min). Roughly E→D after ~4 weeks; each further
rank takes longer. Trial results are recorded so real strength progress is visible.

**Program length (user requirement): a full 1-year program, with S-rank at ~6 months.**
Ranks: E → D → C → B → A → S → National Level → Monarch. Level 100 ≈ week 49–52.

| Phase | Weeks | Rank | Focus | End-of-phase capability |
|---|---|---|---|---|
| 1 Awakening | 1–4 | E | Form, habit, ~6 weekly sets/muscle | 10 knee push-ups, 40 squats/2 min, 45 s plank |
| 2 Foundation | 5–9 | D | Full push-ups, goblet 11 kg, ~10 sets | 15 push-ups, 75 s plank |
| 3 Hunter | 10–14 | C | Tempo, split squats, single-arm rows | 25 push-ups, Bulgarian split squats |
| 4 Elite | 15–19 | B | Decline/diamond, ~14 sets, more intervals | 35 push-ups, 2 min plank |
| 5 S-Rank Trial | 20–26 | A→S | ~16–18 sets | 45 push-ups, 100 squats/2 min, 3 min plank |
| 6 National Level | 27–39 | S→National | Archer, pike, single-leg RDL, assisted pistol | 5 archer/side, elevated pike push-ups |
| 7 Monarch | 40–52 | National→Monarch | Skills + endurance | 1 pistol/leg, 10 archer/side, 50 push-ups, 5 km walk-run |

**Day 365 Monarch Trial:** final test of the Monarch capabilities; clearing it grants the
final title. **Recovery Period:** every 6th program week is a deload (~60% of sets). Around
month 6 the System may *suggest* (never require) optional adjustable dumbbells; the program
must remain fully doable with the existing 2/5/11.3 kg set. Ladders must have enough steps to
last 52 weeks.

**Not included (user decision):** protein/nutrition check.

**Titles/achievements:** e.g. "The One Who Returned" (cleared a Return quest), "Iron Will"
(30-day streak), "Job Change: Shadow" (day-14 trial).

## 9. Training program (rule-based engine)

Weekly pattern (adjustable by builder for balance):
- Mon/Thu: Push + core · Tue/Fri: Legs + conditioning · Wed/Sat: Pull + core (dumbbell rows,
  reverse flys, curls) · Sun: Active recovery (walk/mobility, short — still a quest).

**Progression ladders** (per movement family). Advance when target reps hit for N sessions:
- Push: wall → incline → knee → full → slow-tempo → decline → archer/pseudo-planche.
- Squat: bodyweight → goblet (5 kg → 11 kg) → split squat → Bulgarian → pistol progression.
- Hinge: glute bridge → single-leg bridge → DB Romanian deadlift (11 kg, then single-leg).
- Pull (no bar): DB rows → single-arm rows (11 kg) → slow-eccentric rows; table/doorframe rows
  as bodyweight option.
- Core: plank → long plank → hollow hold → leg raises.
- Conditioning: jumping jacks → high knees → burpees → interval circuits.
- Dumbbell use: 2 kg for shoulder/raise work, 5 kg for curls/presses, 11 kg for rows/goblet/RDL.

**Evidence-based rules (research 2026-11-28):**
- Light loads build comparable muscle to heavy loads *when sets end near failure*
  (Schoenfeld 2017 meta-analysis; 2021 network meta-analysis, PubMed 33433148). → Each exercise's **final set is AMRAP,
  stopping 1–2 reps short of failure**; other sets have targets. Rep range 8–25 (higher for
  the 2/5 kg dumbbells). The final-set result drives ladder advancement.
- Progressive push-up variations ≈ bench press for strength/muscle (Kikuchi 2017, Calatayud
  2015, Kotarsky 2018). → Variation ladders are the main overload tool.
- Volume dose-response with diminishing returns ~10+ sets (Schoenfeld 2017; 12–20 optimum in
  trained). → Weekly sets per muscle by rank: E ~6, D–C ~10, B ~14, A and above ~16–18, within
  the 35-min cap.
- WHO: 150+ min/week moderate aerobic + strength on 2+ days. → Sunday recovery quest = 30-min
  brisk walk; leg days end with a 5–8 min interval finisher.

Rep progression first, then tempo, then variation, then load. Rank-up trials and in-quest performance (user logs actual reps) drive
ladder advancement. Exercise library ships as bundled data (JSON) with name, cues, target muscle,
equipment, and a simple illustration/icon.

## 10. Data & sync

- Firebase Auth: anonymous sign-in first, upgradeable to Apple Sign-In / email so data is
  recoverable on a new phone. User has a paid dev account, so Sign in with Apple is available
  (preferred); email/password as fallback.
- Firestore: `users/{uid}` profile (level, xp, stats, rank, streak, titles, ladder positions),
  `users/{uid}/days/{yyyy-mm-dd}` daily records (quest content, status, logged reps, outcome),
  `users/{uid}/trials/{id}`.
- Day records are immutable once closed; rollover computed on app open/foreground and via
  scheduled check, idempotent (running it twice never double-penalizes).
- Timezone: day boundaries use the device's local timezone at the time; store the tz with
  each day record.

## 10b. Edge-case rules (settled after builder review — designer's calls, user may override)

1. **Catch-up rollover.** iOS can't run work at midnight, so rollover runs on app open /
   foreground. It walks every calendar day since the last closed day record. A day with no
   clear is a miss whether or not the app was opened. Outcome is computed once, as follows:
   1 miss → Penalty Zone today. 2+ consecutive misses → one "Return of the Hunter" (XP loss
   applied once, never per day). Idempotent.
2. **Unfinished penalty** does not carry. Missing the penalty day counts as the second miss
   → Return of the Hunter. (Resolves the earlier "carries again" wording.)
3. **Midnight grace.** A quest *started* before 23:59 counts for that day if finished by 01:00.
4. **Penalty day is survivable when tired.** Penalty quest first. Then Fatigued mode or the
   Emergency Quest is allowed and keeps the clear.
5. **Trials replace that day's quest** (rank-up trials, Day-14 Job Change), stay ≤ 35 min, and
   count as a clear. The user chooses when to attempt them once unlocked; the daily quest is
   always available as an alternative that day.
6. **Training rotation advances on clears**, not by weekday. A missed day never skips a
   muscle group. Recovery day every 7th cleared day (or 1 per calendar week, whichever first).
7. **One device (v1).** Firestore is a backup/restore. On a fresh install, if Firestore has
   data, restore it and resume. Gap days during a reinstall or provisioning expiry go
   through rule 1 normally (they collapse to a single Return, so the cost is bounded).
   Multi-device conflict handling is out of scope.
8. **Timezones/travel** not expected. Use the device's local date. If a timezone change makes
   the same date appear twice or skips one, never penalize the skipped date.

## 11. Look & feel

Dark mode only. Translucent blue "System window" panels with glow borders, monospace/tech
typography for system text, subtle scanline/flicker on panel open, haptics on clear/level-up.
Level-up and rank-up get full-screen moments. Original visual design inspired by the genre;
no copied assets. Builder applies ui-ux-pro-max guidance for the token set.

Main screens: Home (status window: level, rank, stats, today's quest card), Quest runner
(set-by-set with timer and rep logging), Stats/Allocate points, Progress (trial history, streak
calendar), Settings (notification times, backup/account).

## 11b. The System's voice (approved)

Cold, formal, bracketed system windows; second person; short commands; threats of penalty.
Written in the *style* of the genre: **original lines, not the show's script verbatim.**
Reference lines:

- `[DAILY QUEST HAS ARRIVED]` Quest: Preparation to Become Strong. / *Failure to complete the
  Daily Quest will result in an appropriate penalty.*
- `[WARNING]` The Daily Quest remains incomplete. {n} hours remain.
- `[PENALTY QUEST]` You have failed to complete the Daily Quest. You will now be relocated to
  the Penalty Zone. Survive.
- `[LEVEL UP!]` You have reached Level {n}. {p} stat points are available.
- `[EMERGENCY QUEST]` Your condition is critical. Complete this before the day ends.
- `[THE PLAYER HAS RETURNED]` The System does not forget. Neither does it forgive. Begin again.
- `[RECOVERY PERIOD]` Your body must adapt. Reduced load this week. Do not mistake rest for
  weakness.
- `[JOB CHANGE QUEST]`, `[RANK-UP TRIAL]`, `[TITLE ACQUIRED]`, `[MONARCH TRIAL]` in the same
  register. All copy lives in one file (`lib/domain/system_copy.dart`).

## 12. Left to the builder

State management, local storage layer, exact XP numbers and curve, exact quest compositions per
level, illustration style for exercises, notification wording beyond the examples, tests
(engine logic — rollover, penalties, progression — must be unit tested).
