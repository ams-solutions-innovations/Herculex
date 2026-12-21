# Simplified S3: Home makeover Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** In Sage, Home opens with a morning card (time of day, a readiness drawing, one sentence, one number, one action) and four "Today" tiles with drawings, above the dashboard the user already has. A fresh Sage dashboard starts in a calmer order, and the Customize sheet reads "Adjust cards". Standard Home is untouched.

**Architecture:** The words on the card come from one pure function (`composeHomeGreeting`) that takes plain values and returns plain values, so the copy rule (D6) is tested on a grid of inputs with no widgets. A provider gathers those values from providers the app already has. Two small widgets (`HomeGreetingCard`, `HomeTodayTiles`) draw the result with `HxDoodle`. The dashboard view adds them only when `context.hxLook.calmHome` is true, so it never checks the design itself.

**Tech Stack:** Flutter 3.44 (`~/flutter-3.44/bin/flutter`), Riverpod, the S1 `HxLook` and the S2 `HxDoodle` / `HxReadinessPose`. No new dependency.

**Spec:** [docs/simplified-sage-plan-2026-12-20.md](../../simplified-sage-plan-2026-12-20.md) (decisions D1, D2, D5, D6, D8, phase S3) and the canvas `a25a4a0b-d34f-4f99-b9b7-28ccffea9c5e`, boards `SageDoodles` ("The greeting card, by time of day"), `SageGuide` (section 1 "The figure follows your day", section 2 copy rule), `SageHome` and `SageReal1` (Home in today's order, Sage skin).

## Decisions this plan makes (change them before build if you disagree)

1. **Tiles do not replace cards.** Today tiles are a new top section. The existing Sleep, Steps, Calories Remaining and Today's Plan cards stay as the user configured them (D1: reskin, nothing taken away). Only a *fresh* Sage dashboard (nothing saved yet) starts with those four hidden, so it is not a duplicate. Anyone with a saved layout sees no change in order.
2. **No Water tile.** The canvas shows Water, but the app has no water data (the Health screens only toggle a sync). Four tiles: Sleep, Training, Food, Steps. A Water tile needs a data source first and is not in S3.
3. **Story bubbles, the Insights feed and the full-screen daily story from the `SageHome` board are not in S3.** Those belong to S5 (Insights). S3 is the card, the tiles, the order and the sheet name.
4. **Readiness number** is the app's existing overall readiness (`cnsTrendsProvider`, `readiness` 0..1, shown as a percent on the Recovery page). The pose bands stay the S2 values (good 75+, okay 50-74, rough under 50); this plan confirms them.
5. **Greeting stays English**, like the rest of the dashboard strings today.

## Global Constraints

- Branch `feature/simplified-s3` in the internal clone `~/AMSSolutions/Herculex-ios` (APFS). Tests, analyze and builds run there, never on the exFAT SSD. Do not push to `origin`. Merge into the SSD repo with `git pull --ff-only <clone> master` run inside it.
- Standard must be unchanged: no Standard widget, string, colour or layout may differ. Everything new is gated by `HxLook.calmHome` (false in Standard).
- D6: one sentence, one number, one action. It never scolds. D8: no animation in S3 except what the dashboard already has; nothing delays a log. The card never blocks or covers the first card below it.
- D5: only drawings from the 11 in `HxDoodleId`. Which one shows when is fixed in Task 2 (morning: the readiness pose, or `coffee` on a rest day; midday `meals`; evening `squatDay` or `steps`; night `breathe`).
- Time bands (local time from `clockProvider`): morning 04:00-11:59, midday 12:00-16:59, evening 17:00-21:29, night 21:30-03:59. Boundaries are inclusive at the start.
- Copy bans, enforced by test: no words `missed`, `failed`, `poor`, `bad`, `behind`, `lazy`, `again`, `should have`, `only`, `still`, `must`, `never`; no exclamation marks; sentence ends in one full stop and is at most 90 characters.
- Figure rule: the sentence carries at most one figure (a figure is a number with its unit, for example `7h 30`, `1,160 kcal`, `50 g`, `86`). Test pattern: `RegExp(r'\d[\d,.]*(?:h \d+|h| min| g| kcal| kg|%)?')`, at most one match.
- Missing data never prints `0`, `NaN`, `null` or `--`. A card with nothing to say still says one calm sentence and one action.
- Hand-written files stay under 600 lines (`dashboard_view.dart` is already 1437; add at most 12 lines to it and put the rest in new files). `design_system/` must not import `features/`. Imports are `package:herculex/...`. Analyze with `~/flutter-3.44/bin/dart analyze <one path>` per path; structure check `~/flutter-3.44/bin/dart run tool/check_structure.dart` must stay at the same 61 violations; format only touched files.

## Review Focus

1. **Standard Home unchanged.** Expect: in Standard the header still shows `GOOD MORNING` plus the name, and neither new widget exists. Task 6 test `standard home has no greeting card and no tiles`.
2. **A new account or ghost mode with no sleep, no readiness, no plan, no food.** Expect: one calm sentence and one action, no `0`, `NaN` or `--`, tiles say what to do instead of showing blanks. Task 2 test `no data gives a calm line and no figure`, Task 5 test `tiles with no data invite instead of showing zero`.
3. **Band edges and midnight.** Expect: 11:59 is morning, 12:00 midday, 21:29 evening, 21:30 night, 03:59 night, 04:00 morning; a rest-day card only when nothing is planned today. Task 2 test `band edges`.
4. **Narrow phone, big text.** Expect: card and the 2x2 tiles fit a 280 px wide box at text scale 2.0 with no overflow, and the action stays tappable (min 44 px). Task 4 and 5 tests `fits a narrow box at large text`.
5. **Edit mode and a saved layout.** Expect: while editing, the card and tiles are hidden so dragging works as today; a saved layout is never reordered by the new Sage default. Task 6 test `hidden while editing` and Task 7 test `a saved layout wins`.

---

### Task 1: `HxLook.calmHome` flag

**Files:**
- Modify: `lib/design_system/tokens/hx_look.dart`
- Test: `test/design_system/hx_look_test.dart` (extend)

**Interfaces:**
- Produces: `HxLook.calmHome` (`final bool`, required constructor field; `standard` false, `sage` true). Read it as `context.hxLook.calmHome`.

- [ ] **Step 1: Write the failing test** (add to `hx_look_test.dart`)

```dart
test('only simplified looks use the calm home', () {
  expect(HxLook.standard.calmHome, isFalse);
  expect(HxLook.sage.calmHome, isTrue);
  expect(HxLook.of(HxDesign.standard).calmHome, isFalse);
  expect(HxLook.of(HxDesign.sage).calmHome, isTrue);
});
```

- [ ] **Step 2: Run it and see it fail.** `~/flutter-3.44/bin/flutter test test/design_system/hx_look_test.dart`. Expected: compile error, `calmHome` undefined.
- [ ] **Step 3: Add `required this.calmHome` / `final bool calmHome`** to `HxLook` and set it in both constants (same shape as `showsDoodles`).
- [ ] **Step 4: Run the test.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): HxLook.calmHome"`

