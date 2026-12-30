# Simplified design (Sage): plan

Written 2026-12-20, when the founder said "plan it". The mockups are on the canvas
"Herculex — Standard & Simplified" (claude.ai artifact `a25a4a0b-d34f-4f99-b9b7-28ccffea9c5e`).
The canvas is the visual spec; this file is the build order.

## What we are building

Settings → Appearance gets a **Design** choice:

- **Standard** is today's app, untouched: the glass look, all 9 colour themes, and light/dark.
- **Simplified** starts with one style, **Sage**: a cream page with forest, clay and ink, flat paper cards
  instead of glass, Outfit headlines with Inter text, a dark nav pill that names the page you are on,
  hand-drawn figures, and a night side.

## Decisions (founder, 2026-12-20)

| # | Decision |
| --- | --- |
| D1 | Simplified is a **reskin**. Sleep & Recovery, Log weight (the dial) and the rambler quick add keep their layout and flow; only colours, type, cards and nav change. |
| D2 | **Home gets a real makeover**: greeting card, "Today" tiles with drawings, a calmer stack. Other screens are decided one at a time; ask when unsure. |
| D3 | Sage ships alone. Frost may come later as a second style. Lab and Ink are shelved. **Changed 2026-12-30:** the founder asked for the other styles; Ink and Frost are built (see "Ink as built" and "Frost as built"), Lab is not. |
| D4 | Sage has a night palette (deep forest, light ink). Light / Dark / System work as today; an "Auto at sunset or wind-down" mode comes in S6. |
| D5 | Drawings: one kit (2.2 px ink line, paper fill, one colour blob behind). At most 20 drawings, 3 poses per figure. Ink follows the palette. |
| D6 | Greeting copy rule: one sentence, one number, one action. It never scolds. |
| D7 | Every insight explanation says how sure it is: under 2 weeks is a hunch and is not shown; 2–6 weeks is shown and labelled "early pattern"; 6+ weeks is shown plainly. |
| D8 | Motion is limited to the patterns on the canvas: grow-and-fold cards, scroll depth, number roll, set tick, PR moment (PRs only), breathing ring, living figure, sunset fade. Nothing delays a log. Reduced motion turns everything into fades. |
| D9 | The design choice follows the account (synced key `app_design`). Light/dark stays per device (`theme_mode`, unchanged). |

## Phases

| Phase | Scope | Depends on | Plan |
| --- | --- | --- | --- |
| **S1** Foundation | `HxDesign` (standard / sage); Sage palettes (day and night) behind `HxColors.of`, so all ~2,000 `AppColors.*` reads follow; `HxLook` extension (fonts, card radius, glass on/off); bundled Outfit and Inter; no blur in Sage; Sage nav pill with label; Design picker in Appearance. **Result: the whole app is reskinned with no layout change.** | — | [2026-12-20-simplified-s1-foundation.md](superpowers/plans/2026-12-20-simplified-s1-foundation.md) |
| **S2** Drawing kit | SVG assets for the 10 drawings and 3 readiness poses, an `HxDoodle` widget that recolours ink, paper and blob from the palette, and empty-state figures. | S1 | [2026-12-21-simplified-s2-drawing-kit.md](superpowers/plans/2026-12-21-simplified-s2-drawing-kit.md) |
| **S3** Home makeover | Greeting card (time of day, readiness pose, copy rule D6), Today tiles, and the dashboard order and "Adjust cards" sheet in Sage. Standard Home is unchanged. | S1, S2 | [2026-12-21-simplified-s3-home-makeover.md](superpowers/plans/2026-12-21-simplified-s3-home-makeover.md) (built, see "S3 as built") |
| **S4** Loved screens, polish | Per-screen pass over Sleep, Log weight, rambler, Workouts, Nutrition and Profile: replace hard-coded colours (`Color(0x…)`, `Colors.white`) that clash with cream; sleep stage colours from the palette. Layout stays the same (D1). | S1 | [2026-12-21-simplified-s4-loved-screens.md](superpowers/plans/2026-12-21-simplified-s4-loved-screens.md) (built, see "S4 as built") |
| **S4b** Colour blocks | Founder, 2026-12-23: the Sage colours are too dim. New day and night palette with tinted area tiles, and every Home card rebuilt in Sage (same cards and data). | S4 | [2026-12-23-simplified-s4b-colour-blocks.md](superpowers/plans/2026-12-23-simplified-s4b-colour-blocks.md) (built, see "S4b as built") |
| **S5** Insights | Trends cards and the "What does this mean?" sheet with the thinker drawing and the confidence levels (D7). | S2, S4b | [2026-12-23-simplified-s5-insights.md](superpowers/plans/2026-12-23-simplified-s5-insights.md) |
| **S6** Motion & night | Container-transform open and fold, scroll depth on Home, number roll, set tick, PR moment, breathing ring on Wind down, living figure, Auto day/night at sunset or wind-down, a Calm motion switch. Plus the founder's four workout requests of 2026-12-23. | S3, S5 | [2026-12-23-simplified-s6-motion-night-workouts.md](superpowers/plans/2026-12-23-simplified-s6-motion-night-workouts.md) (all of it built and in master, Auto night 2026-12-25; founder phone check open) |
| **S7** Finish Sage | Founder, 2026-12-24: the three phone findings, the screens still in Standard colours, the old fonts, text and bars that are hard to read, and the other Sage leftovers in DEBT. S6 parts D and E stay open and S7 does not wait for them. | S6 A–C | [2026-12-24-simplified-s7-finish-sage.md](superpowers/plans/2026-12-24-simplified-s7-finish-sage.md) (built on `feature/simplified-s7`; phone check open) |

