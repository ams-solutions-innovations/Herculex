# Simplified S5 (phone-check fixes and Insights) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Order: A, B, C, D.

**Goal:** Fix what the founder saw on the phone after S4b (Home leftovers, drawings at night, the look of Sleep), then make Sage Insights say what affects what and how sure it is.

**Architecture:** A–C are look-only and Sage-only: two new tokens (inner track, sleep plate), one tint wrapper that the existing sleep cards inherit, and two ink keys plus blob ids in the drawings. D adds a pure domain layer that turns trends, sleep patterns and a sleep-vs-lifting comparison into one `InsightNote` shape, drawn by one card and one sheet behind `HxLook.insightNotes`.

**Tech Stack:** Flutter 3.44, Riverpod, go_router, flutter_svg 2.5.1, drift (schema 58, unchanged). No new dependency, no native change.

**Spec:** `docs/simplified-sage-plan-2026-12-20.md` (S5 row, D1, D5–D8, "S4b as built"); canvas boards `SageNightFigures` (option B), `SageSleepBlocks`, `SageGuide`, `SageMotion`; `docs/sleep-insights-plan-2026-12-14.md`. Executors read the spec.

**Depends on:** S4b, built and seen on the founder's phone (2026-12-23). **Part C waits for the founder's OK on `SageSleepBlocks`.**

## Founder decisions (2026-12-23, phone check of S4b)

1. Drawings at night: **option B**. Same character day and night; day drawings do not change.
2. Sleep: only the look is ugly. Same cards, order and flows. This relaxes D1 for Sleep's look only.
3. Home: every fix in part A, plus a green Calories Remaining card.
4. Seen and not picked (in `DEBT.md`): the Calories tile cuts off "1200 / 2200 …", dark rows inside Mini Workouts, cut-off Labs card text.

## Founder decisions (2026-12-23, Insights)

1. Insights screens: **keep them, add to them.** Same order; trend rows become cards with a confidence label and "What does this mean?"; pattern cards go above them.
2. Cards: trends, sleep patterns **and sleep vs lifting**.
3. Older claims: **fix in Sage only.** Nothing under 2 weeks, "early pattern" from 2 to 6, plain after 6.
4. Today's story stays as it is. Story bubbles, the "What moved you" feed and a new full-screen daily story are not built.

## Engineering decisions made in this plan

A–C:

- Inner tracks and outline-button borders on tinted tiles are one token, `context.hxTrack` (ink at 12%).
- Coach line takes the area of its subject (labs → sand). With nothing to say, the Insights entry card is sand, on Home and in Labs.
- Training coaching is tinted on Home only, not on the workout finish screen.
- Drawings: **coffee mug handle, bulb base and battery cap keep the line ink.** They sit on the blob, not on a light fill, so dark they reach about 2.5:1. The board draws the first two dark.
- Hair gets no new rim: the drawings give hair no stroke, and the board renders it the same.
- Sleep: the week strip keeps its goal dots (the board omits them) and still slides inside the block on a day change. The training meter card gets the `squatDay` drawing the board shows. Sheets opened from Sleep and the reconnect-Health card are not restyled.
- Buttons written as text inside a tinted sleep tile are ink, not green (green is 4.47:1 on the day purple).

D:

- Confidence span = calendar days from the first to the last observation used. Under 14 hidden, 14–41 early, 42+ solid.
- A sleep pattern the engine marks `emerging` stays "early" however long it runs ("held up").
- A trend's confidence looks at the last 91 days of that measure, not the 4-week window it is drawn on, and needs entries in 4 different weeks to be solid.
- Sleep vs lifting uses the most trained lift's best estimated 1RM per day, with the lift's own straight-line progress taken out first, so getting stronger over the same weeks is not read as a sleep effect.
- Pattern cards are tinted by area; trend cards stay white, because their green and red words need a plain ground.

## Global Constraints

