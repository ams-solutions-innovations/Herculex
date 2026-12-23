# Simplified S4 (loved screens, polish) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Sleep, Log weight, Rambler, Workouts, Nutrition and Profile read correctly in Sage, day and night, with no hard-coded colour clashing with the cream page.

**Architecture:** Two context helpers (`hxSwap` for chrome and status colours, `hxInk` for category colours) return today's literal in Standard and a Sage colour in Sage, so Standard cannot change. Sleep stage colours become a per-design set. A source-scanning guard test holds each swept file clean.

**Tech Stack:** Flutter 3.44.9, Riverpod, flutter_test. No new packages, no schema change.

**Spec:** [docs/simplified-sage-plan-2026-12-20.md](../../simplified-sage-plan-2026-12-20.md) (phase S4, D1, D4), DEBT.md "Sage S4", canvas boards `SageReal1` and `SageNight` for sleep stage colours.

## Global Constraints

- Reskin only (D1): no layout, flow, copy or size change.
- Standard looks exactly as today under every colour theme, light and dark. Every change goes through `hxSwap`, `hxInk`, `HxFrost` or `HxSleepStages.of`.
- Work in `~/AMSSolutions/Herculex-ios` on `feature/simplified-s4`. Use `~/flutter-3.44/bin/flutter`. Never run tests on the SSD.
- Imports are `package:herculex/...`. `core/` and `design_system/` never import `features/`.
- `dart run tool/check_structure.dart` stays at 63 violations.
- `dart format` only the files you touched. `git restore outputs/` after test runs; never commit `outputs/`.
- Line numbers below are at `a26ed776`. Master has since merged Martin's `33658f83` (merge `aa16b01f`), which moved lines in the workouts, log entry and recipe files: match on the code, not the number. The guard's failure list is the authority on what is left in a file.
- Commit after each task, with the attribution line from the session.

### Colour rules (every per-screen task applies these)

| Rule | The literal is | Becomes |
| --- | --- | --- |
| **R1** | white / black / grey used as surface, border, grid line or text on a themed surface | `context.hxSwap(x, (hx) => hx.surfaceContainer / outlineVariant / onSurface / onSurfaceVariant)` by role |
| **R2** | white / black foreground on an accent fill (`primary`, a domain colour, a status colour) | `context.hxSwap(x, (hx) => hx.onPrimary)` |
| **R3** | a status colour: red = error/delete/recording, green = success, orange/amber = warning | `context.hxSwap(x, (hx) => hx.danger / success / warning)`; a tinted fill keeps its alpha on the new colour |
| **R4** | a category or data colour used as text, icon or solid fill | `context.hxInk(x)` |
| **K** | fixed on purpose | keep, and mark `// fixed-colour: <reason>` (or a `-start` / `-end` block) |

**K covers:** anything drawn on a camera view, photo or scrim; barrier and shadow colours; physical colours (plates, resistance bands, calendar); exported artwork (share card); a fill the user picked (template folder, avatar); celebration particles; a chart tooltip on its own dark bubble; a low-alpha tint fill with no literal foreground.

Red error boxes (`Colors.red.shade900` at 0.2, borders and text in `red.shade200/300/700`) are R3: fill `danger` at 0.10, border and text `danger`.

## Review Focus

1. A Standard theme whose `onPrimary` is black (Sunny Yellow dark, Ocean Teal dark): white-on-accent spots must stay white there. Test in Task 1.
2. Sage night: accents are light, so white on them is about 2:1. Foreground on an accent must be `onPrimary` and reach 4.5:1. Test in Task 1.
3. Blur removed but the fill left translucent: the screen behind shows through sharp and the sheet is unreadable. Test in Task 2.
4. Pale category colours (lime, amber, cyan set types and RPE steps) vanishing on cream. Test in Task 1.
5. Sage switching day/night with a sleep chart on screen: painters must repaint with the new stage colours. Test in Task 3.

---

### Task 1: Swap helpers and the literal-colour guard

**Files:**
- Create: `lib/design_system/tokens/hx_sage_swap.dart`
- Modify: `lib/design_system/tokens/tokens.dart` (export it)
- Test: `test/design_system/hx_sage_swap_test.dart`, `test/design_system/sage_literal_colours_test.dart`, `test/design_system/sage_palette_test.dart`