Founder priority: Home first. S1 and S2 are the minimum needed under Home, so S3 is the first new screen.

## S1 as built (2026-12-21)

Built as planned, with these differences:

- The nav pill's unselected items are 44 px wide; the selected item takes the
  rest of the row and scales its label down if a long name ("Nutrition",
  "Workouts") does not fit a narrow phone. The quick-add circle is a solid
  clay fill with a white "+" in Sage (it was tinted glass).
- `HxNavBar` now creates its animation controllers in `initState`: the Sage
  pill never reads them, and a lazy controller first created in `dispose()`
  threw.
- `AppAppearanceCard` (unused today) got the same Design and Style rows as the
  Appearance screen.
- Cards in the theme (`cardTheme`, dialogs) keep their radius; only `HxGlass`
  uses `HxLook.cardRadius` (26) in Sage, because the theme never set a card
  radius from `HxRadius.xl`.
- The screen pass was a code scan, not screenshots; its findings are in
  DEBT.md under "Sage S4".

## S2 as built (2026-12-21)

Built as planned, with these differences and limits:

- 11 SVG files, not 13: the good and okay readiness poses reuse `wake_up` and
  `coffee`; only `rough_night` is new. The drawings were cut from the canvas
  boards, not redrawn; `<text>` z letters became paths.
- `flutter_svg` resolved to 2.5.1 (the plan said 2.2.4, which is only the
  cached floor). Recolouring goes through its `ColorMapper`
  (`HxDoodleColors`); only ink, paper, clay and forest follow `context.hx`,
  blobs and spot colours come from one day/night table. Night values other than
  the canvas ones are starting values to tune on the phone.
- `HxReadinessPose.fromScore` cut-points (good 75+, okay 50-74, rough under 50)
  are a heuristic from the canvas examples; S3 owns the final bands.
- Figures show in Sage on four empty states only: personal records, workout
  templates, custom foods, custom recipes. Left for later (text-only or no
  icon today): sleep and steps chart empties, weekly reports, supplements.
- Not done: the other 7 drawings are not on any screen yet; S3 (Home) and S5
  (Insights) place them.

## S3 as built (2026-12-21)

Built as planned (branch `feature/simplified-s3`), with these differences and limits:

- **Copy is one real sentence.** The plan's okay and rough morning lines were
  two sentences; they are now one each (`Slept 6h 40, so keep the plan and
  skip the extra set.`). The figure test treats a clock time (`23:30`) as one
  figure.
- **Rest day wins.** Morning or midday with nothing planned (or the workout
  already done) is the rest-day card, whatever the readiness; so the
  "ready for the day" line in the plan can never show and was dropped.
  Midday "Lunch time" therefore shows only on a training day.
- **Readiness is hidden for a new account.** With no training load at all the
  Recovery page reads 100%; the card treats that as "unknown" (no chip, no
  pose) instead of good news. Pose bands stay 75 / 50.
- **Tiles:** Sleep, Training, Food, Steps (no Water: no data source). Extra
  states the plan left open: Training reads `Done` after a finished workout,
  Food reads `Goal met` at or over the goal and `Not logged` with nothing
  eaten, Steps reads `Not synced`. A fifth target, `steps`, was added.