- "Standard design must look and behave as before."
- "No drift schema change, no new dependency and no native change without asking me."
- "Every number shown must come from real data. No estimate below the D7 threshold."
- "New and changed screens use palette colours and join the literal-colour guard (`test/design_system/sage_literal_colours_test.dart`)."
- Components read `context.hxLook` / `context.hxBlock` / `context.hxTrack`, never `HxDesign`.
- D6 copy: one sentence, one number, one action. A link is never written as a cause ("Deep sleep was 18 min shorter on drink nights", never "Alcohol ruins your sleep").
- D8: motion belongs to S6. Reduced motion → fades only.
- AI never writes the DB and writes none of these sentences; all copy is deterministic.
- Files under 600 lines. `dashboard_view.dart` may only shrink. Tasks are test-first, one commit each.
- Work in `~/AMSSolutions/Herculex-ios` on `feature/simplified-s5`. Use `~/flutter-3.44/bin/flutter`, and `~/flutter-3.44/bin/dart analyze <path>` one path at a time. Format only touched files.
- **Never commit `outputs/`** (`git restore outputs/` after tests) or a `pubspec.lock` downgrade.
- Every changed screen is rendered day and night and looked at: unreadable or shrunken text counts as a failure, not only overflow.
- Do not merge, push or send a build without asking.

Paths below are under `lib/features/` unless they start with `lib/`, `test/` or `assets/`.

## Review Focus

- A button whose own fill equals the tile under it (the mint tonal button on the food tile) disappears. It must stand out on every area tile, day and night. (A4)
- Coloured text on a tile of the same hue on the Sleep page stays at 4.5:1. (C4)
- 360 px phone at text scale 2.0: greeting card and sleep ring neither overflow nor push text outside the ring. (A3, C3)
- A night with no record, or no stages: still tinted, no empty chart plate. (C1, C4)
- Switching Sage → Standard leaves no tint, plate, new layout or changed track behind. (every A and C task)

---

## Part A — Home (Sage only)

### Task A1: One track for tinted tiles

**Files:**
- Modify: `lib/design_system/tokens/hx_blocks.dart`
- Modify: `lib/design_system/components/hx_stat_tile.dart`, `dashboard/presentation/widgets/{block_figure,fasting_timer_card,smart_workout_launcher_card,quick_scan_card}.dart`, `supplements/presentation/supplement_tracker_widget.dart`
- Test: `test/design_system/hx_blocks_test.dart`, `test/features/dashboard/block_tracks_test.dart`

**Interfaces:**
- Produces:
  - `Color? get hxTrack` on `HxBlockContext`: `hx.onSurface.withValues(alpha: 0.12)` when `hxLook.tintedCards`, else null.
  - `HxBlocks.plate` (day `0xFFFFFFFF`, night `0xFF140F2E`) and `Color? get hxPlate` (null in Standard). Used by C3 and C4.

- [ ] **Step 1: Failing tests:** Standard `hxTrack` and `hxPlate` are null; Sage values as above; with `pumpCard`, the macro tile bar, supplements bar and fasting ring backgrounds equal `hxTrack` in Sage and their current colours in Standard; the "View" and "Search" button borders resolve to `hxTrack` in Sage.
- [ ] **Step 2-4:** FAIL, implement (each call site: `context.hxTrack ?? <today's colour>`; `HxStatTile` only when `fill != null`; `BlockFigure` uses the token), PASS.
- [ ] **Step 5: Commit** `fix(dashboard): tracks and outlines show on tinted tiles`

### Task A2: Green Calories Remaining

**Files:**
- Modify: `dashboard/presentation/widgets/remaining_calories_card.dart`
- Test: `test/features/dashboard/block_food_cards_test.dart`

- [ ] **Step 1: Failing tests:** Sage day and night, half and full width, with and without a goal: the card wears `HxBlock.food`; `dimTexts` on the food fill is empty, also when over budget; bar track is `hxTrack`; Standard unchanged; the workout calendar card still has `surfaceContainerLowest`.
- [ ] **Step 2-4:** FAIL, implement (`block: HxBlock.food` on all four `dashboardCard` paths; `trackColor` = `context.hxTrack ?? today's`), PASS. Replace the old "stays a white card" expectation.
- [ ] **Step 5: Commit** `feat(dashboard): calories remaining on the food tile`

### Task A3: No empty space under the greeting figure

**Files:**
- Modify: `dashboard/presentation/widgets/home_greeting_card.dart`
- Test: `test/features/dashboard/home_greeting_card_test.dart`

Layout: a row of figure and (kicker, headline, sentence), centred against each other; below it, full width, the chip and button. Same semantics label.

