# Simplified S4b (Colour blocks) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the dim Sage colours with palette C "Colour blocks" and rebuild every Home card in Sage, with the same cards and the same data.

**Architecture:** The two Sage palettes change in place. Tinted tiles come from a new small token set, `HxBlocks`, read through `context.hxBlock(...)`, which returns null outside Sage so every card keeps its Standard path. The shared card shells take a `block`; number-led cards share one Sage layout, `BlockFigure`.

**Tech Stack:** Flutter 3.44, Riverpod, flutter_svg (already present). No new dependency.

**Spec:** `docs/simplified-sage-plan-2026-12-20.md`; colour choice on the design canvas board `SageColours` (option C), founder, 2026-12-23. Executors read both.

## Founder decisions (2026-12-23)

1. Colours: **C · Colour blocks**, day and night.
2. Lower Home cards: **restyle every card**. Same cards, same data; order, size, stacking and "Adjust cards" keep working.
3. This ships **before S5**, so the colours are checked on the phone before Insights is built.

## Global Constraints

- "Standard design must look and behave as before."
- "No drift schema change, no new dependency and no native change without asking me."
- "Every number shown must come from real data."
- "New screens use palette colours and join the literal-colour guard (`test/design_system/sage_literal_colours_test.dart`)."
- Components read `context.hxLook`; they never check `HxDesign` directly.
- Keep files under 600 lines. `dashboard_view.dart` is already over (1444); only remove from it.
- Tasks are test-first, one commit each. Work in `~/AMSSolutions/Herculex-ios` on branch `feature/simplified-s5`.
- Use `~/flutter-3.44/bin/flutter` and `~/flutter-3.44/bin/dart analyze <path>` (per path; the whole-project analyze crashes). Format only touched files.
- **Never commit `outputs/`** (`git restore outputs/` after tests) and never commit a `pubspec.lock` downgrade.

## Card to colour map

Colour means area. Every one of the 20 `DashboardWidgetType`s is listed.

| Block | Cards (drawing) |
|---|---|
| sleep (purple) | sleep (`sleep`), recoverySummary (`breathe`), cnsLoad (`breathe`) |
| training (orange) | todaysPlan (`squatDay`, rest day `coffee`), miniWorkouts (`squatDay`), weeklyVolume (`squatDay`), latestPrs (`newPr`), workoutStreak (`squatDay`) |
| food (green) | macros (tiles keep icons), calorieTrends (`meals`), quickScan (`meals`), nutritionStreak (`meals`) |
| body (blue) | steps (`steps`), bodyweightTrends (`wakeUp`) |
| sand | fastingTimer (`coffee`), cycle (`breathe`), supplements (`water`), labs (`whatDoesThisMean`) |
| white card | remainingCalories (big number, as on the canvas), workoutCalendar (dense grid; new colours only) |

`BodyweightMiniCard` and `TrendCardsRow` are not used anywhere: leave them alone.

## Review Focus

- Half-width cards on a 360 px phone at text scale 2.0: nothing overflows.
- Night: the greeting card is bright yellow, so its drawing must use dark ink, not the night ink.
- A card with no data keeps saying "—" or its own message; it never shows a zero bar that looks measured.
- Switching Sage → Standard leaves no tint, drawing or bigger number behind.
- The card shape setting "compact" still applies to tinted tiles.

---

### Task 1: Palette C

**Files:**
- Modify: `lib/design_system/tokens/hx_colors/_sage_palettes.part.dart`
- Modify: `lib/design_system/tokens/hx_sleep_stages.dart`
- Modify: `lib/design_system/components/hx_nav_bar/_sage_pill.part.dart`
- Modify: `lib/design_system/components/hx_quick_add_button.dart`
- Test: `test/design_system/{sage_palette_test,hx_sleep_stages_test,app_theme_design_test,hx_glass_design_test,hx_nav_bar_sage_test}.dart`

**Interfaces:**
- Produces: the new values of `HxColors.of(b, theme, HxDesign.sage)`. No new fields.

Values (checked: every text token ≥ 4.5:1 on page, card and all tiles):

