# Simplified S9: phone-check fixes and Sage readability leftovers — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** approved by the founder on 2026-12-25 with D1–D3 as assumed; no phone findings. Native execution.

**Goal:** Sage words are readable day and night, two Sage layouts stop cutting text, and the build is on the founder's iPhone.

**Architecture:** No new components. Colours go through `context.hxTextOn` / `context.hxSwap`; layout fixes sit behind `context.hxLook.tintedCards`, so Standard cannot change.

**Tech Stack:** Flutter 3.44, Riverpod. No schema change, dependency or Edge Function.

**Spec:** `DEBT.md` "Sage leftovers" and the S9 request of 2026-12-25.

**Mockup:** https://claude.ai/artifact/7ivnCpQyVwJ25HUna5RwRE (before and after, day and night).

## Open decisions (plan assumes the first option of each)

| # | Question | Assumed | Other |
|---|---|---|---|
| D1 | Orange words in day Sage | Ink; orange stays on bars, icons, chips | Burnt orange `#A84300` |
| D2 | White words on orange (hub and Mini Workouts, not in DEBT) | Fill `#A84300` (Task 5) | Leave |
| D3 | The pale Sage grey, text in about 45 files | Change the palette colour (Task 4) | Only the two listed spots |
| D4 | Phone findings | None recorded yet | Each gets reproduced and a failing test first |

## What the check found (2026-12-25, measured)

- Grey fails at night too (3.0:1 to 3.5:1), not only by day (2.4:1 to 2.7:1).
- The Home steps value is already ink in Sage. DEBT is wrong; no code change.
- The same orange is also small text on the Trends "TRAINING" heading, the daily brief and coach subject labels, and today's weekday on Mini Workouts.
- Trends "THIS WEEK" is orange only on wide screens (840 px and up).
- A stack is always full width. The cycle card at text 1.3 overflows 34 px at 300–312 px and 1 px at 330–345 px; at 2.0, 151 px or more.

## Global Constraints

- Standard must not change.
- Small text is at least 4.5:1 in day and night Sage.
- Sage cards are flat (`hxFlat`). `core/` must not import `features/`.
- Test first. Widget tests with drift read something back before tearDown.
- Work in `~/AMSSolutions/Herculex-ios` on `feature/simplified-s9`; Flutter is `~/flutter-3.44/bin/flutter`.
- Commit with `git commit -F <file>` (a hook blocks commands containing `-n`); run the verify skill before each code commit.
- Not in scope: insight wording and under-two-weeks thresholds, bedtime chart, button fonts, slider thumb, Android widget night switching, watch app.

## Review Focus

1. Standard, all nine themes: every touched spot keeps its colour (tests in Tasks 1, 2, 3, 5, 6, 7).
2. Night Sage: orange words stay orange, they do not turn white (Task 1).
3. Cycle card outside a stack at large text: two lines of advice, no shrinking (Task 6).
4. A 320 pt phone, stack card about 260 px wide: nothing overflows (Task 6).
5. A mini workout name with no spaces: wraps, no overflow (Task 7).

---

### Task 1: Orange words turn to ink in day Sage

**Files:**
- Modify: `lib/design_system/tokens/hx_sage_swap.dart`
- Modify: `lib/features/buddy/presentation/gym_buddy_hub_view.dart` (lines 126, 223, 595, 905, 1586)
- Modify: `lib/features/analytics/presentation/views/insights_trends_view/_week_hero.part.dart:54`
- Modify: `lib/features/analytics/presentation/views/insights_trends_view.dart:153` (`_Group` heading)
- Modify: `lib/features/analytics/presentation/widgets/brief_hero_card.dart:37`, `brief_calls_card.dart:45`
- Modify: `lib/features/coach/presentation/widgets/coach_subject_card.dart:29`
- Modify: `lib/features/workouts/presentation/views/micro_workouts_view.dart:266`
- Test: `test/design_system/sage_small_text_test.dart` (new), `test/design_system/hx_sage_swap_test.dart`

**Interfaces:**
- Produces: `Color hxTextOn(Color status)` also maps `hx.domainTraining` to `hx.onSurface` in day Sage. Night Sage and Standard return the input.

- [ ] **Step 1: Failing tests.** In `hx_sage_swap_test.dart`, with that file's `_contextFor`:

```dart
testWidgets('training orange is ink as text in day sage only', (t) async {
  final day = await _contextFor(t, Brightness.light, design: HxDesign.sage);
  expect(day.hxTextOn(day.hx.domainTraining), day.hx.onSurface);
  final night = await _contextFor(t, Brightness.dark, design: HxDesign.sage);
  expect(night.hxTextOn(night.hx.domainTraining), night.hx.domainTraining);
  final std = await _contextFor(t, Brightness.light, design: HxDesign.standard);
  expect(std.hxTextOn(std.hx.domainTraining), std.hx.domainTraining);
});
```

In the new file, for both brightnesses, pump each screen with `pumpCard` (`width: 390, height: 844` for whole screens) and assert
`expect(dimTexts(t, find.byType(X), paletteOf(HxDesign.sage, b).background), isEmpty)`:

| X | Data |
|---|---|
| `GymBuddyHubView`, all three tabs and the lift sheet | override `allBuddiesWithUserProvider` (the user and one buddy), `buddyPrFeedProvider`, `comparisonExercisesProvider` |
| `CoachSubjectCard`, `BriefCallsList` | a `CoachItem` with `domain: CoachDomain.training` |
| `BriefHeroCard` | `BriefSubject(kind: SubjectKind.recovery, ...)`, `cards: const []` |
| `MicroWorkoutsView` | override the providers it watches, with one mini workout |

For Trends, add to `sage_readability_test.dart` beside the "See the numbers" test and reuse its overrides: at 390 px wide check the `'TRAINING'` text, at 900 px with a real `insightsWeekSummaryProvider` value check `'THIS WEEK'`; each `contrastOf(color, ...) >= 4.5`.

- [ ] **Step 2:** `flutter test test/design_system/sage_small_text_test.dart test/design_system/hx_sage_swap_test.dart` — expect FAIL with ratios of 2.9 to 3.3.
- [ ] **Step 3:** Extend `hxTextOn`, then wrap each listed text colour in `context.hxTextOn(...)`. Icons, bars, borders and chip washes keep the orange.
- [ ] **Step 4:** Same command — PASS.
- [ ] **Step 5:** Commit `fix(sage): print orange words in ink by day`.

### Task 2: Record ranks keep their mark

**Files:**
- Modify: `lib/features/analytics/presentation/views/personal_records_view.dart:130-143`
- Test: `test/design_system/sage_small_text_test.dart`

**Interfaces:**
- Consumes: `hxTextOn` (Task 1).

- [ ] **Step 1: Failing test.** Override `allOneRmsProvider` with four records. Sage, day and night: no dim text, and rank `'1'` sits in a circle filled `hx.domainTraining.withValues(alpha: 0.18)`; rank `'4'` has none. Standard: rank `'1'` is `hx.domainTraining` with no circle.
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** In Sage (`context.hxLook.tintedCards`) and `rank <= 3`, draw the number in a 24 px circle with that fill, coloured `context.hxTextOn(hx.domainTraining)`.
- [ ] **Step 4:** Run — PASS.
- [ ] **Step 5:** Commit `fix(sage): readable top three record ranks`.

### Task 3: Rest day, vacation day and empty session

**Files:**
- Modify: `lib/features/programs/presentation/widgets/day_column_card.dart:252,259` (`_eventBanner` also takes the `BuildContext`)
- Modify: `lib/features/programs/presentation/sheets/day_detail_sheet.dart:439,448`
- Test: `test/design_system/sage_small_text_test.dart`, `test/widgets/day_detail_sheet_test.dart`

- [ ] **Step 1: Failing tests.** `DayColumnCard` with a `vacation` event and no rows (override `clockProvider` with `FakeClock`): no dim text, day and night. In the sheet test, a row with `exerciseCount: 0` under Sage: the "No exercises yet" text and its icon are `hx.secondary`; under Standard they are `AppColors.tertiary`.
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** Replace the text and icon colour with `context.hxSwap(AppColors.tertiary, (hx) => hx.secondary)`. Washes stay.
- [ ] **Step 4:** Run — PASS.
- [ ] **Step 5:** Commit `fix(sage): readable rest days and empty sessions`.

### Task 4: The Sage grey itself (D3)

**Files:**
- Modify: `lib/design_system/tokens/hx_colors/_sage_palettes.part.dart`
- Test: `test/design_system/sage_palette_test.dart`

- [ ] **Step 1: Failing test.** Add `p.tertiary` to the list in `'sage text tokens reach 4.5:1 on page and card'`.
- [ ] **Step 2:** `flutter test test/design_system/sage_palette_test.dart` — FAIL (2.53).
- [ ] **Step 3:** `tertiary`: day `0xFF66726A`, night `0xFF7C8981`.
- [ ] **Step 4:** Run `flutter test test/design_system/` — PASS.
- [ ] **Step 5:** Commit `fix(sage): darken the pale grey so it reads as text`.