- [ ] **Step 1: Failing tests:** `'the button row starts under the figure'` (left edge of the chip, or of the button without a chip, equals the figure's left edge); 360 px at text scale 2.0 → no exception.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `fix(dashboard): greeting card uses its full width`

### Task A4: Flat tiles above the grid

**Files:**
- Create: `lib/design_system/components/hx_tint.dart` (export from `components.dart`)
- Modify: `lib/design_system/components/{glass_container,hx_glass}.dart`
- Modify: `weekly_report/presentation/widgets/weekly_report_ready_card.dart`, `workout_import/presentation/missed_workout_card.dart`, `training_coaching/presentation/widgets/training_coaching_panel.dart`, `coach/presentation/widgets/{coach_line_card,coach_look}.dart`, `analytics/presentation/widgets/insights_entry_card.dart`, `sleep/presentation/widgets/sleep_check_in_card.dart`
- Modify: `test/design_system/sage_literal_colours_test.dart` (add the seven files above and `hx_tint.dart`)
- Test: `test/design_system/hx_tint_test.dart`, `test/features/dashboard/home_banner_cards_test.dart`

**Interfaces:**
- Produces:
  - `HxTint({Key? key, required HxBlock block, required Widget child})` with `static Color? fillOf(BuildContext context)`: the nearest tile colour, null outside one and in Standard. Inside a coloured tile, text and outlined buttons are ink, outlined borders `hxTrack`.
  - `GlassContainer` with no explicit `color` takes `HxTint.fillOf`, and passes `HxGlass(flat: true)` (no shadow).
  - `HxBlock coachBlock(CoachDomain domain)` in `coach_look.dart`: sleep→sleep, food→food, training→training, body→body, labs→sand.

| Card | Tile |
|---|---|
| weekly report, sleep check-in ("How did you sleep?" and "Your answer") | sand |
| missed workout, training coaching (only when `sessionId == null`) | training |
| coach line | `coachBlock(item.domain)`; its label through `hxInk(color, on: tile)`; its tonal button filled `surfaceContainer` with ink text |
| Insights entry card | sand |

`HxCard` callers pass `fill:` and drop `accent:` when the tile is non-null, so Standard keeps its gradient; the coaching card passes `Card(color:)`.

- [ ] **Step 1: Failing tests:** `HxTint` fill and null cases; a `GlassContainer` inside it has the tile colour and no shadow; each card in the table wears its tile (`wears`) in Sage day and night and has its current gradient in Standard; `'the coach button is not the tile colour'` for all five domains; `dimTexts` empty on each.
- [ ] **Step 2-4:** FAIL, implement, PASS, plus `test/features/{weekly_report,workout_import,coach,training_coaching}` and the sleep check-in tests.
- [ ] **Step 5: Commit** `feat(dashboard): flat tiles above the grid`

---

## Part B — Drawings at night (Sage only, option B)

### Task B1: Two inks and named blobs

**Files:**
- Modify: `assets/doodles/*.svg`, `lib/design_system/components/hx_doodle/hx_doodle_colors.dart`
- Test: `test/design_system/{hx_doodle_assets_test,hx_doodle_colors_test}.dart`

**Interfaces:**
- Produces:
  - Authored key `#1C2B21` = detail ink, in `HxDoodleColors.dayKeys`; maps to `onSurface` in this task.
  - `id="blob"` on each drawing's blob path and on the `wake_up` sun disc.

Detail ink (`#1C2B21`): eye dots; face strokes (`stroke-width="1.8"`) and the `what_does_this_mean` round mouth; hair, bun and trouser **fills** (a stroke on them stays `#1C2B22`); coffee arm; meals inner ring, and the outlines of the food circle and triangle; water liquid outline; `what_does_this_mean` arm; `rough_night` robe folds. Breathe arms split where they cross the shirt: `M51 64 L40 82 L46 84` + detail `M46 84 L50 86`, and `M69 64 L80 82 L74 84` + detail `M74 84 L70 86`.

Stays `#1C2B22`: every outline, the coffee mug handle, the bulb base, the battery cap.

- [ ] **Step 1: Before editing,** render all 11 drawings with the day mapper to PNGs in the scratch folder (a throwaway test, not committed).
- [ ] **Step 2: Failing tests** over the asset files: exactly one `id="blob"` per drawing, two in `wake_up`; every `stroke-width="1.8"` element and every `r=".9"` dot uses `#1C2B21`; `fill="#1C2B22"` appears only on the battery cap; the two breathe segments exist. Mapper: day `1C2B21` equals day `1C2B22`.
- [ ] **Step 3: Implement,** then render again and compare with Step 1: the images match apart from anti-aliasing at the two split points.
- [ ] **Step 4:** PASS, plus `hx_doodle_test.dart`. **Step 5: Commit** `refactor(design): drawings have a detail ink and named blobs`

### Task B2: Night colours

**Files:**
- Modify: `lib/design_system/components/hx_doodle/hx_doodle_colors.dart`
- Test: `test/design_system/{hx_doodle_colors_test,hx_doodle_test}.dart`

**Interfaces:**
- Produces: at night, paper `0xFFF4F0E6`, detail `0xFF101A14`, every spot colour its **day** value, and `substitute` returns `Color(0x26FFFFFF)` when `id == 'blob'`. Line ink, clay and forest keep following the palette. `==` covers the blob rule.

Checked in the library source: `vector_graphics_compiler` 1.3.4 passes the element's own `id` to the mapper (`parser.dart:1367`) and turns a returned alpha into fill opacity (`parser.dart:1557`).

- [ ] **Step 1: Failing tests:**
  - night, id `blob` → `0x26FFFFFF`; the same `#CFE3C8` without an id → `0xFF9BE3AE`
  - night 3:1: detail on every `fillKeys` fill; line ink on the white-15% blob composited over each night tile and over `surfaceContainer`
  - `'face features read against the face'`: detail on paper, day and night, 3:1
  - pixel test: `HxDoodle(HxDoodleId.wakeUp)` over `#33246E` at night, pixel (92, 80) of 120 equals that tile with 15% white, ±2 per channel
  - a drawing with `onBrightFill` still uses the day mapper
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(design): same character day and night`

---

## Part C — Sleep & Recovery (Sage only, board `SageSleepBlocks`)

### Task C1: Sleep cards on their tiles

**Files:**
- Create: `sleep/presentation/widgets/sleep_card_block.dart`
- Modify: `sleep/presentation/views/sleep_tracking_view.dart` and its `_last_night_cards`, `_affects_cards` parts as needed
- Modify: `sleep/presentation/widgets/{sleep_summary_card,sleep_training_meter_card,sleep_debt_card,sleep_vitals_card,sleep_wake_pattern_card,sleep_check_in_result,sleep_tonight_outlook_card}.dart`
- Modify: `test/support/sleep_page_harness.dart` (`ThemeData? theme`, `Size size`), `test/design_system/sage_literal_colours_test.dart` (every file of the view and `sleep/presentation/widgets/`)
- Test: `test/features/sleep/sleep_sage_page_test.dart`

**Interfaces:**
- Consumes: `HxTint`, `hxTrack`.
- Produces: `HxBlock sleepCardBlock(SleepCard card)`: hrv, heartRate, vitals, hrvTrend → body; training, lifting → training; all others → sleep. The view wraps every card in `HxTint` with the card's own key; `_NoNight` and the wake-alarm card are sleep.

In Sage only: the summary card sits in one tile (padding 18); the training meter's active step is ink, the others `hxTrack`, with `HxDoodle(squatDay, size: 52)` as the title's trailing; other grey tracks use `hxTrack`. Stage colours unchanged.

- [ ] **Step 1: Failing tests:** `sleepCardBlock` for all 21 cards; Sage page: summary and timeline tiles purple, HRV blue, training orange, `_NoNight` purple; no card moves (the order of `SleepSectionTitle` texts is the same in Sage and Standard); Standard has no tile colour.
- [ ] **Step 2-4:** FAIL, implement, PASS, plus `test/features/sleep`.
- [ ] **Step 5: Commit** `feat(sleep): sage cards as colour blocks`

### Task C2: Date bar and week strip in one block

**Files:**
- Modify: `sleep/presentation/views/sleep_tracking_view.dart`, `_chrome.part.dart`, `sleep/presentation/widgets/sleep_week_strip.dart`
- Test: `test/features/sleep/sleep_sage_page_test.dart`

One block in Sage: `surfaceContainerLowest` by day, `surfaceVariant` by night, radius `hxLook.cardRadius`, padding 12, date bar over strip, with no border of their own. The strip still slides inside the block (clipped). Selected day: the sleep tile, radius 16, no border.

- [ ] **Step 1: Failing tests:** one block holds both the date header and `sleep-week-strip`; selected day has the purple fill; arrows, calendar tap, swipe and day tap still work (existing tests); 360 px → no exception; Standard keeps two separate pieces.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(sleep): date and week in one block`

### Task C3: The ring on its plate

**Files:**
- Modify: `sleep/presentation/widgets/{sleep_ring,sleep_summary_card}.dart`
- Test: `test/features/sleep/sleep_ring_plate_test.dart`

**Interfaces:**
- Produces: `SleepRing(..., Color? plate)` and `SleepRingPainter(..., Color? plate)`: the plate fills the square's circle and the ring is drawn `SleepRingPainter.plateRim = 9` inside it; `shouldRepaint` covers it.

In Sage: `plate: context.hxPlate`, track `hxTrack`, `HxDoodle(HxDoodleId.sleep, size: 72)` (40 above text scale 1.3) instead of the moon icon, score pill filled `hxTrack`.

- [ ] **Step 1: Failing tests:** painter radius with and without plate; repaint on plate change; Sage summary shows the drawing and no `Icons.bedtime_rounded`, Standard the reverse; at 360 px, scale 1.0, the middle column is at full size inside the inner circle; at 2.0 → no exception.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(sleep): ring on its own plate with the sleeping figure`

### Task C4: Chart plates, and look at the whole page

**Files:**
- Modify: `lib/design_system/components/hx_tint.dart` (add `HxPlate`), `sleep/presentation/widgets/{sleep_timeline_card,sleep_bedtime_chart}.dart`
- Test: `test/features/sleep/sleep_sage_page_test.dart`

**Interfaces:**
- Produces: `HxPlate({required Widget child})`: `hxPlate` fill, radius 18, padding 12; the child alone in Standard.

- [ ] **Step 1: Failing tests:** both charts (lanes or bars with their axis labels) are inside a plate in Sage, none in Standard; an empty week shows its sentence with no plate; scrubbing the timeline still reads the right stage; `dimTexts` empty on every tile, day and night, with a staged night and a full report.
- [ ] **Step 2-4:** FAIL, implement, PASS.
- [ ] **Step 5: Render** Home and the whole Sleep page, Sage day and night, with Outfit, Inter, Manrope, SpaceGrotesk and MaterialIcons loaded and an overridden database. Compare with the boards; fix what is unreadable, shrunken or off.
- [ ] **Step 6: Commit** `feat(sleep): charts on inset plates`

---

## Part D — Insights

## What already exists (do not rebuild)

| Piece | Where |
|---|---|
| Insights page: hero, Today's call, outlook, wins, trend rows, "See the numbers" | `analytics/presentation/views/insights_view.dart` |
| Four-card Today's story | `views/insights_story_view.dart` |
| All charts, trend detail with forecast and "What this means" copy | `views/insights_trends_view.dart`, `widgets/trend_detail.dart`, `domain/daily_brief/brief_trend_text.dart` |
| Trend reading (needs 14 days; forecast needs 21) | `domain/daily_brief/brief_trends.dart` |
| Your own sleep patterns (≥4 nights with, ≥8 without) | `sleep/domain/intelligence/personal_patterns.dart`, `sleep_patterns_card.dart` |
| Thinker drawing (night colours from B) | `HxDoodleId.whatDoesThisMean` |
| Bottom sheet shell | `design_system/components/hx_sheet.dart` |

Missing: a shared confidence level, the "What does this mean?" sheet, pattern cards on Insights, the sleep-vs-lifting comparison, and the D7 floor on older claims (sleep vs RPE, HR vs tonnage and the sleep/lifting chart speak from 3 sessions today).

Review focus for this part:

- One old entry plus a burst of recent ones must not read as "solid".
- A lift that rose over the same weeks the sleep improved must give no sleep-vs-lifting card.
- With nothing to show there is no "Patterns" heading over an empty space.
- A user on pounds sees the lift difference in pounds.
- Text scale 2.0 on a 360 px phone: the cards and the sheet scroll, nothing overflows.

---

### Task D1: Confidence and the look flag

**Files:**
- Create: `lib/features/analytics/domain/insights/confidence.dart`
- Modify: `lib/design_system/tokens/hx_look.dart`
- Test: `test/features/analytics/insights/confidence_test.dart`, `test/design_system/hx_look_test.dart`

**Interfaces:**
- Produces:
  - `enum Confidence { hidden, early, solid }`
  - `const earlyPatternDays = 14; const solidPatternDays = 42;`
  - `Confidence confidenceForSpan(DateTime first, DateTime last)`
  - `HxLook.insightNotes` (bool; standard false, sage true)

- [ ] **Step 1: Failing tests:** 13 days → `hidden`; 14 → `early`; 41 → `early`; 42 → `solid`; a span across the October clock change counts calendar days (use `calendarDaysUntil`); `HxLook.standard.insightNotes` false, `sage` true.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): one confidence level for every claim`

### Task D2: Sleep patterns know how long they have run

**Files:**
- Modify: `sleep/domain/intelligence/personal_patterns.dart`, `sleep/application/sleep_intelligence_providers.dart`, `sleep/presentation/widgets/sleep_patterns_card.dart`, `analytics/domain/insights/confidence.dart`
- Test: `test/features/sleep/intelligence/personal_patterns_test.dart`, `test/features/sleep/sleep_sections_test.dart`, `test/features/sleep/sleep_pattern_confidence_test.dart`

**Interfaces:**
- Produces:
  - `PersonalPattern.firstNightIso`, `.lastNightIso` (`String?`, optional named parameters so existing fixtures still compile): first and last night of the observations compared for that outcome.
  - `Confidence patternConfidence(PersonalPattern p)`: null dates → `hidden`; else the span rule; `emerging` caps at `early`.
  - `personalPatternsProvider`: when `appDesignProvider.isSimplified`, drops `hidden` ones. Watch the design before the first `await`.

- [ ] **Step 1: Failing tests:** engine output carries the right first/last night; `'an emerging pattern stays early after ten weeks'`; provider keeps a 12-day pattern in Standard and drops it in Sage; card badge reads `Early pattern` / `Solid` in Sage and `Early sign` / `Clear pattern` in Standard.
- [ ] **Step 2-4:** FAIL, implement, PASS (give the Sage card fixtures dates).
- [ ] **Step 5: Commit** `feat(sleep): sage patterns follow the two-week floor`

### Task D3: The note shape, for trends and patterns

**Files:**
- Create: `lib/features/analytics/domain/insights/insight_note.dart`
- Test: `test/features/analytics/insights/insight_note_test.dart`

**Interfaces:**
- Consumes: `Confidence`, `patternConfidence`, `TrendRead`, `trendMeaning`, `PersonalPattern`.
- Produces:

```dart
enum InsightArea { sleep, training, food, body }
typedef InsightRow = ({String label, String value});
typedef InsightBar = ({String label, double value, String text});

class InsightNote {
  const InsightNote({required this.id, required this.area, required this.title,
    required this.sentence, required this.confidence, required this.evidence,
    required this.rows, this.bars = const [], this.trendKey});
  final String id, title, sentence, evidence;
  final InsightArea area;
  final Confidence confidence;
  final List<InsightRow> rows;
  final List<InsightBar> bars;
  final String? trendKey;
  String? get badge;   // 'Early pattern' when early, else null
  String get howSure;  // 'How sure: early pattern · $evidence' / 'How sure: solid · $evidence'
}

InsightNote? patternNote(PersonalPattern p);           // null when hidden
InsightNote trendNote(TrendRead read, DateTime now);
```

Exact copy for patterns: title `'${exposure.label} → ${outcome.label}'`; sentence `'Your {outcome.label} was {n} {unit} {word} on nights after {exposure.phrase}.'` where word is shorter/longer for totalSleep, deep and rem, longer/shorter for awake, later/earlier for bedtime, higher/lower for sleepingHr and hrv. Rows and bars: `After {phrase}` and `Other nights`. Evidence `'{W} weeks, {nWith} nights after {phrase}'` (`1 week` singular). Area: `sleep`.

Trend notes: title `source.label`; sentence `trendMeaning(read)`; rows `Now`, `Change over {range.label}`, `Per week` using the source's own formatters; evidence `'{W} weeks, {n} entries'` over the source's points in the last 91 days; `solid` only if those points also fall in at least 4 different 7-day buckets; `trendKey: source.key`; area weight/restingHr → body, lift → training, sleep → sleep, protein → food.

- [ ] **Step 1: Failing tests:**
  - deep sleep, alcohol, delta −18, 4 with, 21-day span → sentence `'Your deep sleep was 18 min shorter on nights after alcohol.'`, howSure `'How sure: early pattern · 3 weeks, 4 nights after alcohol'`, badge `'Early pattern'`
  - 12-day span → `patternNote` is null
  - `'one old weigh-in and a recent burst is not solid'` (points at 80 days ago and 14, 10, 6, 1 days ago) → `early`
  - eight weekly weigh-ins → `solid`, `badge` null
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): notes for trends and sleep patterns`

### Task D4: Sleep vs lifting

**Files:**
- Create: `lib/features/analytics/domain/insights/sleep_lift_link.dart`
- Test: `test/features/analytics/insights/sleep_lift_link_test.dart`

**Interfaces:**
- Consumes: `BriefLift`, `DayValue`, `BriefWeightUnit`, `InsightNote`, `median` from `sleep/domain/intelligence/robust_stats.dart`.
- Produces:

```dart
class SleepLiftLink {
  final int exerciseId; final String lift;
  final double deltaKg, longKg, shortKg;   // medians of the detrended values
  final int nLong, nShort;
  final DateTime first, last;
}
SleepLiftLink? findSleepLiftLink({required List<BriefLift> lifts,
    required List<DayValue> nights, required DateTime now});