**Interfaces — Produces:**
- `extension HxSageSwap on BuildContext { Color hxSwap(Color standard, Color Function(HxColors hx) sage); Color hxInk(Color data); }`
- `Color inkedOnPaper(Color data, HxColors hx)`
- `const List<String> swept` in the guard test; every later task appends its files to it.

- [ ] **Step 1: Write the failing tests**

`hx_sage_swap_test.dart`, pumping with `AppTheme.buildTheme(brightness, theme, design)`:
- `standard returns the literal in every theme and brightness`: for all `AppColorTheme.values` × `Brightness.values`, `hxSwap(Colors.white, (hx) => hx.onPrimary) == Colors.white` and `hxInk(const Color(0xFFAED581)) == const Color(0xFFAED581)`.
- `sage takes the palette colour`: day `hxSwap(Colors.redAccent, (hx) => hx.danger) == const Color(0xFFA63D24)`; night `== const Color(0xFFF08A70)`.
- `inked category colours read on a sage card`: for both brightnesses and each of `0xFFAED581, 0xFFFFD54F, 0xFF4DD0E1, 0xFFFFB74D, 0xFF81C784, 0xFFEAB308, 0xFF84CC16, 0xFF94A3B8, 0xFF42A5F5, 0xFFE53935`: contrast of `inkedOnPaper(c, sage)` against `sage.surfaceContainer` ≥ 4.5.

In `sage_palette_test.dart`, add `sage onPrimary reads on every accent fill`: for both brightnesses, `onPrimary` against `primary, danger, success, warning, domainRecovery, domainNutrition, macroFatText` ≥ 4.5; and `onSurface` against `primaryContainer` ≥ 4.5.

`sage_literal_colours_test.dart`: a function `List<String> unswept(String source)` (in the test file) returns `"<line>: <code>"` for each match of

```
(?<![A-Za-z0-9_])(Color\(0x|Color\.from(ARGB|RGBO)\(|Colors\.(?!transparent)[a-zA-Z])
```

that is not excused. Excused: a comment line; `hxSwap(` or `hxInk(` on that line or the 3 above; `// fixed-colour:` on that line or the one above; inside `// fixed-colour-start:` … `// fixed-colour-end`. Tests:
- `flags a bare literal` (`color: Colors.white,` gives 1 result), `ignores AppColors` (`AppColors.primary` gives 0), and one passing case per excuse.
- `swept files stay clean`: for each path in `swept` (starts empty), `unswept(File(path).readAsStringSync())` is empty, with the path in the failure reason.

- [ ] **Step 2: Run** `~/flutter-3.44/bin/flutter test test/design_system/` — expected: FAIL, `hxSwap` undefined.

- [ ] **Step 3: Implement** `hx_sage_swap.dart`. Both helpers act only when `hxLook.design.isSimplified`.

```dart
/// Darkens (or at night lightens) [data] toward ink until it reads on a card.
Color inkedOnPaper(Color data, HxColors hx) {
  double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  for (var step = 0; step <= 10; step++) {
    final c = Color.lerp(data, hx.onSurface, step / 10)!;
    if (contrast(c, hx.surfaceContainer) >= 4.5) return c;
  }
  return hx.onSurface;
}
```

If a contrast assertion on the palette fails, stop and report it; do not retune palette values without the founder.

- [ ] **Step 4: Run** the same command — expected: PASS.
- [ ] **Step 5: Commit** `feat(design): sage colour swap helpers and literal guard`

---

### Task 2: The three hand-rolled blurs

**Files:**
- Create: `lib/design_system/components/hx_frost.dart` (export in `components.dart`)
- Modify: `lib/features/measurements/presentation/weight_picker_sheet.dart:307` (Log weight dial), `lib/features/nutrition/presentation/sheets/serving_size_picker_sheet.dart:321`, `lib/features/workouts/presentation/widgets/live_workout_banner.dart:95`
- Test: `test/design_system/hx_frost_test.dart`, `test/weight_picker_sheet_test.dart`, `test/features/nutrition/serving_size_picker_sheet_test.dart`, `test/features/workouts/live_workout_banner_sage_test.dart`

**Interfaces — Produces:** `HxFrost({required double sigma, required Widget child})`, and `static Color fill(BuildContext context, Color color, {required double alpha})`. With `useGlass` it blurs and applies the alpha; without, it returns `child` and the opaque `color`.

