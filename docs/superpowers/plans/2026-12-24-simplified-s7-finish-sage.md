# Simplified S7: finish Sage on every screen — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every screen reads as Sage: no Standard colours, no old fonts, nothing cut off or hard to read.

**Architecture:** No new components. Colours go through the existing `context.hxSwap` / `context.hxInk`, fonts through `context.hxLook`, layout fixes sit behind `context.hxLook.tintedCards`. The colour guard grows from a file list into a whole-`lib/` check.

**Tech Stack:** Flutter 3.44, Riverpod. No schema change, no new dependency, no Edge Function.

**Spec:** `docs/simplified-sage-plan-2026-12-20.md` (row S7) and the three "Sage" sections of `DEBT.md`.

## Checked on 2026-12-24, on master `c613a545`

**Part A: all three phone findings are still true** (rendered day and night at 390 px).

| Finding | What the render shows |
|---|---|
| Calories target | "1200 / 2200 …" |
| Mini Workouts rows | near-black on the orange tile at night; white by day |
| Labs card | half width cuts "Your data, yo…"; in the lowest stack the text is too small to read |

**Part B: hard-coded colours left**, counted with the colour test's own rule (lines):

| Area | Count | In DEBT.md |
|---|---|---|
| health | 35 | 35 |
| buddy | 28 | 28 |
| fasting | 24 | 24 |
| programs | 20 | 20 |
| workout report | 18 | 18 |
| rest of Home (edit mode) | 11 | 37 |
| recovery | 3 | 3 |
| workout scan | 2 | 2 |
| **steps** | 64 | not listed |
| **notification banners** | 47 | not listed |
| **supplements** (full screens) | 29 | not listed |
| **settings, labs detail, shell, admin, profile data, services, workouts data** | 36 | not listed |
| design system outside the palettes | 15 | not listed |

The bold rows are new to the list. They are in scope because the goal is every screen.

**Part C:** 18 call sites name `AppTheme.fontBody` / `fontDisplay`, and 6 onboarding lines name `'SpaceGrotesk'`.

## Still open from S6 (not built here)

- **Part D**, automatic night (tasks 17–18). Nothing in S7 waits for it. It is better built after S7, because it puts people in the night palette more often.
- **Part E**, independent review and docs (task 19). Nothing in S7 waits for it.
- **Phone check of S6 Part C.** Not done. A build of this branch contains Part C, so one phone pass covers both. Do it before S7 merges.

## Part D decisions: every other Sage item in DEBT.md

| Item | Decision | Why |
|---|---|---|
| Literal colours in unswept features | Fix (Part B) | The point of S7. |
| `fontBody` / `fontDisplay` call sites | Fix (Task 12) | Old fonts in Sage. |
| Preset chip in the duration sheet | Fix (Task 13) | 4.2:1 by day. |
| `domainFasting` / `domainRecovery` under 4.5 | Close | No longer true: 5.7:1 or better since the S4b palette. |
| Sage `secondary` 4.02:1 | Close | No longer true: 7.2:1. |
| `hx_sticky_dismissible` red with white | Fix (Task 11) | Standard red on a Sage screen. |
| `_DurationDialPainter.shouldRepaint` | Fix (Task 14) | Stale colours if light/dark changes while open. |
| Colour guard accepts any reason; one repaint test | Leave | The guard covers all of `lib/` after Task 11; judging reasons by test is not worth it. |
| Standard launcher overflows by 3 px | Leave | Standard must not change. |
| Standard number cards overflow at 2.0 text | Leave | Standard must not change. |
| Fasting card ignores the card shape | Leave | Same in Standard; a behaviour choice, not Sage. |
| Customize sheet is 698 lines | Leave | Already one of the 63 known violations. |
| Carbs bar about 2:1 | Fix (Task 13) | Hard to see. |
| "3/3 Done" 3.7:1 | Fix (Task 13) | Hard to read. |
| `dimTexts` measures against the card | Fix (Task 13) | It is why 3/3 slipped through. |
| Cycle title overflow from 1.15 text | Fix in Sage (Task 13) | A common text size. |
| Weekly report, steps chart, RPE signal speak under 2 weeks | Leave | Changes what the app claims, not how it looks; needs its own task. |
| Lift chart title overflows at 2.0 text | Leave | Same in Standard, extreme size only. |
| Calendar title cut at 390 px | Fix in Sage (Task 13) | Seen on a normal phone. |
| "See the numbers" cards keep 20 px corners | Fix in Sage (Task 14) | Three lines. |
| Insights notes vanish silently on a load error | Fix (Task 14) | Errors are never swallowed. |
| Bedtime bars go the same direction | Leave | Needs a new chart design; the labels say which. |
| Coach button faint on its tile | Fix (Task 13) | 1.2–1.7:1. |
| Old sentences word links as causes | Leave | Wording, not look; needs your words. |