InsightNote liftNote(SleepLiftLink link, BriefWeightUnit unit);
```

The rule, which the signature does not determine:

1. Lift = `lifts.first` (most trained). No other lift is tried.
2. Days in the last 120 that have both a lift value and a night of the same date (the night that ended that morning).
3. Fit a least-squares line `value = a + b·day` over those days; keep the residuals.
4. Long night = `hours >= 7`. Need ≥4 long and ≥4 short, and first-to-last ≥14 days.
5. `deltaKg = median(long residuals) − median(short residuals)`; need `|deltaKg| >= 2.5`, and ≥60 % of long-night residuals on that side of the short median.
6. `solid` needs 42+ days and ≥6 of each; else `early`.

Note copy: title `'Sleep → {lift}'`; sentence `'After 7h or more of sleep, your {lift} estimated max was {x} {unit} {higher|lower} than after shorter nights.'` with `x` to one decimal in the user's unit; rows `After 7h or more` / `After less` as `'+2.5 kg vs your trend'`; evidence `'{W} weeks, {nLong} long and {nShort} short nights'`; area `training`; no bars.

- [ ] **Step 1: Failing tests:** 16 sessions 3 days apart, odd ones after 6 h at 100 kg, even ones after 8 h at 105 kg → delta `closeTo(5, 0.5)`, `solid`; `'progress alone is not a sleep link'` (value rises 1 kg a session, long nights all in the second half) → null; 3 short nights → null; 13-day span → null; pounds unit → sentence contains `lb`.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): compare lifting after long and short nights`

