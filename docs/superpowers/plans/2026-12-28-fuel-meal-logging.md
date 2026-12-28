# Fuel stage 1: Meal Logging Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Player types a meal, sees its calories against one daily target, and is told what to eat next, including lower-calorie or higher-protein products.

**Architecture:** Pure types and target maths in `lib/domain/fuel.dart`; one new AI request `SystemBrain.fuel`; `GameController` saves the meal first and estimates it outside the action queue; a new Fuel card on Home.

**Tech Stack:** Flutter, Riverpod, Firestore, Gemini over HTTPS. No new packages.

**Spec:** `docs/superpowers/specs/2026-12-28-fuel-calorie-target-design.md` (build order step 1). Calories per exercise, the extra quest and weekly target adjustment are later plans.

## Global Constraints

- Target = Mifflin-St Jeor x 1.2 + 400 - 650 (until 2027-02-01 inclusive; - 500 after), rounded to 50, never below resting burn rounded to 50.
- Profile limits: height 120-220 cm, age 18-100. Weight comes from the latest body check.
- A meal is 0-4,000 kcal, whatever the AI says. The middle of the range counts.
- An unestimated meal is "not counted yet", never zero.
- Meal text is untrusted data, max 500 characters.
- Never advise fasting or skipping a meal.
- Old saved days and players must still load.

## Review Focus

1. The meal is deleted or edited while its estimate is in flight: the late answer is dropped (Task 3).
2. The text is not food, or the AI answers without items: stays "not counted yet" (Tasks 1, 3).
3. The day rolls over at 01:00 while estimating: the number lands on the meal's own day (Task 3).
4. Reversed, negative or absurd ranges: ordered and clamped (Task 1).
5. Two retries at once: each meal is sent once (Task 3).

---

### Task 1: Fuel domain

**Files:** Create `lib/domain/fuel.dart`, `test/domain/fuel_test.dart`; modify `lib/domain/models.dart`, `test/domain/models_test.dart`.

**Interfaces - Produces:**
- `enum Sex { male, female }`; `BodyProfile({required double heightCm, required int age, required Sex sex})`, `bool get valid`
- `double restingKcal(BodyProfile p, double weightKg)`; `int kcalFloor(...)`; `int? kcalTarget({BodyProfile? profile, double? weightKg, required LocalDate today})`
- `MealItem({name, portion, kcal, proteinG})`; `MealEstimate({items, low, high})` with `int get kcal`, `int get proteinG`
- `Meal({id, text, at, MealEstimate? estimate})`, `bool get counted`
- `FuelReply({MealEstimate? estimate, String? advice, List<FoodSwap> swaps})`; `FoodSwap({product, why})`; `FuelReply? parseFuelReply(Object? raw)`
- `int eatenKcal(List<Meal>)`, `int eatenProteinG(List<Meal>)`
- `Map<String, dynamic> fuelContext({required PlayerState player, required Map<LocalDate, DayRecord> days, required DayRecord day, required DateTime now, Meal? meal})` in `lib/domain/fuel_context.dart`
- `PlayerState.profile`; `DayRecord.meals`, `DayRecord.fuelAdvice`, `DayRecord.fuelSwaps`

- [x] Tests: 70.5 kg / 172.7 cm / 25 / male gives 1750 on 2026-12-28 and 2027-02-01, 1900 on 2027-02-02, floor 1650; null without profile or weight; range (900, 700) becomes (700, 900) with kcal 800; 99999 clamps to 4000; no items gives a null estimate; JSON round trips; old JSON without the fields loads.
- [x] Run, see them fail; implement; run, see them pass.

### Task 2: AI request

**Files:** Modify `lib/services/system_brain.dart`, `test/services/system_brain_test.dart`, `FakeBrain` in `test/state/game_controller_test.dart`.

**Interfaces - Produces:** `Future<FuelReply?> SystemBrain.fuel(Map<String, dynamic> context)`; `context['meal']` present means estimate it, absent means advice only.

- [x] Tests: a reply parses; the prompt holds "Mumbai", "untrusted" and "Never tell the Player to skip a meal"; garbage gives null; the Noop brain gives null.
- [x] Implement with temperature 0.2 so repeated meals stay steady. Branded products are named, with "check the label" for numbers.

### Task 3: Controller

**Files:** Modify `lib/state/game_controller.dart`; create `test/state/fuel_controller_test.dart`.

**Interfaces - Produces:** `setProfile(BodyProfile)`, `addMeal(String)`, `editMeal(String id, String text)`, `deleteMeal(String id)`, `suggestFood() -> Future<bool>`, `retryMeals()`; `GameView.estimatingMeals: Set<String>`.

- [x] Tests: a meal is saved before the AI answers; an estimate is applied; AI failure leaves it uncounted and `retryMeals` fixes it; delete and edit during a request drop the late answer; rollover during a request; concurrent retries send once; blank or 501-character text throws `ArgumentError`.
- [x] Implement. `refresh()` and app start call `retryMeals()` for the last 7 days.

### Task 4: Fuel card, profile and day detail

**Files:** Create `lib/ui/screens/fuel_card.dart`, `test/ui/fuel_card_test.dart`; modify `wellness_cards.dart`, `settings_screen.dart`, `day_detail_screen.dart`, `system_copy.dart`.

- [x] Tests: no profile shows the set-up button; saving a profile shows the target; logging shows the meal, "left" and advice; an uncounted meal is labelled; over target is shown in words, not colour alone; 320 dp wide has no overflow.
- [x] Implement with existing tokens. Settings edits the profile; Day detail lists meals.

### Task 5: Verify

- [x] `flutter analyze` is clean and the whole test suite passes.