---

### Task 2: The words: `composeHomeGreeting` (pure)

**Files:**
- Create: `lib/features/dashboard/domain/home_greeting.dart`
- Test: `test/features/dashboard/home_greeting_test.dart`

**Interfaces:**
- Consumes: `HxDoodleId`, `HxReadinessPose` (S2, `package:herculex/design_system/components/hx_doodle/...`). A domain file may import these two enums only.
- Produces:

```dart
enum HomeBand { morning, midday, evening, night }
enum HomeGreetingTarget { workouts, nutrition, recovery, sleep }

class HomeGreetingInput {
  const HomeGreetingInput({
    required this.now,
    this.firstName = '',
    this.sleepMinutes,          // last night, null when none
    this.readiness,             // 0..100, null when unknown
    this.plannedWorkout,        // today's name, null when none planned
    this.workoutDone = false,
    this.kcalLeft,              // may be negative
    this.proteinLeftG,
  });
}

class HomeGreeting {
  final HomeBand band;
  final HxDoodleId doodle;
  final HxReadinessPose? pose;  // set only in the morning band with a readiness figure
  final String kicker;          // 'Saturday · 07:24'
  final String headline;        // 'Good morning, Aleks.'
  final String sentence;        // one sentence, one figure at most
  final String? chip;           // 'Readiness 86', 'Recovery 92', '50 g protein to go', or null
  final String actionLabel;     // 'Start legs', 'See plan', 'Log lunch', 'Wind down'...
  final HomeGreetingTarget target;
}

HomeBand homeBandAt(DateTime now);
HomeGreeting composeHomeGreeting(HomeGreetingInput input);
```