- **Routing:** Workouts and Nutrition are main tabs, so those targets switch
  the Train / Food tab; Recovery, Sleep and Steps push their page.
- **Fresh Sage dashboard** hides Sleep, Steps, Calories Remaining and Today's
  Plan and keeps `defaults` order for everything else (the plan's note about
  moving Labs / Supplements / Quick Scan contradicted its own "do not reorder"
  line; the test and that line won). A saved layout is never touched.
- `dashboard_view.dart` gained 8 logic lines (`dart format` re-indents the
  header column, so the raw diff is larger).
- Not done: story bubbles, the Insights feed and the daily story (S5); the
  greeting stays English like the rest of the dashboard; the dark-mode look of
  the new widgets and the button text were checked only on the phone, not in
  tests (the test font for buttons is a stand-in).
- Also in this branch, unrelated to S3: the AI food logger (Rambler) showed
  grams with the piece label (`124 kos` for 2 tortillas) and its +/- wrote
  grams into the piece count. It now shows `2 kos`, steps one piece at a time
  and scales the grams.

## S4 as built (2026-12-23)

Built as planned (branch `feature/simplified-s4`): Sage colours on the sleep,
measurements, nutrition, workouts and profile screens, sleep stages from the
palette, and no blur on the two dial sheets or the workout banner. Standard is
unchanged. `context.hxSwap` / `context.hxInk` do the swapping, and
`test/design_system/sage_literal_colours_test.dart` fails on a new bare colour
in a swept file.

Differences from the plan and limits:

- **White on an accent is `onPrimary` in Sage** wherever the plan's list had it
  as fixed: the Finish buttons' dark ink, the template "Start" labels, the
  default (uncoloured) template folder, the AI-scan "Identified" badge, the
  dream-physique "Goal" tag and the edit pencil with no avatar.
- **Accent colours read as text are inked too** (macros, training colour, diet
  phase, superset, avatar colours). `hxInk(colour, tint: 0.12)` measures against
  a chip washed with its own colour.
- **Rims on the dial sheets use the outline colour**: Sage's `glassBorder` is
  transparent black and turned into a dark line.
- **Not swept:** health, fasting, programs, workout report, recovery, workout
  scan, dashboard and buddy screens (see DEBT "Sage S4"). Some are reachable
  from the Workouts tab.
- **Checked by tests and a fresh code review, not by eye.** The six screens the
  plan wanted rendered were not; the founder's phone pass is the first visual
  check.

## S4b as built (2026-12-23)

Built as planned (branch `feature/simplified-s5`): the new day and night Sage
palette, and every Home card as a colour block. Colour means area: sleep and
recovery purple, training orange, food green, body blue, sand for fasting,
cycle, supplements and Labs. Calories remaining and the workout calendar stay
white. Standard is unchanged. A card asks `context.hxBlock(HxBlock.x)` for its
tile colour, which is null in Standard.

Differences from the plan and limits:

- **Stacked cards have fixed heights** (76, 138, 184 and 330 px) the plan did
  not mention. `BlockFigure` uses one row in the shortest slot and scales down
  in the others, so text is small in a pill-only stack.
- **Accent-coloured small text on a tile of the same hue was unreadable**
  (about 2.4:1), so it is ink, or `hxInk(colour, on: tile)`.
- **The two white cards lost their accent wash** in Sage.
- **The calories bar's track is `primaryContainer`**, a little lighter than the
  mint on the canvas, which is not a palette colour.
- **Tile labels stay in capitals** ("SLEEP"); the canvas has "Sleep".
- **Looked at in rendered images, day and night,** next to canvas board
  `SageColours` option C. Not yet seen on a phone.

## S5 as built (2026-12-23)

Built as planned (branch `feature/simplified-s5`,
`superpowers/plans/2026-12-23-simplified-s5-insights.md`), in Sage only.

- **Home:** one track colour on tinted tiles, a green Calories Remaining card,
  no empty space under the greeting figure, and flat tiles above the grid.
- **Drawings:** two inks and named blobs, so the figures read at night (option B
  on `SageNightFigures`). Day drawings are unchanged.
- **Sleep:** the cards sit on area tiles, the date bar and week strip are one
  block, the ring has its own plate with the sleeping figure, and the timeline
  and bedtime charts sit on inset plates. Same cards, order and flows.
- **Insights:** the page is wins, then "Patterns" (up to three cards: sleep
  against the most trained lift, then sleep patterns), then trend cards with
  "What does this mean?". The sheet shows the numbers, three dots for how sure,
  and "A link in your own data, not proof of cause."