- [ ] **Step 1: Write the failing tests**
  - `hx_frost_test.dart`: Standard has one `BackdropFilter` and `fill(..., alpha: 0.9).a` is 0.9; Sage has none and `.a` is 1.0.
  - Both existing sheet tests, new case `sage sheet is flat and opaque` (Sage theme): no `BackdropFilter` inside the sheet widget, and the sheet's top `BoxDecoration.color!.a == 1.0`.
  - Banner test, with an active session from `test/support/test_database.dart`: in Sage no `BackdropFilter`, and the session title's colour equals `0xFF1C2B22`; in Standard the title is `Colors.white`. Dispose the widget at the end (it runs a 1 s timer).
- [ ] **Step 2: Run** the four files — expected: FAIL.
- [ ] **Step 3: Implement.** Replace each `BackdropFilter` with `HxFrost`, each translucent sheet fill with `HxFrost.fill`. Banner in Sage: both gradient stops `hxSwap(..., (hx) => hx.primaryContainer)`; text at 148 and 161 `onSurface` / `onSurfaceVariant` (R1); 221 R2; the pulsing dot at 267 `success` (R3).
- [ ] **Step 4:** Add the banner and `hx_frost.dart` to `swept`; run the four files and the guard — expected: PASS.
- [ ] **Step 5: Commit** `feat(design): no blur in sage on sheets and workout banner`

---

### Task 3: Sleep stage colours from the palette

**Files:**
- Modify: `lib/design_system/tokens/hx_sleep_stages.dart`; in `lib/features/sleep/presentation/widgets/`: `sleep_ring.dart`, `sleep_timeline_card.dart`, `sleep_bedtime_chart.dart`, `sleep_stage_tiles.dart`, `sleep_summary_card.dart`
- Test: `test/design_system/hx_sleep_stages_test.dart`, `test/features/sleep/sleep_tracking_view_test.dart`

**Interfaces — Produces:**
- `class HxSleepStages` with fields `deep, light, rem, awake`; `static const standard, sageDay, sageNight`; `static HxSleepStages of(BuildContext context)`.
- `Color sleepStageColor(SleepStage stage, HxSleepStages stages)`
- `SleepRingPainter(..., this.stages = HxSleepStages.standard)`; the timeline and bedtime painters take `stages` too.

| Set | deep | light | rem | awake |
| --- | --- | --- | --- | --- |
| standard | `5B3FE0` | `A493FF` | `5CD0FF` | `FFB547` |
| sageDay | `1F4D3A` | `9DB8A3` | `7FA36B` | `E07A3F` |
| sageNight | `9CC9AA` | `5E7F6C` | `8E84D8` | `D9844F` |

- [ ] **Step 1: Write the failing tests:** `of` returns each set for its design and brightness with the values above; the four colours in each set are distinct; a `SleepRingPainter` for a `TimedNight` with `stages: HxSleepStages.sageDay` draws `0xFF9DB8A3`; `shouldRepaint` is true when only `stages` differs.
- [ ] **Step 2: Run** both files — expected: FAIL.
- [ ] **Step 3: Implement.** Widgets call `HxSleepStages.of(context)` and pass it to painters; every painter's `shouldRepaint` compares `stages`. Stage labels stay as they are.
- [ ] **Step 4: Run** `flutter test test/features/sleep test/design_system` — expected: PASS.
- [ ] **Step 5: Commit** `feat(sleep): sage sleep stage colours`

---

## Per-screen tasks (4 to 10)

Each follows the same five steps:

- [ ] **Step 1:** Append the task's files to `swept`.
- [ ] **Step 2:** Run `flutter test test/design_system/sage_literal_colours_test.dart` — expected: FAIL, listing exactly this task's literals.
- [ ] **Step 3:** Apply the colour rules and the file notes below. Drop `const` where a swap needs it.
- [ ] **Step 4:** Run the guard and the task's test folder — expected: PASS. `flutter analyze` on the touched files: 0 errors.
- [ ] **Step 5:** Commit with the message given.

### Task 4: Sleep (26 literals)

Tests: `test/features/sleep`. Commit: `feat(sleep): sage colours on sleep cards and sheet`. Paths under `lib/features/sleep/presentation/`.