| Token | Day | Night |
|---|---|---|
| gradientTop/Mid/Bottom, background | F6F7F3 | 0B0E0D |
| primary / primaryText | 0B6B4B / 0B6B4B | 4BE3A0 / 6FEBB4 |
| primaryContainer / onPrimary | C5F1D0 / FFFFFF | 0F4A2A / 06130C |
| onSurface / onSurfaceVariant | 101A14 / 3B4A40 | F6F8F5 / C3D0C8 |
| secondary / tertiary | 47564C / 93A096 | B4C3BA / 66756C |
| surfaceContainer, surfaceContainerLowest | FFFFFF, FFFFFF | 171D1A, 171D1A |
| surfaceVariant | E9ECE5 | 222A26 |
| outline / outlineVariant | CBD1C6 / E2E6DD | 37423C / 2A332E |
| domainTraining / domainNutrition | F25C05 / 0D6B34 | FF8A3D / 8DF0AE |
| domainFasting / domainRecovery | 0B6E66 / 4C2FB0 | 5FE0D0 / D0C2FF |
| macroKcal / macroProtein | 101A14 / 0B6B4B | F6F8F5 / 4BE3A0 |
| macroCarbs / macroFat / macroFatText | D49A00 / F25C05 / A84300 | FFD166 / FF8A3D / FFA766 |
| success / warning / danger | 0D6B34 / 8A5200 / B3261E | 8DF0AE / FFD166 / FF9A8A |
| glassFill / glassBorder | FFFFFF / 00000000 | 171D1A / 00000000 |
| quickAdd | F25C05 | FF8A3D |

Sleep stages (deep, light, rem, awake): day `2E1A80, B7A6F5, 6B4FD0, F25C05`; night `D0C2FF, 5A43B8, 8F76E8, FF8A3D`.

- [ ] **Step 1: Update the tests first.** In `sage_palette_test.dart`: backgrounds `0xFFF6F7F3` / `0xFF0B0E0D`, and add `p.secondary` to the 4.5:1 text-token list. In `hx_sleep_stages_test.dart`: the two new Sage lists. In the other three tests replace the old Sage hex expectations: run `grep -rniE "F3EDE1|1F4D3A|FBF7EF|13221A" test` and update every *palette* expectation (cards are now `FFFFFF`, primary `0B6B4B`); drawing-authored colours in `hx_doodle_colors_test.dart` stay.
- [ ] **Step 2:** `~/flutter-3.44/bin/flutter test test/design_system` — expect failures on the old values.
- [ ] **Step 3: Apply the palette and stage values.** Update the header comment of `_sage_palettes.part.dart` (no longer "cream paper, forest, clay").
- [ ] **Step 4: Nav pill and quick add.** `_SageNavPill`: bar colour `hx.surfaceContainer`; selected item fill `hx.onSurface`, its icon and label `hx.background`; unselected icons `hx.secondary`. `HxQuickAddButton`, non-glass icon colour: `hx.isDark ? hx.background : hx.onSurface` (dark plus on orange). Add to `hx_nav_bar_sage_test.dart`: `'sage selection is ink on the card bar'` — the selected label's colour is `HxColors.of(Brightness.light, AppColorTheme.classicBlue, HxDesign.sage).background`.
- [ ] **Step 5:** `~/flutter-3.44/bin/flutter test test/design_system` — PASS.
- [ ] **Step 6: Commit** `feat(design): Sage colour blocks palette`

### Task 2: Tile tints

**Files:**
- Create: `lib/design_system/tokens/hx_blocks.dart` (export from `tokens.dart`)
- Modify: `lib/design_system/tokens/hx_look.dart`
- Test: `test/design_system/hx_blocks_test.dart`

**Interfaces:**
- Produces:
  - `enum HxBlock { hero, sleep, training, food, body, sand }`
  - `HxBlocks.day`, `HxBlocks.night`, `Color fill(HxBlock block)`, `static const Color HxBlocks.heroInk = Color(0xFF1C1600)`
  - `extension HxBlockContext on BuildContext { Color? hxBlock(HxBlock block); }` — null unless `hxLook.tintedCards`
  - `HxLook.tintedCards` (bool; standard false, sage true)

Values (hero, sleep, training, food, body, sand): day `FFD84D, DCD1FF, FFD2B8, C5F1D0, C3E9FB, FFEDB3`; night `FFD84D, 33246E, 6E2C0C, 0F4A2A, 0A415C, 4D3B08`.

- [ ] **Step 1: Write the failing test.**