### Task D5: One provider for the page

**Files:**
- Create: `lib/features/analytics/application/insight_notes_providers.dart`
- Modify: `lib/features/analytics/domain/insights/insight_note.dart`
- Test: `test/features/analytics/insights/insight_notes_test.dart`

**Interfaces:**
- Produces:
  - `typedef InsightNotes = ({List<InsightNote> patterns, Map<String, InsightNote> trends});`
  - `InsightNotes composeInsightNotes({required DailyBriefInputs inputs, required List<TrendRead> trends, required List<PersonalPattern> patterns})`
  - `final insightNotesProvider = FutureProvider.autoDispose<InsightNotes>` over `dailyBriefInputsProvider`, `dailyBriefProvider`, `personalPatternsProvider`

`patterns`: the lift note first when there is one, then sleep notes with solid before early, then by `effectMads.abs()`; **at most 3**. `trends` is keyed by `trendKey`.

- [ ] **Step 1: Failing tests:** order and cap with 1 lift + 4 patterns; no data → both empty.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): compose the page's notes`

### Task D6: The card and the sheet

**Files:**
- Create: `lib/features/analytics/presentation/widgets/insight_note_card.dart`
- Create: `lib/features/analytics/presentation/widgets/insight_explain_sheet.dart`
- Test: `test/features/analytics/insight_widgets_test.dart`