**What Sage claims.** Nothing on under 2 weeks of data, "Early pattern" from 2
to 6 weeks, plain after 6. Solid also needs one unbroken stretch (no gap over 3
weeks) covering 6 weeks and 5 different weeks, so one old entry beside a recent
burst stays early. A sleep pattern the engine still calls emerging never reads
as solid. The same floors cover the sleep patterns card, the two correlation
cards under "See the numbers" (which also need 3 sessions), the sleep-and-RPE
chart on Sleep and the trend detail. Standard says what it said before.

**Sleep against the lift.** Long and short nights are compared only within the
same fortnight, so progress over months is not read as sleep. It needs two
fortnights with both kinds of night, a difference of 2.5 kg or more, and that
shuffling the nights gives as big a difference less than 1 time in 20.

Differences from the plan and limits:

- **The confidence and sleep-against-lift rules are stricter than the plan's**,
  after the final review showed the plan's own rules could be fooled by a burst,
  by progress made in steps, and by ordinary day-to-day spread.
- **A trend under 2 weeks keeps its card** with no badge and no "What does this
  mean?".
- **The lift-against-sleep scatter chart on Sleep has no plate**; the plan named
  the timeline and bedtime charts only.
- **The weekly report sentence, the steps chart and the avatar's sleep signal
  keep their own thresholds** and can still use under 2 weeks (see DEBT "Sage
  S5").
- **Looked at in rendered images, day and night.** Not yet seen on a phone.

## S7 as built (2026-12-24)

Built as planned (branch `feature/simplified-s7`,
`superpowers/plans/2026-12-24-simplified-s7-finish-sage.md`), in Sage only.
Standard looks as it did.

- **Phone findings:** the calorie target shows whole, mini workout rows read at
  night, and the Labs card shows all its text at half width.
- **Colour:** health, buddy, fasting, programs, recovery, workout scan, the
  workout report, steps, supplements, notification banners and the rest take the
  palette. The colour test now reads every file in `lib/` except the palettes
  and the theme; a literal that stays says why (`fixed-colour: ...`).
- **Fonts:** Outfit and Inter on every screen.
- **Readability:** the carbs bar, the done counts, the duration preset, the
  switch thumb, the coach button on Home (solid green), the cycle card on half a
  row, the calendar and Mini Workouts titles, the planned-day status chips, the
  Supplements chips and calendar numbers, and the Supplements date header on a
  past day.
- **Leftovers:** the "See the numbers" cards have the card corners, a failed
  pattern search no longer empties the Insights notes (it is logged), and the
  duration dial repaints when light or dark changes.

Differences from the plan:

- **The macro tiles may grow past 3:2**, so the Home macro block is a little
  taller on a narrow phone.
- **Mini workout names and the Mini Workouts title may take two lines.**
- **The narrow Labs card uses type a size down** and tighter padding.
- **The cycle card puts its mark above the words** on half a row.
- **The all-done banner's 100% and the sleep score pill are plain ink**, not an
  accent.
- **An in-progress session is the training orange**, so it differs from a
  half-done one.
- **Steps also fixes three cut-offs** found in the renders (the RPE heading and
  chip, "RPE 10", the hourly subtitle), and an active fast's start and target
  times wrap.
- **Supplements stays purple**, though Home's supplement tracker is green.
- **The review found the first coach button change did nothing**; the cause was
  a paper override in `coach_line_card.dart`, now removed.
- **Looked at in rendered images, day and night**, before the review fixes, which
  are tested in code only. Not yet seen on a phone.

## S7 phone check fixes (2026-12-24)

Found on the founder's iPhone; fixed the same day.

- **No glass.** Cards that painted their own gradient and tinted outline are
  solid in Sage (`hxFlat`, `HxCard`, `DashboardPill`). Charts and the
  breathing ring keep gradients.
- **No brown.** Day Sage warning is orange; warning-coloured text and numbers
  are plain ink by day (`hxWarningText`). Status colours step instead of
  blending (`HxColors.blendsStatus`).
- **Today's story** shows the last 7 days and what they mean from logged data
  (`brief_week.dart`); plan rows only when there is a plan.
- **Profile:** sex and activity level fold into Body Stats
  (`HxLook.foldsProfile`).
- **Insights and Labs** open without extra taps; Labs lists the top 3 changed
  findings per category (`HxLook.opensDetails`, `labs_headline.dart`).
- **Both designs:** status bar icons follow the theme (`ThemedSystemBars`), and
  a long avatar title wraps.

## How this fits the existing plans

- **Feedback batch, Wave 3** (`superpowers/plans/2026-12-20-todoist-feedback-batch.md`) is being run by
  another session on `feature/wave-3`. Its **item 3.2, "Alternative visual style (Apple Health–inspired)",
  is replaced by this plan**: the same idea (a second style next to glass, solid cards, a Settings
  switch), with the visual direction since chosen on the canvas. Wave 3 should skip 3.2. If 3.2 was
  already started, its `HxVisualStyle { glass, solid }` maps onto `HxLook.useGlass` here, so merge it
  into S1 instead of keeping two switches. This work lives on `feature/simplified-sage` (worktree
  `../Herculex-simplified`) and merges after Wave 3.
- **UI rework, Phase 9** (`docs/ui-rework/ROADMAP.md`) owns deleting the `AppColors` shim, the `ValueKey`
  rebuild hack and the literal-colour sweep. S1 does **not** take that over. It adds one static
  (`AppColors.design`) and one part of the `ValueKey`, so the shim keeps working unchanged. Whoever
  finishes Phase 9 deletes `AppColors.design` together with the rest of the shim. S4 sweeps literal colours only on
  the screens it touches, and records what it migrates in that roadmap's Phase 9 notes, so the work
  is not done twice.
- **GSD v2.0** (`.planning/ROADMAP.md`, order 26 → 28 → 27 → 22 → 23 → 29 → 24 → 25) is not affected
  until S6: the PR moment should reuse Phase 24's PR/XP events if Phase 24 has shipped, and otherwise the existing
  `livePrAlertPrefsKey` path. No schema change anywhere in S1–S6, so Phase 25 (sync hardening, must stay
  last) is unaffected. `app_design` is a synced SharedPreferences key, not a table.
- **Web** (`docs/web/ROADMAP.md`): the web gets Sage through the same theme. `HxNavRail` gets the
  Sage colours in S1 but keeps its shape; a Sage rail is a W8-or-later item.
- **Sleep plans** (`docs/sleep-insights-plan-2026-12-14.md`, `superpowers/plans/2026-12-08-sleep-intelligence.md`):
  finished. S4 changes only colours in `sleep_tracking_view.dart`. Don't run S4's sleep pass while a
  feedback-batch wave (`superpowers/plans/2026-12-20-todoist-feedback-batch.md`) is editing the same file.
- **Home-screen widgets**: they follow the app's palette today. In Sage they follow the Sage palette,
  unless the user picked a widget colour theme.

## Not in scope

Frost, Lab and Ink; an onboarding question for the design; Wear OS (keeps its own look); changing any
data, sync table or flow.

## Ink as built (2026-12-30)

A reskin from canvas boards `Ink` and `InkMore`, on Sage's screens. `HxDesign.ink`,
`HxLook.ink` (`outlinedCards`, `darkNav`, no drawings), palettes in
`hx_colors/_ink_palettes.part.dart`, tiles in `HxBlocks.inkDay` / `inkNight`,
sleep stages in `HxSleepStages`. Plus Jakarta Sans is bundled (SIL OFL). The
night side is not on the canvas and was designed during the build.

## Frost as built (2026-12-30)

A reskin from canvas boards `Frost` and `FrostMore`, on Sage's screens.
`HxDesign.frost`, `HxLook.frost` (`frostedCards`, `darkNav`, no drawings),
palettes in `hx_colors/_frost_palettes.part.dart`, tiles in
`HxBlocks.frostDay` / `frostNight`, sleep stages in `HxSleepStages`. Figtree is
bundled (SIL OFL). The watch offers Frost as a colour choice.

- Glass is a see-through fill with a light rim over the teal gradient. There is
  no live blur and `useGlass` stays false: blur over a smooth gradient looks
  the same and costs frames, and `useGlass` also means "Standard" in places.
- `surfaceContainer` and `surfaceContainerLowest` stay solid, so sheets,
  dialogs and boxes that hide what is behind them are never see-through.
- The day ground is paler at the top than on the canvas, and day words are
  dark. A card can scroll to any height, so text has to reach 4.5:1 on every
  part of the ground (`test/design_system/frost_palette_test.dart`).
- Night follows the `FrostMore` boards: light words on a deep teal ground.
- The soft glows and contour lines inside the canvas cards are not built.