- [ ] `sheets/manual_sleep_entry_sheet.dart`: the three slider colours `6366F1` → `domainRecovery`, `818CF8` → `domainFasting`, `A855F7` → `macroFatText`; save button fill `domainRecovery`, its foreground R2.
- [ ] `widgets/sleep_lifting_correlation_chart.dart`: indigo series → `domainRecovery` (same alphas); dot stroke (163) → `surfaceContainer`; grid lines at white 0.05 (173, 178) → `outlineVariant`, invisible on cream today.
- [ ] `widgets/sleep_weightlifting_impact_card.dart`: tier colours (18–24) → `success`, `domainRecovery`, `warning`, `danger` (the helper takes the context); 129 → `domainFasting`, 141 → `warning`, 164 → `domainRecovery`, 172 → `success`.
- [ ] Steps 1–5.

### Task 5: Log weight and body measurements (36 literals)

Tests: `test/features/measurements test/weight_picker_sheet_test.dart`. Commit: `feat(measurements): sage colours`. Paths under `lib/features/measurements/presentation/`.

- [ ] `weight_picker_sheet/_painter.part.dart:394` (centre dot): R2, passed into the painter as `pipColor`.
- [ ] `weigh_in_extras.dart` (full-screen photo viewer): K.
- [ ] `measurements_view.dart`: change colours (302–303) green → `success`, orange → `warning`, blue → `domainRecovery`; photo badges (578–601) K.
- [ ] `metric_detail_view.dart`: same change colours (164–168, 983); tooltip (400, 408) K; delete button (705) `danger` fill with `onPrimary` text.
- [ ] `body_fat_ai_dialog.dart`: 416, 855, 866 R2; 433 `success`; 546 R1; 633–731 are on photos, K; 922, 932 R4; 1075–1086 error box.
- [ ] Steps 1–5.

### Task 6: Rambler (35 literals)

Tests: `test/features/nutrition`. Commit: `feat(nutrition): sage colours in rambler`. Paths under `lib/features/nutrition/presentation/`.

- [ ] `dialogs/rambler_food_dialog.dart`: listening state `redAccent` → `danger` (422–589); selected meal chip (392), mic glyph (579) and spinners (875, 903) R2; error box (336–352); remove icon (770) `danger`; save button (917) `success` with `onPrimary`.
- [ ] `dialogs/rambler_recipe_dialog.dart`: error box (402–413); spinners (537, 556) R2; 568 `success`.
- [ ] `widgets/rambler_recipe_input_section.dart`: recording `redAccent` → `danger`; 202 R2.
- [ ] `widgets/rambler_recipe_item_card.dart:64`: `danger`.
- [ ] Steps 1–5.

### Task 7: Nutrition (102 literals)

Tests: `test/features/nutrition`. Commit: `feat(nutrition): sage colours`. Paths under `lib/features/nutrition/presentation/`.

- [ ] `views/barcode_scanner_view.dart` (24): a camera screen, K for the whole file in one block.
- [ ] `views/nutrition_view.dart`: under/over text (1002–1005, 1253–1254) green → `success`, light blue → `domainRecovery`, orange/amber → `warning`; 1122 `warning`; selected bar border (1152) `onSurface`; flame icon (1194) `macroFatText`; carb levels (1329–1331, 1407–1409) R4; 2575–2691 `danger`; 3053 `success`.
- [ ] `views/nutrition_targets_view.dart`: phase colours (37–40) and carb levels (2392–2394) are data, block K at the definition and R4 where used; phase button (564, 576) fill `hxInk(phaseColor)`, foreground R2; green "match" states (1154, 1870–2155) `success`.
- [ ] `sheets/food_picker_sheet.dart`: Rambler tile colour (602) R4; shadows (729–730) K; 857, 971, 1734 R2.
- [ ] `sheets/log_entry_sheet.dart`: 584, 1236 R2; 803–807 `danger`; the recipe menu added by `33658f83` (red delete fill `danger` with R2 text, two `redAccent` texts `danger`); insight tones (1106–1107) `success` / `warning`.
- [ ] `dialogs/gemini_photo_analysis_dialog.dart` (257–259): rating → `success`, `warning`, `macroFatText`. `widgets/gemini_photo_panels.dart`: error box; star and score (68, 73) R2.
- [ ] `dialogs/barcode_product_review_dialog.dart`, `sheets/custom_food_form_sheet.dart`: error boxes. `dialogs/label_capture_dialog.dart`: `warning`.
- [ ] `widgets/food_nutrition_gradient.dart`: card tints, K. `widgets/macro_chart.dart`: min line (56) `warning`; dot stroke (277) `surfaceContainer`; 254 tooltip K.
- [ ] `views/recipe_builder_view.dart` (692–693): `primary` with `onPrimary`. `views/calorie_meal_goals_view.dart` (212, 311), `views/goals_view.dart:440`: R2. `views/nutrient_overview_view.dart:257`: `warning`. `sheets/serving_size_picker_sheet.dart` centre dot: R2 as in Task 5.
- [ ] Steps 1–5.