**Interfaces:**
- Consumes: `InsightNote`, `context.hxBlock`, `HxSheet`, `HxDoodle`.
- Produces:
  - `InsightNoteCard({required InsightNote note})` — tinted by area with `HxTint` (`sleep`, `training`, `food`, `body`; bar tracks `hxTrack`), title, sentence, the two bars when present, badge when early, a `What does this mean?` text button.
  - `Future<void> showInsightExplain(BuildContext context, InsightNote note, {VoidCallback? onOpenChart})`

Sheet, top to bottom: title `What does this mean?`; `HxDoodle(HxDoodleId.whatDoesThisMean, size: 120)`; the sentence; the rows; `howSure` with a three-dot meter (early 2 filled, solid 3); `A link in your own data, not proof of cause.`; `Open chart` when `onOpenChart` is given. No animation beyond the sheet's own.

- [ ] **Step 1: Failing tests:** card shows badge only when early; tapping the button opens a sheet with the how-sure line, the drawing and the not-proof line; `Open chart` calls back; 360 px at text scale 2.0 → no exception for card and sheet.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): pattern card and the what-does-this-mean sheet`

### Task D7: The Insights page in Sage

**Files:**
- Create: `lib/features/analytics/presentation/widgets/insight_sections.dart`
- Modify: `lib/features/analytics/presentation/views/insights_view.dart`
- Test: `test/features/analytics/insights_view_test.dart`

**Interfaces:**
- Consumes: `insightNotesProvider`, `InsightNoteCard`, `showInsightExplain`, `HxLook.insightNotes`.
- Produces: `InsightPatternSection(patterns)`, `InsightTrendSection(trends, notes)`.

With `insightNotes`: date, hero, Today's call, outlook, wins, **Patterns** (heading + cards, absent when empty), **Trends** (one white card per trend: today's row contents, badge, `What does this mean?`; tapping the card still opens the chart), "See the numbers". Without it: the current code path, `BriefTrendRows` included. The page renders while `insightNotesProvider` is still loading; notes appear when ready.

- [ ] **Step 1: Failing tests** (extend `_pump` with a `theme` parameter; override `insightNotesProvider`): Sage order is wins → patterns → trends; no `Patterns` heading when empty; a trend card's button opens the sheet; loading notes still shows trends; Standard finds `BriefTrendRows` and no `InsightNoteCard`.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): sage insights with patterns and confidence`