**Rules the function must follow** (all values are the copy; examples are the canvas wording and are the expected test strings):
- Morning with readiness and sleep: doodle from `HxReadinessPose.fromScore(readiness)` (good `wakeUp`, okay `coffee`, rough `roughNight`); headline `Good morning, Aleks.` (`Good morning.` with no name; rough pose headline `Rough night. That's fine.`; okay `Morning. Take it easy.`); sentence from sleep and plan, for example `Slept 7h 30. Legs today, and you're ready for it.` is one sentence only if written as `Slept 7h 30, and legs today are on.` Wording: good with a planned workout `Slept {h}h {mm}, and {workout} is on.` (without one: `Slept {h}h {mm}, and you are ready for the day.`), okay `Slept {h}h {mm}. Keep the plan and skip the extra set.`, rough `{h}h {mm} asleep. A walk and an early night beat a hard session.`; chip `Readiness {n}`; action `Start {workout}` / `See plan` / `Swap to walk` with target `workouts` (good, okay) or `recovery` (rough).
- Rest day (morning or midday, nothing planned and no workout done): doodle `coffee`, headline `Rest day, well earned.`, sentence `Walk, eat, sleep.`, chip `Recovery {readiness}` when known, action `See recovery`, target `recovery`.
- Midday: doodle `meals`, headline `Lunch time.`, sentence `{kcal} kcal left, and protein is the one to chase.` (when `kcalLeft` null: `Log what you eat and the day fills in.`), chip `{g} g protein to go` when known and above zero, action `Log lunch`, target `nutrition`. Negative `kcalLeft` uses `You have eaten what the day asked for.` and no figure.
- Evening: planned and not done workout: doodle `squatDay`, headline `Evening, {name}.`, sentence `{workout} is on for tonight.`, action `Start {workout}`, target `workouts`. Otherwise doodle `steps`, sentence `A short walk closes the day well.`, action `Log food`, target `nutrition`.
- Night: doodle `breathe`, headline `Time to slow down.`, sentence `Bed by 23:30 keeps your run of good nights going.` only when `sleepMinutes` is known and 420 or more, else `An early night is the best thing you can add.`; chip null; action `Wind down`, target `sleep`.
- `kicker` is the weekday and 24-hour time of `now` (`Saturday · 07:24`).

- [ ] **Step 1: Write the failing tests** (`home_greeting_test.dart`). Name and assertion for each:
  - `band edges`: `homeBandAt` at 03:59 night, 04:00 morning, 11:59 morning, 12:00 midday, 16:59 midday, 17:00 evening, 21:29 evening, 21:30 night.
  - `good morning with a planned workout`: input 07:24, name `Aleks`, sleep 450, readiness 86, planned `Legs`: `headline == 'Good morning, Aleks.'`, `sentence == 'Slept 7h 30, and Legs is on.'`, `chip == 'Readiness 86'`, `doodle == HxDoodleId.wakeUp`, `pose == HxReadinessPose.good`, `actionLabel == 'Start Legs'`, `target == HomeGreetingTarget.workouts`.
  - `okay and rough mornings use their own figure and target`: readiness 64 gives `coffee` and `See plan`; readiness 38 gives `roughNight`, `Swap to walk`, target `recovery`.
  - `rest day only when nothing is planned`: no planned workout, morning: headline `Rest day, well earned.`; with a planned workout it is not a rest day; with `workoutDone: true` and nothing else planned it is a rest day.
  - `no data gives a calm line and no figure`: input with only `now` for each of the four bands: sentence has no match of the figure pattern, and contains none of `0`, `NaN`, `null`, `--`.
  - `copy rule on a grid`: for every hour 0..23 (minute 30) x readiness `[null, 20, 50, 74, 75, 100]` x sleep `[null, 240, 450]` x planned `[null, 'Legs']` x done `[false, true]` x kcalLeft `[null, -50, 1160]`: sentence ends in exactly one `.`, is at most 90 characters, has at most one figure by the pattern in Global Constraints, contains none of the banned words (case-insensitive, whole words), no `!`, and `actionLabel` is not empty.
  - `figures in range`: readiness 120 is shown as 100 and -5 as 0 (clamp), and `HxReadinessPose.fromScore` still decides the pose from the clamped value.