```dart
test('ink and captions read on every tile (4.5:1)', () {
  for (final (b, blocks) in [(Brightness.light, HxBlocks.day), (Brightness.dark, HxBlocks.night)]) {
    final hx = HxColors.of(b, AppColorTheme.classicBlue, HxDesign.sage);
    for (final block in HxBlock.values.where((v) => v != HxBlock.hero)) {
      for (final fg in [hx.onSurface, hx.onSurfaceVariant, hx.secondary]) {
        expect(contrast(fg, blocks.fill(block)), greaterThanOrEqualTo(4.5), reason: '$b $block');
      }
    }
    expect(contrast(HxBlocks.heroInk, blocks.hero), greaterThanOrEqualTo(4.5));
  }
});
testWidgets('standard has no tint', ...);   // hxBlock(HxBlock.sleep) == null for both brightnesses
testWidgets('sage picks day or night', ...); // == HxBlocks.day.sleep, == HxBlocks.night.sleep
```

- [ ] **Step 2:** run it — FAIL (undefined). **Step 3:** implement, in the shape of `hx_sleep_stages.dart`. **Step 4:** PASS, plus `hx_look_test.dart` still passes.
- [ ] **Step 5: Commit** `feat(design): sage tile tints`

### Task 3: Drawing colours

**Files:**
- Modify: `lib/design_system/components/hx_doodle/hx_doodle_colors.dart`
- Modify: `lib/design_system/components/hx_doodle.dart`
- Test: `test/design_system/{hx_doodle_colors_test,hx_doodle_test}.dart`

**Interfaces:**
- Produces: `HxDoodle(id, {size, semanticLabel, bool onBrightFill = false})` — when true, maps with the Sage **day** palette and `Brightness.light`.

Blob values (day, night): `CFE3C8` → `9BE3AE, 178048`; `EADFC8` → `FFE08A, 8A6B10`; `D6E6E4` → `97D9F7, 0F719C`; `F6E1D2` → `FFB98F, B24E16`; `E4E0EE` → `C4B2FF, 5A43B8`. Other spot colours unchanged.

- [ ] **Step 1: Failing tests.** Change the night `CFE3C8` expectations to `0xFF178048`. Add `'a drawing on a bright fill keeps dark ink at night'`: pump `HxDoodle(HxDoodleId.wakeUp, onBrightFill: true)` in the dark Sage theme and expect its `SvgPicture`'s `colorMapper` to equal `HxDoodleColors.of(dayPalette, Brightness.light)`.
- [ ] **Step 2:** FAIL. **Step 3:** implement. **Step 4:** PASS (the existing "ink reads on every fill 3:1" test must pass with the new blobs; if one night blob fails, darken that blob, not the ink).
- [ ] **Step 5: Commit** `feat(design): drawing blobs in the new colours`

### Task 4: Card shells and the number layout

**Files:**
- Modify: `lib/features/dashboard/presentation/widgets/dashboard_shared.dart`
- Modify: `lib/design_system/components/hx_stat_tile.dart`
- Create: `lib/features/dashboard/presentation/widgets/block_figure.dart`
- Test: `test/features/dashboard/block_shells_test.dart`, `test/features/dashboard/block_figure_test.dart`
- Create: `test/support/card_harness.dart`

**Interfaces:**
- Consumes: `context.hxBlock`, `HxBlock`, `HxDoodle`.
- Produces:
  - `dashboardCard({..., HxBlock? block})` and `DashboardPill(..., HxBlock? block)`: when `context.hxBlock(block)` is non-null, that colour is the fill and `accent`, `color` and `gradient` are ignored.
  - `Widget cardMark(BuildContext context, HxDoodleId doodle, Widget icon, {double size = 40})` in `dashboard_shared.dart`: the drawing when `hxLook.showsDoodles`, else `icon`.
  - `HxStatTile(..., Color? fill)`: when set, `HxCard(fill: fill, accent: null)`; icon and bar keep `accent`.
  - `BlockFigure({required HxDoodleId doodle, required String label, required String value, String? hint, double? progress, Color? progressColor, Widget? action})`
  - `Future<void> pumpCard(WidgetTester t, Widget card, {HxDesign design = HxDesign.sage, Brightness brightness = Brightness.light, List<Override> overrides = const [], Size size = const Size(390, 844), double textScale = 1})`

`BlockFigure` layout (break at width < 220, as the cards do today): compact = drawing 52 with `action` at the far end, then label, value (`headlineMedium`, w700, `FittedBox` scale-down), hint (one line, `secondary`), bar. Wide = drawing 64, then the text column, then `action`. Above text scale 1.3 the drawing is 40.