### Task D8: Older claims and the trend detail

**Files:**
- Modify: `analytics/domain/biometric_correlations.dart`, `sleep/domain/sleep_lifting_correlation.dart`, `analytics/presentation/views/insights_trends_view/_correlation_cards.part.dart`, `sleep/presentation/widgets/sleep_lifting_correlation_chart.dart`, `analytics/presentation/widgets/trend_detail.dart`
- Test: `test/features/analytics/correlation_floor_test.dart`, `test/features/analytics/trend_detail_confidence_test.dart`

**Interfaces:**
- Produces: `BiometricCorrelationResult.first/last` and `SleepLiftingCorrelation.first/last` (`DateTime?`, the first and last session behind the points).

In Sage: span under 14 days → no R² and no interpretation; one line `Shown after 2 weeks of sessions with sleep.` (HR card: `…with resting heart rate.`). The dots stay, they are measurements. 14–41 → `Early pattern` above the existing text. 42+ → as today. Trend detail: `trendNote(read, now).howSure` under "What this means". Standard: unchanged.

- [ ] **Step 1: Failing tests:** three sessions in one week → Sage shows the waiting line and no `R²`; Standard shows `R²` as today; 6-week span → no badge.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `fix(insights): no sage claim on under two weeks of sessions`

### Task D9: Sage look under "See the numbers"