## Global Constraints

- **Standard must not change.** Colours change only through `context.hxSwap(standard, sage)` or `context.hxInk(data)`, which return the Standard colour in Standard. Layout changes sit behind `context.hxLook.tintedCards`.
- Work in `~/AMSSolutions/Herculex-ios` on `feature/simplified-s7`. `flutter` and `dart` below mean `~/flutter-3.44/bin/…`. `dart analyze`, never `flutter analyze`.
- Baseline: 6,839 passed, 9 skipped; 63 structure violations; 3 analyzer warnings in tests. No file under 600 lines may cross it.
- After a test run `git restore outputs/`; never commit `pubspec.lock`. Format touched files only.
- Imports are `package:herculex/...`. `design_system/` and `core/` never import `features/`.
- Commits are conventional, with no `Co-Authored-By` line. No merge, push or deploy without the founder's OK.

**Colour rules for Part B** (every task uses this table):

| Standard literal | In Sage |
|---|---|
| success greens (`10B981`, `30D158`, `34C759`, `2ECC71`, `Colors.green`) | `hx.success` |
| warning (`F59E0B`, `FF9F0A`, orange, amber, yellow) | `hx.warning` |
| danger (`FF453A`, `EF4444`, `redAccent`, red) | `hx.danger` |
| a category colour (supplement purple, cyan, blue, pink, brand) | same hue; as text or icon `context.hxInk(c, on: …)` |
| white text or icon on an accent fill | `hx.onPrimary` |
| faint white grid lines and tracks | `hx.outlineVariant` / `hx.surfaceVariant` |
| scrim, shadow, camera overlay, QR backing, chart tooltip with its own text, identity colour (avatar, calendar, brand mark) | keep, mark `// fixed-colour: <reason>` |

Colours that mean different things (ok / warning / error, zones, phases) must still differ after the swap.

**The Standard check** used by Tasks 4–11: before editing, write `test/_standard_guard/<area>_test.dart` that pumps the task's widgets in Standard, light and dark, with `matchesGoldenFile`; run it with `--update-goldens`. After editing, run it without the flag: PASS means Standard is pixel-identical. The folder is never committed.

## Review Focus

1. Large numbers at 1.3 text size (10250 / 12000 kcal) → the whole target shows. (Task 1)
2. A long user-made name (mini workout, Labs finding) → wraps, never ends in "…" on the Labs card, never pushes a button off. (Tasks 2, 3)
3. A selected chip or day at night in Sage → its label reads; white on the bright night green is 1.6:1. (Tasks 6, 7, 13)
4. A QR code or camera screen → the QR stays on white, the scanner stays black in every design. (Task 5)
5. Ok, warning and error states side by side → still three different colours. (Tasks 9, 11)

## File Structure

| File | Responsibility |
|---|---|
| `test/features/dashboard/sage_phone_findings_test.dart` (new) | Part A |
| `test/design_system/sage_literal_colours_test.dart` | List grows per Part B task, then becomes a whole-`lib/` check |
| `test/design_system/sage_fonts_test.dart` (new) | No Standard font outside the theme |
| `test/design_system/sage_readability_test.dart` (new) | Part C contrast and overflow |
| `test/support/card_harness.dart` | `dimTexts` measures against the chip a text sits on |

---

## Part A — Seen on the phone

### Task 1: Calories target shows whole

**Files:**
- Modify: `lib/features/dashboard/presentation/widgets/macro_grid.dart`, `lib/design_system/components/hx_stat_tile.dart`
- Test: `test/features/dashboard/sage_phone_findings_test.dart` (new)

- [ ] **Step 1: Write the failing test.** Pump `LiveMacrosGrid` with 10250 of 12000 kcal through `pumpCard`, for widths 342 and 312, text scale 1.0 and 1.3, light and dark:

```dart
final p = t.renderObject<RenderParagraph>(find.text('/ 12000'));
expect(p.didExceedMaxLines, isFalse);
expect(t.takeException(), isNull);
// Standard, same input:
expect(find.text('/ 12000 kcal'), findsOneWidget);
```

- [ ] **Step 2: Run** `flutter test test/features/dashboard/sage_phone_findings_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.** In Sage the kcal tile's `secondaryValue` drops " kcal" (the label already says CALORIES). In `HxStatTile`, when `fill != null`, the value and target sit in one `FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft)` and the target has no ellipsis.
- [ ] **Step 4: Run** the file and `block_number_cards_test.dart`. Expected: PASS.
- [ ] **Step 5: Commit** `fix(sage): the calorie target is never cut off`

### Task 2: Mini Workouts rows sit light on the tile

**Files:**
- Modify: `lib/features/dashboard/presentation/widgets/mini_workouts_card.dart`
- Test: same new file

- [ ] **Step 1: Write the failing test.** Night, one open and one done routine: each row's fill has a higher luminance than the tile it used to be darker than, and is not `HxColors.surfaceContainerLowest`; every row text reaches 4.5:1 on its row. Day: the open row is still white.
- [ ] **Step 2: Run.** Expected: FAIL at night.
- [ ] **Step 3: Implement.** Sage night row and empty-state fill: `Color.alphaBlend(hx.onSurface.withValues(alpha: 0.10), HxBlocks.night.training)`; the done wash blends over that. Day and Standard unchanged.
- [ ] **Step 4: Run** the file and `block_training_cards_test.dart`. Expected: PASS.
- [ ] **Step 5: Commit** `fix(sage): mini workout rows read on their tile at night`

### Task 3: Labs card text is never cut

**Files:**
- Modify: `lib/features/labs/presentation/labs_view.dart` (`LabsEntryCard` only)
- Test: same new file

- [ ] **Step 1: Write the failing test.** Sage, at `halfCardWidth` (natural height and 184): no text in the card has `didExceedMaxLines`, and the footer is absent. At height 76: only "Herculex Labs" is shown, unscaled. With consent on and a 90-character finding title at half width: the whole title lays out. Standard at half width still shows description and footer.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** in the `tintedCards` branch only: under 110 px high, one row (mark, title, arrow); narrow (< 180 px), title and body with no `maxLines`, no footer; wide, as today.
- [ ] **Step 4: Run** the file, `block_other_cards_test.dart` and `test/features/labs`. Expected: PASS.
- [ ] **Step 5: Commit** `fix(sage): the Labs card shows its whole text`

---

## Part B — Standard colours in Sage

Tasks 4–11 share one shape:

- [ ] **Step 1:** Write and capture the Standard check for the task's widgets (Global Constraints). Expected: goldens written.
- [ ] **Step 2:** Add the task's files to `swept` in `sage_literal_colours_test.dart`; run it. Expected: FAIL, listing the lines.
- [ ] **Step 3:** Route each line by the colour rules table.
- [ ] **Step 4:** Run the guard, the Standard check and the area's existing tests. Expected: all PASS.
- [ ] **Step 5:** Render the widgets in Sage light and dark to PNGs in the scratch folder and look at them: nothing unreadable, nothing still Standard. Fix what shows.
- [ ] **Step 6:** Commit.

Paths are under `lib/features/`.

| Task | Files | Pumped widgets | Existing tests | Commit |
|---|---|---|---|---|
| **4** Health | `health/presentation/`: `health_integrations_view`, `health_platform_detail_view`, `cycle_tracking_view` | those three views | `test/features/health` | `feat(sage): health screens take the palette` |
| **5** Buddy | `buddy/presentation/`: `buddy_join_scanner_view`, `buddy_share_sheet`, `buddy_presence_bar`, `gym_buddy_hub_view` | share sheet, presence bar, hub | `test/features/buddy` | `feat(sage): gym buddy takes the palette` |
| **6** Fasting | `fasting/presentation/`: `end_fast_dialog`, `fasting_food_log_dialog`, `fasting_schedule_view`, and in `widgets/`: `active_fast_panel`, `fast_detail_bits`, `fasting_history`, `fasting_plan_picker_sheet`, `fasting_schedule_editor_sheet` | active panel, history, schedule view, plan picker | `test/features/fasting` | `feat(sage): fasting takes the palette` |
| **7** Programs, recovery, scan | the 11 programs files with hits (`sheets/`, `views/`, `widgets/`), `recovery/presentation/widgets/recovery_header_card`, `workout_scan/presentation/scan_photos_panel` | blocks, marketplace, rotation pools, day column, month calendar, session tile, recovery header | `test/features/programs`, `test/features/workout_scan` | `feat(sage): programs, recovery and scan take the palette` |
| **8** Workout report | `workout_report/presentation/`: `workout_report_card`, `workout_report_details`, `workout_effort_card` | those three | `test/features/workout_report` | `feat(sage): the workout report takes the palette` |
| **9** Steps | the 6 files under `steps/presentation/` | steps view (as in `steps_tracking_view_test`), manual entry sheet | `test/features/steps` | `feat(sage): steps takes the palette` |
| **10** Supplements | `supplements/presentation/`: `supplements_view`, `supplement_edit_sheet`, `supplement_picker_sheet`, `supplement_nutrients_sheet` | those four | `test/features/supplements` | `feat(sage): supplements takes the palette` |

### Task 11: Everything else, then check all of `lib/`

**Files:**
- Swap: `dashboard/presentation/dashboard_view.dart`, `dashboard/presentation/widgets/dashboard_draggable_tile.dart` (edit-mode badges), `shell/quick_add_menu.dart`, `settings/presentation/sheets/sync_detail_sheet.dart`, `admin/presentation/admin_dashboard_view.dart`, `labs/presentation/labs_view/_{experiments,finding,overview}.part.dart`, `lib/design_system/components/hx_sticky_dismissible.dart`
- Mark `fixed-colour` with its reason: notification banner model and style (PR identity colours; dark and light are the user's own choice), `profile/domain/greek_avatar.dart`, `appearance_toggles.dart` (style previews), `device_calendar_backend.dart`, `services/platform/widget_dashboard_sync.dart` (cycle phase), `glass_container.dart`, `hx_glass.dart`, `hx_nav_lens.dart`, `hx_doodle_colors.dart`
- Modify: `test/design_system/sage_literal_colours_test.dart`

- [ ] **Step 1: Capture** the Standard check: Home in edit mode, quick add menu open, sync detail sheet, Labs finding and experiments, a sticky dismissible mid-swipe.
- [ ] **Step 2: Replace** the `swept` list and its test with the whole-`lib/` check; run it. Expected: FAIL.

```dart
test('every screen file is clean', () {
  final dirty = <String>[
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File &&
          f.path.endsWith('.dart') &&
          !f.path.endsWith('.g.dart') &&
          !f.path.contains('design_system/tokens/') &&
          !f.path.endsWith('theme/app_theme.dart') &&
          unswept(f.readAsStringSync()).isNotEmpty)
        f.path,
  ];
  expect(dirty, isEmpty);
});
```

- [ ] **Step 3: Implement** by the colour rules table. `app_theme.dart` is excluded here and handled in Task 13.
- [ ] **Step 4: Run** the guard, the Standard check, `test/design_system`, `test/features/dashboard`, `test/features/labs`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sage): no Standard colour left on any screen`