- [ ] **Step 1: Failing tests.** `block_shells_test`: for `dashboardCard(block: HxBlock.sleep)`, `DashboardPill(block: HxBlock.body)` and `HxStatTile(fill: ...)` — Sage fill is the tile colour; Standard decoration equals the decoration without `block`; the `compact` card shape keeps its radius. `block_figure_test`: shows label, value, hint; no `LinearProgressIndicator` when `progress` is null; width 156 at text scale 2.0 → `tester.takeException()` is null.
- [ ] **Step 2:** FAIL. **Step 3:** implement. **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat(dashboard): tinted card shells and block figure`

### Task 5: Greeting and Today tiles

**Files:**
- Modify: `lib/features/dashboard/presentation/widgets/{home_greeting_card,home_today_tiles}.dart`
- Test: `test/features/dashboard/{home_greeting_card_test,home_today_tiles_test}.dart`

**Interfaces:** Consumes `context.hxBlock`, `HxBlocks.heroInk`, `HxDoodle.onBrightFill`.

- Greeting: `HxCard(fill: context.hxBlock(HxBlock.hero))`; all text `HxBlocks.heroInk`; button filled `heroInk` with white text; chip `heroInk` at 0.12 behind `heroInk` text; drawing `onBrightFill: true`.
- Tiles: fill by drawing: `sleep`→sleep, `squatDay`→training, `meals`→food, `steps`→body.

- [ ] **Step 1: Failing tests:** `'greeting is the yellow block with dark ink, day and night'`; `'each tile wears its area colour'`.
- [ ] **Step 2-4:** FAIL, implement, PASS. Mark `Colors.white` in the button `// fixed-colour: white on the dark hero button`.
- [ ] **Step 5: Commit** `feat(dashboard): yellow greeting and tinted today tiles`

### Task 6: Number cards

**Files:**
- Modify: `lib/features/dashboard/presentation/widgets/{sleep_steps_cards,weekly_volume_card,streak_cards,recovery_cards}.dart` (recovery: `CnsLoadMiniCard` only)
- Test: `test/features/dashboard/block_number_cards_test.dart`

**Interfaces:** Consumes `BlockFigure`, `block:`.

In Sage (`hxLook.tintedCards`) each card returns its shell with `block` and a `BlockFigure`; the Standard branch is the existing code, untouched. Same providers, same strings, same taps:

| Card | label | value | hint | progress |
|---|---|---|---|---|
| Sleep | SLEEP | `7.5 h` or `—` | the existing second line | none |
| Steps | STEPS TODAY | count or `—` | `of 9,000 steps` or `Sync or log today’s steps` | only when a record exists |
| Weekly volume | TOTAL VOLUME | `N sets` | `this week` | none |
| CNS | CNS LOAD | `NN%` | `FRESH` / `MODERATE` / other status | none |
| Streaks | NUTRITION / WORKOUT STREAK | `N days` / `N weeks` | `Best N days` when best > 0 | none |

- [ ] **Step 1: Failing tests,** per card with provider overrides (`todaySleepProvider`, `todaySleepScoreProvider`, `sleepTargetHoursProvider`, `todayStepsProvider`, `stepGoalProvider`, `weeklyMuscleVolumeProvider`, `cnsTrendsProvider`, `nutritionStreakProvider`, `workoutStreakProvider`): Sage shows a `BlockFigure` with the table's value; Standard shows no `BlockFigure`; with no steps record Sage shows `—` and no progress bar.
- [ ] **Step 2-4:** FAIL, implement, PASS.
- [ ] **Step 5: Commit** `feat(dashboard): number cards as colour blocks`

### Task 7: Food cards and trends

**Files:**
- Modify: `lib/features/dashboard/presentation/widgets/{macro_grid,remaining_calories_card,trend_cards,quick_scan_card}.dart`
- Test: `test/features/dashboard/block_food_cards_test.dart`

- Macros: every `HxStatTile` gets `fill: context.hxBlock(HxBlock.food)`.
- Remaining calories: stays a white card. Sage: the number is `headlineLarge` in `onSurface`, `danger` when over; bar `primary`, `danger` when over; "Exercise" uses `success`. Route the two green literals and `Colors.redAccent` through `hxSwap`.
- Trend cards: `_TrendPreviewCard` takes a `HxBlock` and a `HxDoodleId` (calories: food, `meals`; bodyweight: body, `wakeUp`); the drawing (size 36) sits before the label in Sage; the line stays in the accent.
- Quick scan: `block: HxBlock.food`; `cardMark` replaces the scanner circle; `Colors.white` → `hxSwap(Colors.white, (hx) => hx.onPrimary)`.

