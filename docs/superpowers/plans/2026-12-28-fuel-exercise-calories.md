# Fuel stage 2: Calories per Exercise Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Every exercise shows the calories it burns, quest clear shows the total, and the Fuel card shows the day's burn.

**Architecture:** Pure maths in `lib/domain/burn.dart`; the AI may set `ExerciseSet.kcal`, bounded by our own estimate; existing screens display it.

**Spec:** `docs/superpowers/specs/2026-12-28-fuel-calorie-target-design.md`, "Calories per exercise" (build order step 2).

## Global Constraints

- Numbers are the extra burn above rest, so nothing is counted twice.
- Only logged sets count as burned.
- An AI number outside half to double our estimate is pulled back to that range.
- Changing a set's target drops the AI number; our estimate takes over.
- Apple Health active calories and logged work are never summed. With Health steps, logged walking sets are not added again.
- Weight unknown: assume 70 kg. Old saves load.

## Tasks

1. `burn.dart`: `double setKcal(ExerciseSet, {double? weightKg})`, `int loggedKcal(QuestPlan?, {weightKg})`, `List<ExerciseBurn> exerciseBurns(QuestPlan, String Function(ExerciseSet), {weightKg})`, `DayBurn? dayBurn(DayRecord, {profile, weightKg, health})`; `ExerciseSet.kcal`.
2. AI: `kcal` in the set schema, prompt and `parseAiQuest`.
3. UI: list on the Home quest card, per set in the runner, total on quest clear and Day detail, day burn on the Fuel card.
4. `flutter analyze` and the full suite.