**Files:**
- Modify: `analytics/presentation/views/insights_trends_view/{_correlation_cards,_training_cards,_week_hero}.part.dart`, `analytics/presentation/widgets/cns_recovery_cards.dart`, `analytics/presentation/views/muscle_volume_detail_view.dart`
- Modify: `test/design_system/sage_literal_colours_test.dart`

- [ ] **Step 1:** Add to `swept`: the files above, `insights_view.dart`, `insights_trends_view.dart`, every `brief_*.dart` widget, `trend_detail.dart`, `trend_chart.dart`, `insight_note_card.dart`, `insight_explain_sheet.dart`, `insight_sections.dart`. Run it — FAIL lists the literals.
- [ ] **Step 2:** Route each through `hxSwap` / `hxInk` or mark it `// fixed-colour: <reason>`. The two raw correlation `Container`s take `hxLook.cardRadius` in Sage and keep 20 in Standard.
- [ ] **Step 3:** PASS, plus `test/features/analytics` PASS. **Step 4: Commit** `fix(design): insights charts in sage colours`

### Task D10: Verify and hand over

**Files:**
- Modify: `docs/simplified-sage-plan-2026-12-20.md`, `DEBT.md`

- [ ] **Step 1:** Full `~/flutter-3.44/bin/flutter test`; `dart analyze` per touched directory; `~/flutter-3.44/bin/dart run tool/check_structure.dart` (no new violations); `git restore outputs/`.
- [ ] **Step 2:** Render every screen changed in A–D in Sage day and night with fixture data and look at them against the boards.
- [ ] **Step 3:** Fresh code review of the branch; fix Critical and Important findings.
- [ ] **Step 4:** Add "S5 as built" (all four parts) to the spec and leftovers to `DEBT.md`, and drop the S4b leftovers this plan fixed. **Commit** `docs: Simplified S5 as built`
- [ ] **Step 5: Stop. Do not send a build**, merge or push. Report, and give the founder the prompt for S6 (motion and night: container-transform open and fold, including the "What does this mean?" opening, scroll depth on Home, number roll, set tick, PR moment, breathing ring on Wind down, living figure, Auto day/night at sunset or wind-down, Calm motion switch).