- [ ] **Step 1: Failing tests:** Sage tiles/cards have the food or body fill; Standard has none; with `remainingCaloriesProvider` null the card still says `Set a goal`.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(dashboard): food and trend cards as colour blocks`

### Task 8: Training cards

**Files:**
- Modify: `lib/features/dashboard/presentation/widgets/{smart_workout_launcher_card,mini_workouts_card,latest_prs_card,workout_calendar_card,calendar_day_details}.dart`
- Test: `test/features/dashboard/block_training_cards_test.dart`, existing `smart_workout_launcher_card_test.dart`

- Launcher (all four `dashboardCard` calls, loading and error too), mini workouts, PRs: `block: HxBlock.training` plus `cardMark`. PR values use `onSurface` in Sage.
- Mini workouts: its inner rows use `hx.surfaceContainer` in Sage; the three `0xFF10B981` → `hxSwap(..., (hx) => hx.success)`.
- Calendar stays a white card. `_partialColor` / `_doneColor` / `0xFFFF9F0A` become `hxSwap(..., (hx) => hx.warning / hx.success / hx.warning)`; keep the Standard values exact.

- [ ] **Step 1: Failing tests:** launcher and PR card have the training fill in Sage and none in Standard; a done calendar day dot is `hx.success` in Sage and `0xFF34C759` in Standard.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(dashboard): training cards as colour blocks`

### Task 9: Recovery, fasting, cycle, supplements, Labs

**Files:**
- Create: `lib/features/dashboard/presentation/widgets/fasting_timer_card.dart` (move `FastingTimerWidget` out of `dashboard_view.dart`, unchanged, in its own first commit)
- Modify: `recovery_cards.dart`, `cycle_focus_card.dart`, `lib/features/analytics/presentation/widgets/muscle_recovery_row.dart`, `lib/features/supplements/presentation/supplement_tracker_widget.dart`, `lib/features/labs/presentation/labs_view.dart` (`LabsEntryCard` only)
- Test: `test/features/dashboard/block_other_cards_test.dart`

- [ ] **Step 1: Move the fasting widget.** `dart analyze` both files, existing dashboard tests PASS. **Commit** `refactor(dashboard): fasting card in its own file`
- [ ] **Step 2: Failing tests:** each of the five wears its block from the map in Sage and none in Standard; recovery bars are `success` / `warning` / `danger` in Sage.
- [ ] **Step 3: Implement.** Recovery: `block: HxBlock.sleep`, green/amber/red → `hxSwap` to `success/warning/danger` (also in `muscle_recovery_row.dart`). Fasting: in Sage both states use a sand fill, no gradient, no border; ring `domainFasting`; `cardMark(coffee)`. Cycle: `block: HxBlock.sand`; phase colours via `hxInk`. Supplements: `block: HxBlock.sand`; `0xFF9B59B6` → `hxSwap` to `hx.primary`, green → `success`, orange → `warning`, white → `onPrimary`. Labs: `block: HxBlock.sand`, `cardMark(whatDoesThisMean)`.
- [ ] **Step 4:** PASS. **Step 5: Commit** `feat(dashboard): recovery, fasting, cycle, supplements and labs blocks`

### Task 10: Guard, verification, as built

**Files:**
- Modify: `test/design_system/sage_literal_colours_test.dart`
- Modify: `docs/simplified-sage-plan-2026-12-20.md`, `DEBT.md`

- [ ] **Step 1:** Add to `swept`: every dashboard widget file touched above plus `block_figure.dart`, `fasting_timer_card.dart`, `supplement_tracker_widget.dart`, `muscle_recovery_row.dart`, `hx_blocks.dart` is a token file and is **not** added. Run the test; mark what is meant to be fixed (`Colors.white` in `StackedEdgeFadeMask`: `// fixed-colour-start: mask alpha`).
- [ ] **Step 2: Full run.** `~/flutter-3.44/bin/flutter test` (whole suite), `dart analyze` on each touched directory, `~/flutter-3.44/bin/dart run tool/check_structure.dart` (no new violations against the count before Task 1), `git restore outputs/`.
- [ ] **Step 3: Look at it.** Render Home in Sage day and night with sample data (a golden-less widget test that writes a PNG to the scratch folder, or the simulator) and compare with the canvas board. Fix what differs.
- [ ] **Step 4:** Add an "S4b as built" section to the spec and any leftovers to `DEBT.md`.
- [ ] **Step 5: Commit** `docs: Simplified S4b as built`
- [ ] **Step 6: Stop.** Do not merge, push or send a build. Tell the founder the colours are ready and ask how they want to check them on the phone.