---

## Part C — Fonts and readability

### Task 12: No old fonts in Sage

**Files:**
- Modify: `core/notifications/in_app_notification_overlay/_banner_metrics.part.dart`; `features/workouts/presentation/views/workout_finish_view/_share.part.dart`, `widgets/exercise_detail_chrome.dart`, `widgets/exercise_progress_chart.dart`; `features/profile/presentation/dream_physique_view/_{parts,analyzing,results}.part.dart`; `features/labs/presentation/labs_view/_kit.part.dart`; `features/physique/presentation/widgets/physique_design_kit.dart`; `features/onboarding/presentation/widgets/onboarding_{summary_step,welcome_page,controls,intro_page}.dart`
- Test: `test/design_system/sage_fonts_test.dart` (new)

- [ ] **Step 1: Write the failing test:** no file in `lib/` other than `app_theme.dart` and `hx_look.dart` matches `AppTheme\.font(Body|Display)|'(SpaceGrotesk|Manrope)'`.
- [ ] **Step 2: Run.** Expected: FAIL with the files above.
- [ ] **Step 3: Implement** with `context.hxLook.fontBody` / `fontDisplay`. Top-level style helpers gain a `BuildContext` first parameter. Standard's values are the same two fonts, so it cannot change.
- [ ] **Step 4: Run** the test and `test/features/{workouts,profile,labs,onboarding,physique}`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sage): Outfit and Inter everywhere`

### Task 13: Text and bars that are hard to read

**Files:**
- Modify: `macro_grid.dart`, `mini_workouts_card.dart`, `duration_wheel_sheet.dart`, `app_theme.dart`, `coach_action_button.dart`, `brief_action_button.dart`, `cycle_focus_card.dart`, `workout_calendar_card.dart`, `test/support/card_harness.dart`
- Test: `test/design_system/sage_readability_test.dart` (new)

**Interfaces:**
- Produces: `dimTexts(...)` keeps its signature; each text is measured against the nearest decorated box above it inside `scope`, blended over `paper`.

- [ ] **Step 1: Write the failing tests**, Sage light and dark:

```dart
// carbs bar on the food tile
expect(contrastOf(carbsBarColor, blocks.food), greaterThanOrEqualTo(3));
// mini workouts 3/3: chip-aware
expect(dimTexts(t, find.byType(MiniWorkoutsCard), blocks.training), isEmpty);
// selected preset chip
expect(selectedLabel.color, hx.onSurface);
// switch thumb
expect(sageTheme.switchTheme.thumbColor!.resolve({WidgetState.selected}), hx.onPrimary);
expect(standardTheme.switchTheme.thumbColor!.resolve({WidgetState.selected}), Colors.white);
// coach button against its tile
expect(contrastOf(buttonFill, tile), greaterThanOrEqualTo(3));
// cycle card, half width, text scale 1.15 and 1.3
expect(t.takeException(), isNull);
// calendar card, width 342
expect(t.renderObject<RenderParagraph>(find.text('Workout Calendar')).didExceedMaxLines, isFalse);
```

- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement**, Sage only: carbs accent `hx.warning` (same as today at night); "Done" count in `hx.onSurface`, chip keeps its green; preset label `hx.onSurface`; selected switch thumb `onPrimary`; coach and brief buttons `FilledButton` instead of tonal; cycle title `Flexible`; calendar title may take two lines.
- [ ] **Step 4: Run** the test, `test/features/dashboard`, `test/features/coach`, `test/design_system`. Expected: PASS.
- [ ] **Step 5: Commit** `fix(sage): text and bars that were hard to read`

---

## Part D — Leftovers

### Task 14: Three small fixes

**Files:**
- Modify: `features/workouts/presentation/sheets/duration_wheel_sheet/_dial_painter.part.dart`, `features/analytics/presentation/views/insights_trends_view/_training_cards.part.dart`, `features/analytics/application/insight_notes_providers.dart`
- Test: `test/features/analytics/insight_notes_failure_test.dart` (new), `sage_readability_test.dart`

- [ ] **Step 1: Write the failing tests:** with `personalPatternsProvider` throwing, `insightNotesProvider` still completes and `ErrorLog.instance.length` grows by one; the "See the numbers" cards use `HxLook.cardRadius` in Sage and 20 in Standard.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** Catch the patterns future, `ErrorLog.instance.record(error, source: 'insightNotes', stack: stack)`, compose with no patterns. `shouldRepaint` also compares `ring`, `glow`, `knobBorder` (no new test: private painter).
- [ ] **Step 4: Run** both and `test/features/analytics`. Expected: PASS.
- [ ] **Step 5: Commit** `fix(sage): leftovers from S4 and S5`

---

## Close

### Task 15: Whole-branch check

- [ ] **Step 1:** `flutter test > "$SCRATCH/s7.txt" 2>&1; echo $?` → 0 failures, at least 6,839 passed, 9 skipped. `git restore outputs/`.
- [ ] **Step 2:** `dart analyze lib test tool scripts docs` → 0 errors, the 3 known warnings. `dart run tool/check_structure.dart` → no more than 63.
- [ ] **Step 3:** Delete `test/_standard_guard/`. Update `DEBT.md` (remove fixed and closed items, keep the "Leave" rows with their reason, date it). Add "S7 as built" to the spec. Commit `docs: S7 built`.
- [ ] **Step 4:** Fresh whole-branch review with the Review Focus above.
- [ ] **Step 5:** Ask the founder before merge, push or a phone install. **Phone pass:** Home tiles day and night; Labs card half width; each swept screen once; a fast; one workout report; onboarding fonts; and S6 Part C (open and fold Sleep, tick a set, one PR, 4-7-8, Drawings switch, Calm motion).