Limit: on tinted tiles this grey is still under 4.5:1 (2.8 to 4.3). Any grey text the Task 1 tests find on a tile moves to `hx.secondary`.

### Task 5: White words on orange (D2)

**Files:**
- Modify: `lib/design_system/tokens/hx_sage_swap.dart`
- Modify: `gym_buddy_hub_view.dart` (`HxTopTabs` accent at 75; buttons at 748, 1286, 1453)
- Modify: `micro_workouts_view.dart` (`HxTopTabs` accent at 91; its three button fills use the getter too)
- Test: `test/design_system/sage_small_text_test.dart`

**Interfaces:**
- Produces: `Color get hxTrainingFill` — `hxSwap(hx.domainTraining, (hx) => hx.macroFatText)`.

- [ ] **Step 1: Failing test.** Day and night Sage: the selected tab label and the "Train" button label are at least 4.5:1 on their fill (read the button fill from its `Material`, as `sage_readability_test.dart` does). Standard: both fills are `hx.domainTraining`.
- [ ] **Step 2:** Run — FAIL (3.33).
- [ ] **Step 3:** Add the getter and use it at the listed places.
- [ ] **Step 4:** Run — PASS.
- [ ] **Step 5:** Commit `fix(sage): readable labels on orange tabs and buttons`.

### Task 6: Cycle card fits its stack

**Files:**
- Modify: `lib/features/dashboard/presentation/widgets/cycle_focus_card.dart`
- Test: `test/design_system/sage_readability_test.dart`

- [ ] **Step 1: Failing test.** Luteal fixture with the app's full advice text and status `'Deload Recommended'`. Height 184, widths 260, 300, 312, 330, 345, scales 1.0, 1.15, 1.3, 2.0, day and night: `expect(t.takeException(), isNull)`. The advice has `maxLines` 2 at 1.0 and 1.15, and 1 at 1.3. With no height at 1.3 it has 2 and no `FittedBox` wraps the card body.
- [ ] **Step 2:** Run — FAIL with bottom overflows.
- [ ] **Step 3:** Sage only, when the height is bounded: advice gets one line if the text scale is over 1.15, and the content sits in `FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.topLeft)` at the card's width, the rule `BlockFigure` already follows.
- [ ] **Step 4:** Run — PASS.
- [ ] **Step 5:** Commit `fix(sage): keep the cycle card inside its stack`.

### Task 7: Long mini workout names

**Files:**
- Modify: `lib/features/dashboard/presentation/widgets/mini_workouts_card.dart` (name `Text` in `_buildRoutineRow`)
- Test: `test/design_system/sage_readability_test.dart`

- [ ] **Step 1: Failing test.** Names `'Incline Dumbbell Bench Press Paused Repetitions'` and a 40-letter word with no spaces; widths 312 and 260, scales 1.0 and 1.3: `didExceedMaxLines` false, `overflow` not ellipsis, no exception, also at height 184. Standard keeps `maxLines: 1` with ellipsis.
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** In Sage, no `maxLines` and no `overflow` (an ellipsis with null `maxLines` cuts at one line).
- [ ] **Step 4:** Run — PASS.
- [ ] **Step 5:** Commit `fix(sage): show a long mini workout name whole`.

### Task 8: Pin the steps value, finish, install

**Files:**
- Test: `test/design_system/sage_small_text_test.dart`
- Modify: `DEBT.md`

- [ ] **Step 1:** Add `StepsDashboardCard` with a record, day and night: no dim text on the body tile. It passes already; it pins the finding.
- [ ] **Step 2:** `DEBT.md` "Sage leftovers": drop the fixed items and the steps claim, update the date.
- [ ] **Step 3:** `flutter test` — 7,007 or more pass, 9 skipped, 0 failed; then `git restore outputs/`.
- [ ] **Step 4:** `~/flutter-3.44/bin/dart analyze lib test tool scripts docs` — 0 errors. `dart run tool/check_structure.dart` — 63 or fewer.
- [ ] **Step 5:** One reviewer over the whole branch; fix what it finds.
- [ ] **Step 6:** Merge into `master`. In the SSD repo: `git pull --ff-only /Users/aleksandarbojic/AMSSolutions/Herculex-ios master`, leaving `pubspec.lock` alone.
- [ ] **Step 7:** Release build with the three dart-defines from `.vscode/launch.json` (never printed), install with `devicectl`. Phone unreachable: ask before an over-the-air link.
- [ ] **Step 8:** Update the Todoist phone-check task. Ask before pushing to GitHub.