### Task 8: Workouts, while logging (147 literals)

Tests: `test/features/workouts`. Commit: `feat(workouts): sage colours while logging`. Paths under `lib/features/workouts/presentation/`.

- [ ] `widgets/set_type_menu.dart`: block K around the set-type table (99–401); add `Color accentOn(BuildContext context) => context.hxInk(accentColor);` to `SetTypeInfo` and use it everywhere `info.accentColor` is read today; remove buttons (677–735) `danger`; 898–904, 1643–1669 `warning`; selected chip text (1351) R2; 1525/1531, 1909/1915 R4.
- [ ] `views/dynamic_workout_view/_set_headline.part.dart`: RPE text (82) `hxSwap(..., (hx) => hx.domainRecovery)`; set-type table (98–106) block K, inked at its caller.
- [ ] `dialogs/full_screen_rpe_picker.dart`: scale colours (48–111, 461–466) block K; where one colours text or a border use `hxInk`; barrier, knob and knob shadow K.
- [ ] `views/dynamic_workout_view/_set_extras.part.dart` (45–117) and `widgets/active_exercise_card.dart` (2110–2202): coloured button fill `hxInk`, its text R2.
- [ ] `widgets/active_exercise_card.dart`: 2055 R2; set tints (2342–2395) K; purple (2486–2541) `domainRecovery`.
- [ ] `sheets/duration_wheel_sheet.dart`: all teal → `domainFasting` (text on a teal fill R2); painter colours passed in.
- [ ] `sheets/plate_calculator_sheet.dart`: plate colours (27–44) block K; selected chip text (223) R2.
- [ ] `widgets/mini_workout_sparkles.dart`: particles K; `successColor` (150, 277, 383) `success`; check glyph (339) R2.
- [ ] `widgets/fullscreen_workout_kit.dart`: `supersetCyan`, `successInk`, button highlight K. `views/dynamic_workout_view/_exercise_page.part.dart:259`: `hxInk(supersetCyan)`. `views/full_screen_rest_timer_view/_pieces.part.dart:206`: `hxInk(accent)`.
- [ ] `widgets/rest_timer_banner.dart` (solid `primary` fill): all white R2.
- [ ] `views/active_workout_view/_controls.part.dart`: 31 R2; 60 K; orange and cyan icons (226, 240) R4. `_exercise_group.part.dart:148`: R2.
- [ ] `sheets/media_controls_sheet.dart`: barrier and shadow K; play glyph (456) R2.
- [ ] Steps 1–5.

### Task 9: Workouts, planning and history (127 literals)

Tests: `test/features/workouts`. Commit: `feat(workouts): sage colours in planning and history`. Paths under `lib/features/workouts/presentation/`.