- [ ] **Step 2: Run it and see it fail.** `~/flutter-3.44/bin/flutter test test/features/dashboard/home_greeting_test.dart`. Expected: compile error, `composeHomeGreeting` undefined.
- [ ] **Step 3: Implement** `homeBandAt` and `composeHomeGreeting` in `home_greeting.dart` as one `switch` per band returning a `HomeGreeting`; format sleep as `{h}h {mm}` with two-digit minutes and drop the minutes part when 0 (`7h`). Keep it under 250 lines.
- [ ] **Step 4: Run the tests.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(dashboard): home greeting copy and bands"`

---

### Task 3: Feeding it: `homeGreetingProvider`

**Files:**
- Create: `lib/features/dashboard/application/home_greeting_providers.dart`
- Test: `test/features/dashboard/home_greeting_providers_test.dart`

**Interfaces:**
- Consumes: `profileProvider` (name), `todaySleepProvider` (`SleepRecord`, its hours), `cnsTrendsProvider` (`readiness` 0..1), `todaysScheduledWorkoutsProvider`, `remainingCaloriesProvider` and `dailyTotalsProvider` (protein), `clockProvider`.
- Produces: `final homeGreetingProvider = Provider.autoDispose<HomeGreeting>(...)` that builds a `HomeGreetingInput` and calls `composeHomeGreeting`. Loading and error states of any source count as "no data" for that field; the provider itself never throws and never returns a loading state.

- [ ] **Step 1: Write the failing tests** with `ProviderContainer` overrides for each source and a fixed clock:
  - `uses first name, sleep, readiness and the planned workout`: expected `headline`/`sentence` from Task 2's good-morning case.
  - `a failing or loading source is treated as no data`: override `cnsTrendsProvider` with an error and `todaySleepProvider` loading: result is the no-data morning card, no exception.
  - `a finished workout is not planned`: schedule row done: input `workoutDone == true`, `plannedWorkout == null` for the card.
  - `protein left is goal minus eaten and never negative`.
- [ ] **Step 2: Run, see them fail.** Expected: `homeGreetingProvider` undefined.
- [ ] **Step 3: Implement** the provider. Workout name from the template name, else the program day name, else `Training`. Sleep minutes from the record's asleep duration, ignoring manual records that have no stages only if the existing `todaySleepScoreProvider` ignores them (follow what `SleepCheckInCard` does).
- [ ] **Step 4: Run the tests.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(dashboard): home greeting provider"`

---

### Task 4: `HomeGreetingCard`

**Files:**
- Create: `lib/features/dashboard/presentation/widgets/home_greeting_card.dart`
- Test: `test/features/dashboard/home_greeting_card_test.dart`

**Interfaces:**
- Consumes: `HomeGreeting` (Task 2), `HxCard`, `HxDoodle`, `context.hx`.
- Produces: `HomeGreetingCard({required HomeGreeting greeting, required ValueChanged<HomeGreetingTarget> onAction})`. Pure display: it holds no providers; the dashboard connects `homeGreetingProvider` and routing.

Layout: `HxCard`; row of the 96 px `HxDoodle(greeting.doodle)` and a column of kicker (label style, secondary colour), headline (Outfit via the theme's `titleLarge`), sentence (`bodyMedium`), then chip (small rounded, forest tint) and the action as a `FilledButton.tonal` at least 44 px high. The whole drawing is excluded from semantics; the card's semantics label is `headline` plus `sentence`.

- [ ] **Step 1: Write the failing tests** (pump inside `MaterialApp` with the Sage theme, as in `hx_empty_figure_test.dart`):
  - `shows headline, sentence, chip and action`: find each text; tapping the action calls `onAction(greeting.target)` once.
  - `no chip when chip is null`.
  - `fits a narrow box at large text`: 280 px wide, `TextScaler.linear(2.0)`, `tester.takeException()` is null, action rect height >= 44.
  - `the drawing is hidden from semantics`: `find.bySemanticsLabel` finds the headline and sentence in one node, and no node for the drawing.
- [ ] **Step 2: Run, see them fail.** Expected: `HomeGreetingCard` undefined.
- [ ] **Step 3: Implement** the widget per the layout. Text wraps (no ellipsis on the sentence); at wide text scale the doodle shrinks to 72.
- [ ] **Step 4: Run the tests.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(dashboard): home greeting card"`

---

### Task 5: `HomeTodayTiles`

**Files:**
- Create: `lib/features/dashboard/presentation/widgets/home_today_tiles.dart`, `lib/features/dashboard/application/home_today_providers.dart`
- Test: `test/features/dashboard/home_today_tiles_test.dart`

**Interfaces:**
- Produces: `class HomeTile { final HxDoodleId doodle; final String label; final String value; final String hint; final HomeGreetingTarget target; }` and `final homeTilesProvider = Provider.autoDispose<List<HomeTile>>(...)` returning exactly four tiles in this order: Sleep (`sleep`, value `7h 30` or `Not logged`, hint `last night` or `Tap to log`, target `sleep`), Training (`squatDay`, value the planned name or `Rest day`, hint `today`, target `workouts`), Food (`meals`, value `1,160 kcal left` form `{n}` with hint `kcal left`, or `Not logged`, target `nutrition`), Steps (`steps`, value with thousands separator, hint `of {goal}`, or `Not synced`, target `recovery`... use the route the Steps card on the dashboard uses). Sources are the same providers as Task 3 plus `todayStepsProvider` and `stepGoalProvider`.
- Widget: `HomeTodayTiles({required List<HomeTile> tiles, required ValueChanged<HomeGreetingTarget> onTap})` is a 2x2 `GridView`-free layout (two `Row`s of `Expanded`, 16 px gaps) so it never scrolls inside the page.

- [ ] **Step 1: Write the failing tests:**
  - `tiles with no data invite instead of showing zero`: provider with all sources empty: values `Not logged`, `Rest day`, `Not logged`, `Not synced`; none of the strings contains a bare `0`.
  - `tiles show today's numbers`: sleep 450 min, planned `Legs`, 1160 kcal left, 6420 steps, goal 10000: `7h 30`, `Legs`, `1,160`, `6,420`.
  - `each tile reports its target on tap`.
  - `fits a narrow box at large text`: 280 px, scale 2.0, no exception, each tile at least 44 px tall.
- [ ] **Step 2: Run, see them fail.**
- [ ] **Step 3: Implement** provider and widget; each tile is an `HxCard` with a 56 px `HxDoodle`, label (small caps style), value (Outfit, `titleLarge`), hint (`bodySmall`, secondary). Number formatting with `intl` `NumberFormat.decimalPattern()`.
- [ ] **Step 4: Run the tests.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(dashboard): home today tiles"`

---

### Task 6: Put them on Home, Sage only

**Files:**
- Create: `lib/features/dashboard/presentation/widgets/home_makeover_header.dart`
- Modify: `lib/features/dashboard/presentation/dashboard_view.dart` (at most 12 added lines, around the header `Row` at line 207 and the `SleepCheckInCard` block)
- Test: `test/features/dashboard/dashboard_calm_home_test.dart`

**Interfaces:**
- Consumes: Tasks 1, 3, 4, 5. Routes come from `AppRoutes` through a small `homeGreetingRoute(HomeGreetingTarget)` in this new file (workouts, nutrition, recovery, sleep: pick the same constants the existing dashboard cards use).
- Produces: `HomeMakeoverHeader()`, a `ConsumerWidget` returning a `Column` of `HomeGreetingCard` and `HomeTodayTiles` with 16 px between and 24 below, connected to `homeGreetingProvider`, `homeTilesProvider` and `context.push`.

In the view: when `context.hxLook.calmHome && !editMode`, the left text column of the header `Row` (small greeting plus name) becomes a `Spacer`, so the tune and avatar buttons stay at the right; `HomeMakeoverHeader` goes right after that row in place of the 24 px gap. Otherwise the code path is exactly today's. `SleepCheckInCard`, `WeeklyReportReadyCard`, `MissedWorkoutCard`, `TrainingCoachingPanel` and `CoachLineCard` stay in their places.

- [ ] **Step 1: Write the failing tests** (pump `DashboardView` with the same overrides `dashboard_drag_test.dart` uses):
  - `standard home has no greeting card and no tiles`: Standard theme: `find.byType(HomeGreetingCard)` and `find.byType(HomeTodayTiles)` are empty and the text `GOOD MORNING` or `GOOD AFTERNOON` or `GOOD EVENING` (by the test clock) is found.
  - `sage home shows the card and four tiles, and the old header text is gone`.
  - `hidden while editing`: set `dashboardEditModeProvider` true: neither widget is built.
  - `tapping the card action pushes the target route` with a recording `GoRouter`.
- [ ] **Step 2: Run, see them fail.**
- [ ] **Step 3: Implement** `HomeMakeoverHeader` and the view change. Keep the Standard branch byte-identical (the `Text(_greeting())` column untouched).
- [ ] **Step 4: Run the new tests and the existing dashboard tests.** `~/flutter-3.44/bin/flutter test test/features/dashboard`. Expected: PASS, including `dashboard_drag_test.dart`.
- [ ] **Step 5: Commit.** `git commit -m "feat(dashboard): sage home greeting card and today tiles"`

---

### Task 7: A calmer default order, and "Adjust cards"

**Files:**
- Modify: `lib/features/dashboard/domain/dashboard_config.dart` (add `DashboardConfig.calmDefaults`), `lib/features/dashboard/data/dashboard_config_repository.dart` (`load({bool calm = false})`), `lib/features/dashboard/application/dashboard_providers.dart` (the notifier passes the look), `lib/features/dashboard/presentation/widgets/dashboard_customize_sheet.dart` (title)
- Test: `test/features/dashboard/dashboard_calm_default_test.dart`

**Interfaces:**
- Produces: `DashboardConfig.calmDefaults`: the same widgets as `defaults` in this order, with Sleep, Steps, Calories Remaining and Today's Plan hidden (`visible: false`), Labs and Supplements and Quick Food Scan after Nutrition Overview, Fasting Timer first. Exact order is the order of `defaults` with only the four above marked hidden; do not reorder anything else.
- The repository returns `calmDefaults` instead of `defaults` only when nothing is stored (or stored text is empty/unparseable, the two places that return `defaults` today) and `calm` is true. A stored config is returned unchanged.
- The Customize sheet title is `Adjust cards` when `context.hxLook.calmHome`, `Customize Dashboard` otherwise (line 68).

- [ ] **Step 1: Write the failing tests:**
  - `standard defaults are unchanged`: `load()` with empty prefs equals `DashboardConfig.defaults` (encoded strings equal).
  - `sage with nothing saved starts calm`: `load(calm: true)` has the four hidden and every other widget in `defaults` order.
  - `a saved layout wins`: prefs holding an encoded config that shows Sleep: `load(calm: true)` equals that config.
  - `the sheet title follows the look`: pump the sheet in Standard and Sage and find `Customize Dashboard` / `Adjust cards`.
- [ ] **Step 2: Run, see them fail.**
- [ ] **Step 3: Implement.** The notifier reads the look through `ref.watch(appDesignProvider)` (S1) mapped by `HxLook.of(design).calmHome`, so switching design with nothing saved re-evaluates.
- [ ] **Step 4: Run** `~/flutter-3.44/bin/flutter test test/features/dashboard test/design_system`. Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(dashboard): calm default order and Adjust cards in sage"`

---

### Task 8: Verify, document, merge, install

**Files:**
- Modify: `docs/simplified-sage-plan-2026-12-20.md` (S3 row links this plan; add "S3 as built" section with the differences and limits, as S2 has)

- [ ] **Step 1: Format** only the touched files with `~/flutter-3.44/bin/dart format <files>`.
- [ ] **Step 2: Analyze** each touched path (`lib/features/dashboard`, `lib/design_system`, `test/features/dashboard`, `test/design_system`) with `~/flutter-3.44/bin/dart analyze <path>`. Expected: no issues in touched files. `dart run tool/check_structure.dart` still reports 61 violations.
- [ ] **Step 3: Look at it.** Render the card in the four bands and the three poses, plus the tiles with data and without, day and night, to PNGs from a throwaway test (do not commit it), and view them. Fix what looks wrong before the suite run.
- [ ] **Step 4: Full suite** in the clone: `~/flutter-3.44/bin/flutter test`. Expected: `All tests passed!`.
- [ ] **Step 5: Update the docs and commit.** `git commit -m "docs: Simplified S3 as built"`
- [ ] **Step 6: Merge and install.** `git merge --no-ff feature/simplified-s3` into master in the clone; in the SSD repo `git pull --ff-only ~/AMSSolutions/Herculex-ios master`; release build with the three dart-defines as in S2, then `devicectl device install app`. Confirm the install line says installed. Never push to `origin`.