- [ ] `views/templates_view.dart`: folder art on the user's folder colour (335–420, 740–924, 1475–1495) and the swatch check (1597) K; delete `redAccent` (1059, 1199, 1364) `danger`; 1758, 1832 R2.
- [ ] `views/micro_workouts_view.dart`: greens → `success`, `F59E0B` → `warning`, `Colors.red` → `danger`; clay buttons (64, 799, 1149) get fill `hxSwap(hx.domainTraining, (hx) => hx.macroFatText)` and foreground R2 (white on clay is 3:1); 276 R2.
- [ ] `sheets/exercise_picker_sheet.dart`: white on fills R2; `blueAccent` (696, 1244) R4.
- [ ] `dialogs/exercise_ai_scan_dialog.dart`: 328–427 on the photo K; error box; 635 R2.
- [ ] `views/workout_finish_view/_share.part.dart`: exported artwork, one K block for the file. `_photo.part.dart`: 64 `danger`; sync states (193–233) green → `success`, blue → `domainRecovery`. `_cards.part.dart:114`: R2.
- [ ] `views/template_builder_view.dart`: orange (1102–1172) `warning`; 1432 R2.
- [ ] `views/workout_history_view.dart`: 169, 188 `danger`; 422–447 on photos K. `views/workouts_view.dart`: 417, 1491, 1557 `danger`; 1083 R2.
- [ ] `sheets/accessory_tray_sheet.dart`: band colours K. `sheets/exercise_affinity_sheet.dart` (44–47): R4. `sheets/smart_substitution_sheet.dart`: 332 R2, 463–469 R4. `sheets/progression_override_sheet.dart`: `danger`. `sheets/reorder_exercises_sheet.dart`: shadow K.
- [ ] `sheets/equipment_variant_sheet.dart` (added by `33658f83`): white icons, text and 0.22 circle on the selected tile R2.
- [ ] `views/workouts_view.dart`: the new `redAccent` tint (about 1796) `danger`.
- [ ] `views/custom_exercise_builder_view.dart:203`, `views/set_types_guide_view.dart:175`, `widgets/exercise_artwork.dart:84`: R2. `widgets/equipment_icon.dart:186` default: K.
- [ ] Steps 1–5.

### Task 10: Profile (49 literals plus 13 avatar identity colours)

Tests: `test/features/profile`. Commit: `feat(profile): sage colours`. Paths under `lib/features/profile/presentation/`. `domain/greek_avatar.dart` is identity data in plain Dart: not touched, not swept.

- [ ] `profile_view/_identity.part.dart`: black glyph on the avatar badge (69, 834) K; 280, 374, 384 R2; BMI bands (304–333) → `domainRecovery`, `success`, `warning`, `danger`.
- [ ] `profile_view/_target_cards.part.dart` (19–22): data, block K, R4 where used. `_body.part.dart:642`: `success`.
- [ ] `custom_foods_view.dart`, `custom_recipes_view.dart`: delete (53/37, 291/371) `danger`, foreground on it R2; macro icons blue → `macroProtein`, amber → `warning`, pink → `macroFatText`; recipe button (164–165) `primary` with `onPrimary`.
- [ ] `dream_physique_view/`: everything on photos and `onColor` (654–655) K; switch knob (`_parts` 277) R2.
- [ ] `widgets/greek_avatar_badge.dart`, `widgets/greek_avatar_picker_sheet.dart`: on the avatar's own colour, K. `widgets/sync_status_badge.dart`: `warning` / `danger`.
- [ ] Steps 1–5.

---

### Task 11: Verify, record, install, merge

**Files:** `docs/simplified-sage-plan-2026-12-20.md`, `DEBT.md`, `docs/ui-rework/ROADMAP.md`, `CONTEXT.md`

- [ ] **Step 1:** `dart analyze lib` and `dart analyze test` — 0 errors (the combined `flutter analyze` is killed for memory on this Mac). `flutter test > /tmp/s4-test.txt` — all pass (6372 and 9 skipped before this branch). `dart run tool/check_structure.dart` — 63. `git restore outputs/`.
- [ ] **Step 2:** Render Sleep, Log weight, Rambler, a workout, Nutrition and Profile in Sage day and night in a widget test or on a simulator, and look at them. Note that a test render is not the phone.
- [ ] **Step 3:** Docs: add "S4 as built"; shrink DEBT.md "Sage S4" to what is left (the `AppTheme.fontBody` / `fontDisplay` call sites); one line in the ui-rework Phase 9 notes listing the swept files; a CONTEXT.md entry covering S2, S3 and S4. Commit `docs: Simplified S4 as built`.
- [ ] **Step 4:** Release build with the three `--dart-define`s from `.vscode/launch.json`; install with `devicectl`. If the phone is unreachable, ask before an over-the-air link.
- [ ] **Step 5:** Merge into `master` in the clone, `git pull --ff-only <clone> master` in the SSD repo. No push to GitHub.
- [ ] **Step 6:** Give the founder a numbered phone checklist, one line per screen, day and night, plus Standard spot checks.
