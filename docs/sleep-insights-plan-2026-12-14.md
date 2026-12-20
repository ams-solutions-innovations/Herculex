# Sleep, Insights and Coach: implementation plan

Written 2026-12-14. The screens it builds are on the design canvas:
https://claude.ai/artifact/NBwPCD65eBBhncoLsPuzCi. Boards 1–7 cover Sleep and
boards 8–10 cover Insights. The canvas numbers are sample data.

**How to use this file.** Each phase gets its own chat. Start the chat with:
"Read `docs/sleep-insights-plan-2026-12-14.md` and do Phase N." Phases run
**from easiest to hardest**, so something lands on the phone after every
phase. Every phase ends with the app installed on the founder's iPhone, and
the phase isn't done until it is.

Workout import (Apple Health "was it one of these?", and a photo of a plan
turned into a template) is **not** in this plan. It lives in Todoist.

---

## Decisions already made (don't reopen)

| # | Decision |
|---|---|
| D1 | **Sleep is a main tab.** Order: Home · Food · **Sleep** · Train · You. |
| D2 | **Labs keeps its name.** Experiments live inside Labs, and they already exist (`labs_view/_experiments.part.dart`). |
| D3 | The check-in rating stays **on this device**, in SharedPreferences, like the evening tags. No drift schema change and no Supabase migration. It doesn't sync: an accepted trade-off for now, because the app is personal first. |
| D4 | **Insights is about the whole body**, not only training. Order: one subject a day (notification → 4-card story), then Today's call (sleep, food, workout), then "If all three go well", then Wins ("Well done! Recently you've…"), then Trends, then "See the numbers". |
| D5 | Rejected: the 7-column week strip on Insights. |
| D6 | Every existing chart moves into "See the numbers". **No chart is deleted.** |
| D7 | Coach voice: one message at a time, at most 3 a day, with cooldowns (`HerculEngine.defaultLimit = 3`). Every insight has a button that does the thing. Celebrate wins too. |
| D8 | Certainty in plain words ("Seen 9 times", "Early sign", "Need 3 more days"). **No q-values or intervals on screen.** The PDF report may keep them. |
| D9 | Wording rules (canvas sticky note): say what happened → why it matters → what to do. Compare the user only with themselves. Evidence and sources go behind "Why?". Banned on screen: *band, deviation, baseline, finding, possibility*. |
| D10 | The alarm is built last. Two modes: the app recommends a time, or the user sets one and gets feedback. A smart alarm with a wake window comes later and needs the watch. |
| D11 | House rule for AI: deterministic first, AI bounded, AI never writes to the database, the user confirms. Nothing in this plan *requires* AI. |

---

## Every phase follows this

1. **Branch:** `feature/sleep-pN-<slug>` from `master`. Atomic conventional commits.
2. **Read first:** `CLAUDE.md`, `docs/ARCHITECTURE.md`, and the files named in the phase.
   - Check `docs/ui-rework/ROADMAP.md`: Phase 9 owns the colour sweep, so use `context.hx` tokens and add **no new colour literals**.
3. **Verify** (Mac):
   ```bash
   ~/flutter-3.44/bin/dart analyze lib test tool scripts docs   # 0 errors; whole-project analyze crashes the server
   ~/flutter-3.44/bin/flutter test <targeted test files>          # while working
   ~/flutter-3.44/bin/flutter test > /tmp/hx-test.txt 2>&1        # once at phase end (~7 min); grep the summary
   ~/flutter-3.44/bin/dart run tool/check_structure.dart
   ~/flutter-3.44/bin/dart format <only the files you touched>
   git restore outputs/                                            # flutter test rewrites the Labs PNG/PDF
   ```
   - Keep every hand-written file under 600 lines. Split with `part` files in a subfolder named after the file.
   - The UI never touches drift directly.
   - All time maths goes through `Clock`. Calendar-day maths uses `addDays` / `calendarDaysUntil`.
4. **Put it on the phone.** The SSD is exFAT and iOS builds fail there.
   - Merge or push the branch, then in the APFS clone `~/AMSSolutions/Herculex-ios` pull it and build with the **three `--dart-define`s from `.vscode/launch.json`, each passed as a separate argument**.
   - Check that `strings …/App.framework/App | grep -c 'supabase.co --dart-define'` prints `0`.
   - Install with `xcrun devicectl device install app --device <id> build/ios/iphoneos/Runner.app`.
   - If the founder is away from the Mac, use the OTA route (IPA, `itms-services` manifest, `cloudflared` tunnel). **Ask for the OK each time.**
5. **Phone check:** the founder runs the phase's "On the phone" list. Fix what they find, then merge to `master`.
6. **Bookkeeping:** close the phase's Todoist task, and add any lesson to `tasks/lessons.md` if the repo has one.

**Escalations (stop and ask the founder):** any change to `Info.plist`, `AndroidManifest.xml`, `ios/Podfile`, entitlements, a new native dependency, or anything that would bump the drift `schemaVersion` (58 today).

---

## Phase 1: Wording fixes and contradictions (easiest, ~½–1 day)

**Goal:** the current screens stop contradicting themselves and stop showing jargon or raw keys. There are no new screens: these are fixes on screens that already exist.

**Why first:** each one is a small edit at a known line. Users see a better app the same day.

### 1a. Labs
| Bug on screen | Where | Fix |
|---|---|---|
| Title shows `active_kcal` | `labs/domain/labs_engine.dart:137` `labsMetricLabels`. `labs_data_source.dart:102-104` emits `resting_hr`, `steps`, `active_kcal`, but only some have labels, so the raw key is the fallback. | Add labels: `active_kcal` → "Active calories", `steps` → "Steps", `resting_hr` → "Resting heart rate". **Guard test:** every metric key that `labs_data_source.dart` can emit has an entry in `labsMetricLabels`. |
| "Training isn't expected every day, so coverage isn't a score" shows on the sleep card | `labs_view/_finding.part.dart:93`. It is the fallback for *every* finding with no interval. | Make it depend on the category. Training keeps the sentence; other categories get their own (sleep: "Nights without a watch aren't counted.") or nothing. |
| "Change −0.4 h" with a stray "h" under it | `_finding.part.dart` ~line 81: `f.unit.isEmpty ? 'change' : f.unit` used as the tile caption. | Put the unit in the value ("−0.4 h"). Caption: "vs first half". |
| "association interval · q = 0.03" | `_finding.part.dart:55`, `_overview.part.dart:346`, and the interval sentence at `_finding.part.dart:87`. | Replace with plain certainty (D8). Move the method details into a collapsed "How we worked this out". `labs_pdf_service.dart` keeps its statistics. |
| "Descriptive / Exploratory / Collecting" | `labs_view/_kit.part.dart:163-167` (labels); `labs_engine.dart:231`, `labs_diet_evaluator.dart:63` (`support` values). | Change **display only**: Descriptive change → "Change you logged", Exploratory association → "Early sign", Collecting data → "Need more days". The `support` string values are matched in code and tests, so keep them as they are. |
| Limitations in statistician language ("Logged days may not represent unlogged days", "This change does not identify its cause") | `labs_engine.dart:243-249` | Move into the collapsed section. If they stay visible, rewrite plainly ("Only counts days you logged."). |

### 1b. Sleep
| Bug on screen | Where | Fix |
|---|---|---|
| Hero says **"Good night 81"** while the training card says **"A short night: ease volume back / cut volume 15%"** | `sleep/domain/sleep_weightlifting_impact.dart:209-218`. Its verdict comes from duration vs goal, independent of the score. | Keep both facts but make them one story. Training headline: "Good sleep, but short: one set less per exercise". Badge: "Lighter today", not "EASE OFF – CUT VOLUME 15%". **Test:** score ≥ 75 with duration below goal gives the combined wording, never a bare "short night". |
| "Alertness 75%" reads as a made-up number | Same file, the `alertness*` fields | Find where the number comes from. If it isn't measured, remove the number and keep one plain sentence. |
| Two "usual" HRV ranges (59–110 vs 66–84) | `sleep_vitals_card.dart` shows the per-night usual range (`MetricDeviation`); `sleep_hrv_trend_card.dart` shows the band of the 7-night average. | Label them as the different things they are: "Last night · your usual 59–110 ms" and "Weekly average · your usual 66–84 ms". |
| Resting HR 56 vs sleeping HR 52 | Hero (daily resting HR) vs vitals (sleeping HR) | Name them precisely: "Resting heart rate (day)" vs "Heart rate asleep". |
| "band" in copy | `sleep_hrv_trend_card.dart:18-21` | Change to "your usual range". |
| "Weekends: About the same / shifted vs weekdays" | Rhythm card / `wake_pattern.dart` copy | Write a real sentence: "Weekends: bedtime ~70 min later than weekdays". |

### 1c. Guard the wording rules
- Extend `test/features/sleep/sleep_copy_guard_test.dart`, or add a sibling test, so it fails on the banned on-screen words (D9) in `lib/features/sleep/presentation/**` and `lib/features/labs/presentation/**`.
- Run it first, list the hits, then fix them. Don't ban words in `domain/` identifiers.

**Tests:** labs widget/finding tests, `sleep_sections_test`, `sleep_copy_guard_test`, plus a new weightlifting-impact test.

**On the phone:**
- Labs shows no raw keys and no q-values, and the sleep card has no training sentence.
- The sleep training card agrees with the hero.
- The two HRV ranges are labelled differently.

**Done when:** every row above is fixed and tests are green.

---

## Phase 2: Sleep tab in the navbar (~1 day)

**Goal:** five tabs (Home · Food · Sleep · Train · You). Sleep opens the existing Sleep screen; it gets redesigned in Phase 4.

**The trap:** tab positions are **hard-coded numbers in about 20 places**.
- `mainTabIndexProvider.notifier).state = 1/2/3` in `app/app.dart` (lines 178, 272, 341, 353, 370, 383, 1160, 1234).
- `dashboard/.../smart_workout_launcher_card.dart:270`, `remaining_calories_card.dart:76,174`, `streak_cards.dart:22,41`.
- `programs/.../day_detail_sheet.dart:519`, `shell/quick_add_menu.dart:124`, `shell/main_scaffold.dart:173,353,446`.
- `services/platform/app_shortcuts_service.dart`, `workouts/data/wear_workout_sync_service.dart`, `active_workout_view.dart`, `planned_workout_preview_view.dart`.
- `main_scaffold.dart` `_checkLostImageData` (1 = food, 2 = exercise, 3 = body fat).

Inserting Sleep at position 2 silently sends every "go to Workouts" to Sleep.

Steps:
1. **Before adding the tab**, add `enum MainTab { home, food, train, you }` in `lib/features/shell/`, with `index`.
   - Replace every literal with `MainTab.x.index`, or change the provider to `StateProvider<MainTab>`, whichever keeps the diff smaller.
   - Add a **guard test** that greps `lib/` for `mainTabIndexProvider.notifier).state = <digit>`.
   - Commit. Behaviour is unchanged, and `flutter test` must pass here.
   - `mainTabIndexProvider` is not persisted (`StateProvider<int>((ref) => 0)`), so there's no stored index to migrate.
2. Insert `sleep` into the enum between `food` and `train`, and add the view to `_tabs` and `_railTabMaxWidths`.
3. Add a nav item to `HxNavBar` (`main_scaffold.dart:369`): label "Sleep", icon `Icons.bedtime_rounded`, active colour `hx.domainRecovery`.
4. `SleepTrackingView` inside a tab:
   - no back button (it already uses `showBack: canPop`, so check it);
   - listen to `mainTabReselectProvider` to scroll to the top (see `test/widgets/tab_reselect_scroll_test.dart`).
5. **Web** (`docs/web/ROADMAP.md`): `not_on_web_view.dart` lists `AppRoutes.sleep` as phone-only.
   - Hide the tab on web, or show the not-on-web view, through `PlatformCapabilities`. Never use a bare `kIsWeb`.
6. `AppRoutes.sleep` (`/sleep`) stays for deep links and notifications, but it should **switch to the tab** rather than push a second Sleep screen.
   - The dashboard sleep card does the same.
   - Wear: confirm nothing on the watch side sends a tab index.

**Tests:** shell tests, `tab_reselect_scroll_test`, `day_detail_sheet_test`, `planned_workout_preview_view_test`, `quick_add_menu_test`, plus a new test that five tabs render and each `MainTab` maps to the right view.

**On the phone:**
- 5 tabs appear.
- The meal notification opens Food.
- The "start workout" card opens Train.
- The app shortcut "Quick workout" opens Train.
- The dashboard sleep card opens the Sleep tab.
- Tapping the Sleep tab twice scrolls to the top.

---

## Phase 3: Morning check-in (~1½–2 days)

**Goal:** canvas board 5.
- A morning notification: "Good morning. How did you sleep?" with Great / Okay / Rough.
- A sheet with 5 faces, tags and an optional note.
- A "felt vs measured" result.

**The shortcut (D3):** the evening tags are stored in SharedPreferences by `sleep/data/sleep_tags_repository.dart`: `sleep_tags_v1_<dateIso>`, not synced, not device-scoped. The check-in uses the same pattern.

Steps:
1. **Domain** (`sleep/domain/sleep_check_in.dart`, pure Dart):
   - `SleepCheckIn { dateIso, mood (1..5), feelings Set<MorningFeeling>, note?, savedAt }`.
   - `MorningFeeling` covers what only the morning knows: woke up a lot, vivid dreams, too hot, groggy, headache. Give each a stable `id` string, like `SleepTag`.
   - **Causes are not duplicated:** the sheet also shows the existing evening `SleepTag`s (late caffeine, late meal, alcohol, late workout, stress, travel, felt off) and writes them through `SleepTagsRepository`. `personal_patterns.dart` / `day_exposure.dart` already learn from those tags, so a check-in makes pattern-finding better at no extra cost.
2. **Data:** `sleep/data/sleep_check_in_repository.dart`.
   - Key `sleep_check_in_v1_<dateIso>`, JSON.
   - Mirror the API of `SleepTagsRepository` (`forDate`, `save`, `allSince`, `delete`, `changes` stream).
   - Add a provider next to the tags repository provider.
   - Make sure the local-data wipe (`lib/data/local/local_data_wipe.dart`) clears the new keys, the same way it handles `sleep_tags_v1_`. Check how it does that.
3. **UI:**
   - `sleep/presentation/sheets/sleep_check_in_sheet.dart`. Draw the faces as one `CustomPainter` whose mouth curve is a parameter, so Phase 7 can morph it.
   - Result card: felt vs measured. Mood 1–2 on a "Good" night → "Felt worse than it measured", and the reverse.
   - Entry points:
     - a card at the top of the Sleep tab until today is rated;
     - a Home tile with the same rule;
     - the notification tap opens the sheet, and the action buttons save directly.
4. **Notification:** `sleep/data/sleep_check_in_notification_scheduler.dart`, modelled on the sleep-outlook scheduler (`sleep_outlook_scheduling.dart` and its scheduler provider).
   - **When:** the user's usual wake time (from the rhythm in `SleepIntelligenceReport`) + 20 min, falling back to 08:00. Reschedule after each health sync and when the app comes to the foreground.
   - HealthKit background delivery isn't wired, so the app can't detect waking in real time. Say so in a code comment, not in the UI.
   - **Actions:** Great / Okay / Rough.
     - **Verify with Context7 before writing:** `flutter_local_notifications` 18.x action buttons on iOS (categories, foreground vs background handling) and on Android.
     - If background handling needs native setup, drop the actions in v1: the tap opens the sheet.
   - **Setting:** `NotificationSettings` gets `sleepCheckInEnabled` (default true), mirroring `sleepOutlookEnabled` in `notifications/domain/notification_settings.dart` and `notification_settings_provider.dart`. Check whether these settings sync; if they do, add the key the same way.
   - Don't send it when today already has a check-in.
5. **Later, not in this phase:** use `mood` as a signal in `personal_patterns.dart` ("on nights after late coffee you rate 1.2 points lower").

**Tests:** repository round-trip and unknown-id tolerance; scheduler time calculation (use `Clock`); the sheet widget (pick a face → Save enabled → result card); the wipe clears the keys; the notification is suppressed after a check-in.

**On the phone:**
- Rate a night and see it after restarting the app.
- The next morning the notification arrives near the usual wake time.
- Tapping Rough saves it.

### As built (2026-12-14)

Merged into `master` on 2026-12-14, after the founder tried the build on iPhone.

- **Time (replaces "usual wake + 20 min" above):** the user sets it in notification settings. Default 09:00, noon at the latest. If last night has already synced, the text quotes the watch's hours.
- **Actions:** Great / Okay / Rough save without opening the app. On iPhone this needed two things in `AppDelegate.swift`: the plugin registrant callback, and `UNUserNotificationCenter.current().delegate = self`. Without the second no notification tap reached Dart, so the other reminders' taps work there for the first time. Not confirmed: whether a button tap reaches an app that was swiped away.
- **New tag "Screens in bed"**, with its own advice.
- **Left out:** the "After 14 check-ins" line (those patterns are step 5), and asking the moment sleep data arrives with the app closed (needs HealthKit background delivery and Swift; Android is separate work).
- **For the compliance list:** the check-in note and mood are in SharedPreferences, like the evening tags, so they go into iPhone backups. The database does not.

---

## Phase 4: The new Sleep page (~3–4 days)

**Goal:** canvas boards 1–4 and 6. Today `sleep_tracking_view.dart` stacks 14 sections. It becomes 4 groups with a picture-first layout. **No domain logic is removed.**

| Group | Contents | Comes from |
|---|---|---|
| **Last night** | Ring of the night's stages (new), one-line verdict (new composer), "What it means today", hour-by-hour timeline with 2–3 numbered notes (new), 2×2 stage tiles | `SleepSegments` table / `SleepNightDetail.segments`; `SleepHeroGauge`; `SleepStagesBreakdownCard`; `SleepWeightliftingImpactCard` (now one line plus a button) |
| **Your body** | HRV and resting HR with 7-night mini bars and the usual range, breathing / SpO2, training go-easy meter, Tonight (bedtime arc and wind-down) | `SleepVitalsSection`, `SleepHrvTrendCard` (**add dates on the x-axis**), `SleepTonightOutlookCard` |
| **Week** | Average, bedtime chart (weekends tinted), sleep-debt meter with rings per night, night-by-night bars | `SleepRhythmCard`, `SleepGradientTrendChart`, `SleepWakePatternCard`, `sleep_debt.dart` |
| **What affects you** | Two-bar comparisons tagged Clear pattern / Early sign / How you felt; 10-night experiment | `SleepPatternsCard`, `SleepInsightsSection`, `sleep_trial.dart`, `SleepLiftingCorrelationChart`, `SleepEveningTagsRow` |

Steps:
1. **`SleepVerdict` composer** (pure, `sleep/domain/sleep_verdict.dart`):
   - Inputs: score, duration vs need, debt, tomorrow's training.
   - Output: `{headline, whyItMatters, whatToDo, action?}`. Phase 1's contradiction rule lives here.
   - Write table-driven tests **first**.
2. **`SleepRing`** widget: a `CustomPainter` over segments, with time-of-day ticks. No animation yet (Phase 7). Stage colours are a token set: add them to the design system rather than hard-coding the canvas hexes.
3. **`SleepTimeline`**: 4 lanes (awake / REM / light / deep) on a time axis. The notes come from a pure `nightNotes(segments, biometrics)` function: longest deep block, awakenings, REM late in the night.
4. **Remove duplicates:** sleep debt appears once, in Week. `sleep_insight_composer.dart` stops emitting a debt insight when the Rhythm card shows it.
5. **Evidence behind "Why?":** research notes (`research_notes.dart`), evidence lines and certainty move into a "Why?" bottom sheet (canvas board 6), and the "What is HRV?" explainer goes into the same sheet. `_InsightTile` shows title, body and one action only.
6. Split the view into `part` files per group, so it stays under 600 lines.

### Also in Phase 4 (from the founder's earlier list, added 2026-12-14)

These came from an older Todoist task ("Sleep P2", now a subtask of Phase 4) and are part of this phase.

7. **Trend ranges 90D / 1Y / All** on the long-term sleep chart (the Week group's trend, today `SleepGradientTrendChart`):
   - 90D shows **weekly** averages; 1Y and All show **monthly** averages.
   - Each range shows the comparison with the previous period of the same length: "−12 min vs the 90 days before".
   - Make the chart taller than today's.
   - Put the bucketing and comparison in a pure function with tests: week and month buckets in local time with `addDays`, an empty bucket stays empty (never 0), and the comparison is null when the previous period has too few nights.
8. **Gaps visible on the timeline:** nights with no data are shown as gaps and never joined by a line or drawn as 0. Say why when it is known ("no watch", "not synced").
9. **Regularity:** how consistent bedtime and wake time are.
   - Show it as one plain number plus the spread ("Bedtime varies ±48 min"), with a weekday/weekend split.
   - Reuse `sleep_rhythm.dart` / `circular_time.dart`, which already handle times across midnight. Don't write a second calculation.
   - It sits in the Week group next to the bedtime chart.
10. **Card reordering:** the user can reorder the cards on the Sleep page, and hide some of them.
    - Reuse the pattern the dashboard already uses for its own card order (`DashboardConfig`: find how it stores and edits the order) rather than inventing a new one.
    - The order is saved per device or per account in the same way the dashboard order is.
    - Unknown or new cards are added at the end, so an app update never loses a card.
11. **The ring and hypnogram from the same list** (sleep/wake ring, hypnogram) are already covered by steps 2–3.
12. **Ask the founder first:** the earlier list also said "manjka adjustment v sleep page" ("the sleep page is missing an adjustment"). It isn't clear what adjustment means: editing a night's times? the sleep goal? the card order? Ask before building anything for it.

**Tests:** `SleepVerdict` table tests; `nightNotes` tests; update `sleep_sections_test` to the 4 groups; copy guard green; golden or widget tests for the ring with a fixed set of segments; bucketing, previous-period comparison and gaps (7–8); regularity across midnight (9); card order saved, restored, and a new card appended (10).

**On the phone:**
- Last night readable in 5 seconds: ring, verdict, timeline.
- Dates under the HRV chart.
- No repeated sleep debt.
- "Why?" opens the sources.
- 90D / 1Y / All switch, with the comparison line.
- A night without data shows as a gap.
- Regularity is visible.
- Reorder the cards, restart the app, and the order stays.

### As built (2026-12-14)

Merged into `master` on 2026-12-14, after the founder tried the build on iPhone.

- **Item 12** meant card order: "Adjust cards" at the bottom of the page reorders cards inside their group and hides them.
- **Differs:** 30D stays beside 90D / 1Y / All. Training cards show for today only. Sleep debt is de-duplicated on the Sleep page; the dashboard keeps its debt insight.
- **Not built:** the canvas's Night / Week / Month switch, "Remind me to wind down" (Phase 5's bedtime reminder covers the same need), and "How you felt" comparisons (they need the check-in mood in `personal_patterns`; the founder hasn't decided).

**From the phone check (not urgent):**

1. Stepping between days on the Sleep page has no animation, only a quick flash (see also Phase 7). *Fixed the same day in `62377fb9`: the cards slide in from the side the day came from.*
2. After stepping back nothing says you have left today: add a "Back to today" button. *Fixed in the same commit.*
3. There is no week or calendar view of sleep, only left and right. Needs a board before building.

---

## Phase 5: The Insights page (~3 days)

**Goal:** canvas boards 9–10, and board 8 as a static version.
- **Today's subject** with a 4-card story.
- **Today's call:** three calls (sleep / food / workout) with action buttons.
- **"If all three go well":** what to expect.
- **Wins stack.**
- **Trends:** green means toward the goal, orange away from it, amber flat.
- **"See the numbers"** page.

Today `analytics/presentation/views/insights_view.dart` leads with `InsightsWeekSummary` (training only, 4 canned sentences) and hides 7 charts behind "More analytics".

Steps:
1. **`DailyBrief` composer** (pure; `analytics/domain/daily_brief/`, split into files):
   - **Inputs:** `SleepIntelligenceReport` and the check-in; `MuscleRecoveryV3` and `CnsTrends`; today's nutrition intake vs targets; today's planned workout (programs); weight series and goal; e1RM per top lift; resting HR series.
   - Each input is optional, and **a call is left out if its data is missing**. Never write "0 g protein" for someone who hasn't logged food.
   - **Outputs:**
     - `subject` (one of the calls, or a win, by priority);
     - `calls[3]` = `{domain, verdict, line, action}`;
     - `expectations`;
     - `wins[]`;
     - `trends[]`.
2. **Expectations must be honest.** Every number comes from a deterministic formula with a stated minimum of data.
   - "Tomorrow, legs ~75%": project recovery forward with `MuscleRecoveryV3`. Check whether it already supports a future time; if not, add a pure projection.
   - "In 4 weeks −1.6 kg": the slope of the weight trend. Reuse the adaptive-TDEE / weight-trend code if Phase 28 shipped it.
   - "Bench +2.5 kg": the slope of e1RM.
   - Hide a line when there are fewer than 3 weeks of data. Label it "Estimate from your last N weeks".
3. **Actions.** The house rule applies (D11): anything that changes the user's plan asks for confirmation.
   - Sleep: "Remind me at 22:15" (a bedtime local notification) until Phase 8 adds "Set alarm".
   - Food: open Food with the protein gap pre-filled or suggested.
   - Workout: "Swap to upper day". Check what `programs` / `day_detail_sheet.dart` can already do (move or swap a day). If there is no swap, the action opens the planned workout with the suggestion.
4. **Wins detectors** (pure, each with a minimum, max 4 shown): protein streak, logging streak, bedtime-before-midnight count, new best e1RM, best sleep-score week.
5. **Trends:**
   - weight (toward the goal weight from the profile), the top 2 lifts' e1RM (up is good), sleep average (toward the need), protein average (toward the target), resting HR (down is good).
   - Flat means the change is under 1% over the range.
   - Detail page: chips for the trend, 4 weeks / 3 months / 1 year, a dashed "if you keep this up" forecast and "goal by" date. Draw with `fl_chart`, which is already a dependency.
6. **"See the numbers"** page: every card that exists today, grouped as Training / Sleep / Food / Body / How they connect, with Labs at the bottom. Move the cards, don't rewrite them:
   - `MuscleLoadCard`, `RecoveryDetailCard`, `CnsTrendCard`;
   - `_OneRmCard`, `_BalanceCard`, `_TonnageCard`, `_SleepVsRpeCard`, `_HrVsTonnageCard` (these are in `insights_view/` part files).
7. **Story (static v1):**
   - The subject's 4 cards: what's going on / why / what it means / do this.
   - Templates per subject type (recovery, sleep debt, protein gap, a win), filled from `DailyBrief`.
   - Reached from the Insights hero. The notification comes in Phase 6.
8. **Where Insights lives:** the rail tool (exists), plus an entry card on Home. Moving it to the top of Home is an open question (below).

**Tests:** `DailyBrief` with fixtures for full data, no food logged, no watch, and a brand-new user; wins detectors; trend direction and "flat"; the forecast is hidden with little data.

**On the phone:**
- Insights opens on today's subject.
- The three calls match the real day.
- The buttons do what they say.
- Trends move with the ranges.
- Every old chart is reachable under "See the numbers".

### As built (2026-12-14)

Merged into `master` on 2026-12-14, after the founder tried the build on iPhone.

- **Composer** in `analytics/domain/daily_brief/`, fed by `analytics/application/daily_brief_providers.dart`. A call, line, win or trend without data is left out. A brand-new account sees one card saying what to log.
- **One pace:** "If all three go well" reads the same four weeks as the Trends page, so both give the same goal date. A forecast needs three weeks.
- **Swap:** `programs/domain/day_swap_planner.dart` plans it, `applyUpperDaySwap` writes it in one transaction and writes nothing if the schedule changed since the list was shown. "Upper day" means the session is named Upper, or trains both push and pull with few legs, so a push/pull/legs plan has none and the call opens today's workout instead. Sessions that share a day move together.
- **Bedtime reminder:** a local notification 30 minutes before the suggested bedtime (notification id 4102). No native change. Tapping it opens Sleep.
- **See the numbers:** `insights_trends_view.dart` (`/insights/trends`): one trend in detail, then every card Insights had, plus links to Sleep, the food stats and measurements. The two chart titles that overflowed on narrow screens now wrap.
- **Not built:** board 9's "Today's stories" row and its date picker. The story is static (four cards); its notification comes in Phase 6.

---

## Phase 6: One coach list, the story notification and the Home line (~3 days)

**Goal:** sleep, Hercul, Labs (and fasting where it applies) all feed **one ranked list**.
- Top 1 → the day's subject, the notification and the Home coach line.
- Top 3 → Today's call.
- The app speaks with one voice.

Steps:
1. **`CoachItem`** (pure, `lib/features/hercul/domain/coach_item.dart`, or a new `coach` feature if `hercul/` gets crowded):
   - Fields: `id, domain, kind (warning|tip|win|subject), priority, certainty, headline, body, action?, cooldownKey`.
   - Adapters:
     - `SleepInsight` → `CoachItem`;
     - `HerculMessage` → `CoachItem` (it already has `HerculCta`);
     - Labs experiment verdicts and findings → `CoachItem`;
     - `DailyBrief` wins → `CoachItem`.
2. **Ranker:**
   - Order by priority × certainty.
   - Domain variety (reuse `HerculEngine.evaluate`'s one-per-domain rule).
   - Cooldowns use the Hercul cooldown log that already exists; find where `lastFiredAt` is stored.
   - Max 3 a day (D7).
3. **Notifications:**
   - **Merge with the check-in** so there is one morning ping, not two: after the user rates the night (or taps the notification), the story opens.
   - If the check-in is off, the subject notification goes out on its own at the usual wake time + 30 min.
4. **Home:** one coach line at the top, with the top item and its action button. It replaces `HerculInsightsCard`'s place, or that card becomes the line.
5. **Tone:** keep `HerculTone.normal` / `honest`. No new tones.
6. `hercul/domain/hercul_assessment.dart` has **1339 lines** (limit 600). Split it with `part` files **before** editing it, in its own commit, with no change in behaviour.
7. **Optional, ask first:** let AI rewrite the top item in the coach voice through `gemini-analyze`.
   - It would need its own request kind and its own `limitForKind`, and falls back to the deterministic copy.
   - Edge Functions are deployed by hand: download the live source and compare before deploying.

**Tests:** each adapter; the ranker (variety, cooldown, max 3); one morning notification, not two.

**On the phone:**
- One morning notification.
- The story opens after the rating.
- The Home line shows the same subject as Insights.
- No message repeats inside its cooldown.

### As built (2026-12-18)

On `feature/sleep-p6-coach`, not merged until the phone check.

- **New `coach` feature** (`lib/features/coach/`). `CoachItem` plus four adapters: the daily brief (subject, three calls, wins), sleep findings, Hercul messages, Labs findings and finished experiments. `CoachRanker` sorts by priority × certainty (measured 1, pattern 0.8, early sign 0.5), keeps one per domain, and caps at three. `CoachDay` takes the top item as the subject and ranks the rest for Today's call.
- **Today's call keeps D4's three slots** (sleep, food, training). The ranker picks the best item for each slot, so a Hercul or sleep message can take the training slot from the brief's workout call. Body and Labs items can only be the subject. "If all three go well" shows only while every call it counts on is on the page.
- **The brief's subject ranks 92–95**, so the four-card story leads unless something bigger turns up (a persistent strain finding is 100, a finished sleep trial 95). When the top item has no story, the Insights hero shows it with its own button, and the Home line and notification open Insights instead of the story.
- **Left out of the sleep adapter:** the debt and last-night findings, because the brief's sleep call and subject already say them.
- **Cooldowns** use the Hercul message log (`hercul_message_log`, local only). An item shown today stays all day, so Home and Insights agree; one shown on an earlier day is quiet until its cooldown passes. Hercul items are logged as `hercul:<ruleId>`, so the Hercul report doesn't hide what the coach showed. The Home line records the subject; Insights records the subject and the calls.
- **One morning ping:** with the check-in on it is the only notification, and once the night is rated from the notification's sheet the story opens. New setting **Morning story** (default on): with the check-in off, a "Today's story is ready" notification goes out on its own at the same chosen time, not +30 min (the user already picks the time). Its text never names the subject: it is set up to 7 days ahead, and the story is worked out when opened.
- **Not covered:** Great / Okay / Rough on the notification save without opening the app, so no story opens after them. Today's subject is on the Home line the next time the app opens.
- **Home:** the line replaces the Insights entry card at the top of Home (the card comes back when there is nothing to say). `HerculInsightsCard` lives at the top of Labs, not Home, and is unchanged.
- **Not done:** `hercul_assessment.dart` was not edited, so it was not split. Step 7 (AI rewrite) is not built; open question 4 is still open, and nothing here needs it.

---

## Phase 7: Animations (~1–2 days)

Every animation has to explain something (canvas discussion). The list:

1. **Ring draws the night:** stages fill around the clock in the order they happened, then the score counts up and the verdict fades in. ~1.2 s, **only on the first open of the day** (prefs flag); after that the screen opens instantly.
2. **Scrubbing the timeline:** drag along the night and a playhead shows "03:10 · Deep · HR 48"; the ring highlights.
3. **Tap a stage tile:** its segments pulse in the ring.
4. **Range dots slide into place.** A value outside the range overshoots and settles at the edge, turning orange.
5. **HRV explainer:** a heartbeat line with uneven gaps.
6. **Check-in face** morphs between 1 and 5 (the mouth curve from Phase 3). After saving, the felt and measured bars slide together.
7. **"Apply to workout":** the workout card animates from 4 sets to 3.
8. **Sleep debt water level**, staggered week bars, two-bar pattern growth.
9. **Wind-down mode:** the only loop, a slow breathing circle.

**Rules:**
- Max ~1.5 s.
- Animate transforms and opacity only.
- Respect `MediaQuery.disableAnimations` (show the end state).
- Haptics only on snaps and on save.
- No typing effects, no confetti.

**Tests:** widget tests pump to the end state; reduced motion renders the end state immediately; the first-open flag works.

**On the phone:** the ring draws once a day; with iOS Reduce Motion on, nothing animates.

### As built (2026-12-18)

On `feature/sleep-p7-animations`, not merged until the phone check.

- **Shared pieces:** `HxReveal` (a 0 → 1 value, played once, with an optional delay), `HxGrow` (grows from an edge) and `HxPopIn` live in `design_system/components/hx_reveal.dart`; `HxMotion.scaled` gives implicit animations a zero duration. All of them ask `HxMotion.isReduced`, which reads both `disableAnimations` and iOS Reduce Motion (iOS sets only the second), and show the end state on the first frame.
- **Ring (1):** on the first open of each day the stages fill round the clock in order, then the score counts up and the verdict fades in (1.3 s). The day is remembered in `sleep_ring_drawn_v1` (`SleepIntroStore`, this device only). The ring does not draw again on that day, when stepping between days, or with Reduce Motion on (the day is then left unspent, so turning Reduce Motion off still gets one draw).
- **Scrub (2):** a finger on the timeline puts a playhead on it and the card's title row reads "03:10 · Deep"; the ring marks the moment and dims the other stretches. A selection haptic marks each stretch the finger enters. **Heart rate:** the app keeps only the night's summary, so the first touch of the timeline asks the health store for the night's readings (`HealthService.readNightHeartRate`, `nightHeartRateProvider`) and the readout gains " · HR 48" when a reading lies within 10 minutes. Nothing is read until the first touch; with no grant or no reading the readout stays "03:10 · Deep".
- **Stage tiles (3):** a tap dims the other stages on the ring for 0.7 s and brings the tapped one forward. No haptic.
- **Range dots (4):** the dot slides in from the start of the track (0.7 s). An out-of-range value overshoots, settles and fades to the orange dot (two stacked dots, so only opacity changes). A new value slides from where the dot was.
- **HRV explainer (5):** the line draws left to right in 1.2 s with a pen dot at its tip. It is the Why? sheet's explainer, so it plays when the sheet opens.
- **Check-in (6):** a larger face above the five bends its mouth and fades its colour into the picked rating (0.3 s); a new pick gives a selection haptic and saving a medium one. After saving, the felt and measured bars grow together. They are two bars (felt out of 5, the watch's score out of 100) that grow from the left at the same pace, not two that slide from opposite ends.
- **Week (8):** the debt card's meter is a bar, so it fills from the left rather than rising like water; the week's rings pop in in turn. The night bars rise 40 ms apart, oldest first. The two bars of a pattern grow with the second just after the first.
- **Day stepping:** already slid since `62377fb9` (it landed minutes after the Phase 4 note was written). Nothing changed; `sleep_day_stepping_test.dart` covers it, and a new test checks the ring does not redraw on a step.
- **Not built here, because the screens did not exist (built afterwards, see "As built (2026-12-19)" below):** item 7 ("Apply to workout" turns 4 sets into 3) and item 9 (the wind-down breathing circle). The training sheet shows the suggestion ("-15% sets") but has no apply button, and the wind-down is a notification only (Phase 8 step 5). Both need a screen before they can be animated; the breathing circle would be the app's only loop.
- **Animation of layout properties:** none. The bars and dots use `Transform` and `Opacity`; the ring, the pen dot and the playhead are painted, and no widget changes size.

### As built (2026-12-19): the two screens Phase 7 left

Both are on their own branch, cut from `feature/sleep-p7-animations` (Phase 7 is not merged yet, and these need `HxReveal`, `HxMotion.isReduced` and `HxMotion.scaled` from it). Neither is merged or pushed. They are independent: a trial merge of the two had no conflicts, and the full suite passed on it (5,624 passed, 9 skipped).

**Wind-down (item 9)**: `feature/sleep-wind-down`.
- `AppRoutes.sleepWindDown` (`/sleep/wind-down`) opens `SleepWindDownView`: a title, one breathing circle, and "I'm done". It reads no provider and saves nothing, so there is no haptic, typing effect or confetti.
- The breath is `BreathingCycle` (`sleep/domain/breathing_cycle.dart`): 4 s in, 6 s out, a cosine ease at both turns. `SleepBreathingGuide` draws it by moving one `Transform.scale` and one `Opacity`, so nothing is laid out again. The cue under the circle reads "Breathe in" / "Breathe out".
- It is the app's only loop and it stops three ways: the controller is disposed when the screen is left, it is stopped when the app leaves the foreground (and restarted on return), and Reduce Motion never starts it. Reduce Motion shows a still circle and the text "In for 4, out for 6".
- **Entry points:** a "Wind down" button on the Tonight card, and the "Time to wind down" reminder (id 4102). The reminder had reused the evening outlook's payload, which opens the Sleep page, so it now carries `sleep_wind_down`. `WorkoutNotificationService.dispatchSleepWindDownPayload` routes the tap, `_openSleepWindDown` in `app.dart` puts Sleep underneath and pushes the screen (also from a cold start), and "I'm done" pops back to it (or to Sleep when it was the first screen). Reminders already scheduled before this build still open the Sleep page.
- The route is not in `nativeOnlyRoutes`: it needs no plugin, so it works on the web build too.

**Apply to workout (item 7)**: `feature/sleep-apply-to-workout`.
- **Which machinery:** `WeeklyAdaptationRepository.proposeForLowRecovery` and `accept` (`AdaptationProposals` / `AdaptationOverrides`), the same recovery adjustment the start-workout offer writes. It was chosen over `TrainingCoachingOverrides` because that table hangs off a coaching proposal built from observed behaviour (a `CoachingSignal`, a fingerprint and a trial), which a sleep suggestion is not. The override is read before the program and template, so the template is never written, and there is no schema change.
- **New in the repository** (`_recovery_adjustment.part.dart`, no new tables): `recoveryAdjustmentState` (the session's working sets, whether it can still change, which accepted adjustment is in force), `rowChanges` (which exercises lose sets), and `undoRecoveryAdjustment`. Undo runs in one transaction: it tombstones the override and marks the proposal `expired`, so the resolver reads the program again and Apply is offered again. It refuses once the workout has been started, and a second Undo is harmless.
- **The reducer is the existing one**, by the founder's decision (2026-12-19): an accessory or isolation exercise gets `floor(sets × factor)` (4 sets at 0.85 become 3), a compound lift is capped at 2 sets, anything else is unchanged. That is not "one set less per exercise", so the Sleep wording changed to "Good sleep, but short: fewer sets today" (headline and verdict), and the sheet shows the real numbers. `brief_calls.dart` (Insights) said the old thing until "Apply on Insights' Today's call" below.
- **On the page:** `SleepApplyToWorkout` sits under the headline of the training card. It shows today's session and its working sets with an Apply button when the night asks for a lighter session (`volumeFactor` 0.85 or 0.75) and the session is a planned program session that has not started. Apply opens `SleepApplySheet` ("Lighter session today?"): each exercise before and after (Squat 4 → 2), the whole session before and after, and "Only today's session changes. Your program and templates stay as they are, and you can undo this." Confirming writes the change, gives a medium haptic, and the count swaps ("8 sets" lifts away, "5 sets" settles in, 0.45 s, a transform and an opacity). Once applied the card reads "<session> · lighter today" with Undo. Reduce Motion shows the end state at once. "Not now" writes nothing.
- **Not built:** Apply on the Home launcher card (Insights' "Today's call" got it afterwards, see below) (the animation lives on the Sleep page's card, because that is where the change is made); a one-off session with no program is not offered Apply, because the adjustment layer works on program sessions; an applied card that is reopened later shows only the new count, not the old one.


### As built (2026-12-19): Apply on Insights' "Today's call"

Branch `feature/insights-apply-lighter`, cut from master `d11b0d18`. No reducer, schema or Sleep-page behaviour changed.

- **Shared, not copied.** The Sleep machinery moved to `features/programs`: `LighterSessionController` and `LighterSessionPreview` (`programs/application/lighter_session.dart`, was `SleepApplyController` / `SleepApplyPreview`), `LighterSessionSheet` (`programs/presentation/sheets/`, was `SleepApplySheet`, moved with `git mv`) and one flow, `offerLighterSession` / `undoLighterSession` (`lighter_session_flow.dart`), which the Sleep card and the Insights button both call. The session state is now a family provider, `lighterSessionStateProvider(scheduleId)`; `sleepWorkoutAdjustmentProvider` reads it, so Apply and Undo still refresh the Sleep card. `preview()` takes a volume factor and a reason instead of the Sleep impact, and `undo()` takes the session state. `setsLabel` (`programs/domain/recovery_adjustment.dart`) is the one "4 sets" formatter; `SleepSetsSwap.label` calls it.
- **The brief.** A new `ApplyLighter` action (`brief_models.dart`) carries the schedule id, the factor (`lighterSessionVolumeFactor`, 0.75: the factor the recovery adjustment already uses for poorly recovered muscles), the reason the sheet opens with, and the `OpenPlanned` fallback. `workoutCall` returns it for the two "go easier" calls (tired legs on a leg day with no upper day to swap to, tired upper body on an upper day). The swap call, the built-up-load call ("Go lighter today") and every other call are unchanged.
- **The button.** `ApplyLighterButton` (`analytics/presentation/widgets/`), reached through `BriefActionButton`. For a planned program session that has not started it reads "Make it lighter" and opens the same sheet as Sleep ("Lighter session today?", each exercise before and after, "Only today's session changes..."). Once applied it reads "Undo lighter session". While the state loads it shows the same label, disabled, so it does not change under a finger. For a session with no program, or one that has started, it is the plain "Open workout" it was before.
- **The words.** "Do one set less per exercise" (two places) became "Do fewer sets today, and keep your main lifts to two." That is what the reducer does (accessories get `floor(sets x 0.75)`, a compound lift is capped at 2) without a claim of a measured effect. The sheet's reason reads "Legs are 47% recovered, so today gets fewer sets."
- **Not built:** the Home launcher card version. The built-up-load call ("Go lighter today") keeps "Open workout": it has its own, stricter factor in the start-workout offer (0.5 for a deload), and offering Apply there needs a decision on which factor the button means. The call card does not turn to "Sorted" once applied (the brief does not know the session was changed), so Undo stays on it.

### As built (2026-12-19): the sleep day rolls over at 04:00, not at midnight

On `fix/sleep-day-cutoff`. Found on the phone: at 00:01 the Sleep page switched to the new calendar date, the Tonight card (and with it the Wind down button) disappeared, and the page asked about a night that had not happened. The page, the outlook and the check-in all compared `dateIso(now)` with a night, and the outlook also required `hour >= 15`, so after midnight it was neither tonight nor this morning.

- **One definition:** `sleepDayFor(now, lastSleep:, cutoffHour: 4, eveningFromHour: 15)` in `sleep/domain/sleep_day.dart` (plain Dart). It returns a `SleepDay` (the date and a phase, evening or morning). Before the cut-off it is still the previous date's evening. The morning starts at 04:00, or earlier once a night's sleep has ended (a sleep of at least 3 h, ended after midnight and by now; a nap does not count). The evening starts again at 15:00, the same constant as the outlook (`SleepIntelligenceParams.outlookFromHour`). Wall-clock maths only (`dateOnly`, `addDays`), so both DST nights are ordinary evenings.
- **One provider:** `sleepDayProvider` (`sleep_providers.dart`) feeds `sleepDayFor` from `clockProvider` and the sleep record filed under the calendar date. It re-reads at midnight, 04:00, 15:00 and the moment the last sleep ends, and tells listeners only when the day really changed. It is not auto-disposed: one clock for the app. `selectedSleepDateProvider` follows it.
- **Callers moved onto it:** the Sleep page (`isToday`, the ring's "first open of the day", the trend and wake-pattern cards, stepping to Today), `sleepIntelligenceProvider` (the outlook exists for the sleep day's evening, trial progress, tomorrow's usual wake), `tonightExposuresProvider` (the evening's date: its food and training), `usualBedtimeTonight` (now takes the evening's date), the outlook notification scheduler, a trial's start date, the Coach list's sleep item, the daily brief's sleep call (last night, bed by, the bedtime reminder's date), and Apply to workout (`sleepDayWorkoutProvider`: the sleep day's session, so at 00:30 it is still the evening's session).
- **Wind down:** the button lives on the Tonight card, which now stays through the whole evening and after midnight until the morning starts. The bedtime reminder opens the same route and has no date gate; nothing about it changed.
- **Left on the calendar day, on purpose:** the Home launcher card and the home-screen widgets (`todaysScheduledWorkoutProvider`, `todaySleepProvider`), and the morning check-in notification, which is scheduled for calendar mornings and was already right at 00:30. Between 00:00 and 04:00 Home can therefore show the new date's session while Sleep is still on the evening.
- **Known rough edge:** the bed-by line reads the usual wake time tomorrow, so at 00:30 it can say "Aim for bed by 23:05", a time already gone. It is honest, and the card still has to be there for Wind down.
- **Tests:** `sleep_day_test.dart` (23:59, 00:01, 03:59, 04:00, 04:01, a 02:00 wake, naps, both DST nights, month and year ends), `sleep_day_provider_test.dart` (the real database: a sleep that ended at 02:00, the outlook at 00:01 / 00:30 / 03:59 / 04:01; fake time: the flips at 04:00 and 15:00, no change across midnight), `sleep_day_page_test.dart` (the Tonight card and Wind down at 00:01, 00:30 and 03:59, no "Good morning", and none of it at 04:01). Tests that build their own container pin the day with `fixedSleepDayAt` (`test/support/fixed_sleep_day.dart`); the real provider needs a database and keeps a timer.
- **No schema change.** Info.plist, AndroidManifest, Podfile and entitlements are untouched.

### As built (2026-12-19) — Last night and Tonight

Sleep opens with Last night until 18:00 local time, then puts Tonight first until the next sleep day starts at 04:00 or an earlier qualifying wake. The outlook still starts at 15:00. The header names the leading night and its date range. Both sections stay on the page. Swipe right from Tonight or tap the left arrow to bring Last night to the top without changing the wake date. The next step goes into history, where “Back to last night” returns to the current sleep day. Wind down and the wake controls on supported phones remain available with a hidden or missing outlook. The morning note explains that wake times count from now and can fall later the same day. The existing `tonight` preference controls the outlook in its own group. All other card choices stay in place, including the retrospective tags for the evening before the selected sleep.

**Follow-up (2026-12-20):** the 18:00 switch used to cut to Tonight with no animation, even for someone reading last night. It now slides in like a swipe, and it does nothing once the person has chosen a section (an arrow, a swipe, "Back to last night", or a tap into history). Resuming the app after 18:00 still lands on Tonight. Tests: `sleep_day_page_test.dart`.

---

## Phase 8: The alarm (hardest, ~3–4 days plus testing on the device)

**Goal:** inside Sleep:
- **Recommended:** "You need ~7h 10m, fall asleep in ~15 min, leg day 07:30 → bed 23:05, alarm 06:30". Shown on a chart of sleep cycles.
- **Set your own, with feedback:** "07:00 cuts your last cycle; 06:40 or 07:25 fits better".
- Wind-down reminder 45 min before bed.
- Stopping the alarm opens the check-in.

### Verified 2026-12-14 (Context7: Apple AlarmKit docs and `flutter_alarmkit`)
- **AlarmKit is iOS 26.0+ only**:
  - `AlarmManager.requestAuthorization()`;
  - `Alarm.Schedule.fixed(Date)` for a one-shot alarm.
- **`NSAlarmKitUsageDescription` must be in `Info.plist`.** If it is missing or empty, apps can't schedule alarms.
- **Flutter plugin `flutter_alarmkit`:**
  - API: `requestAuthorization()`, `scheduleOneShotAlarm(timestamp: <ms since epoch as double>, label: …)`, `cancelAlarm`, `stopAlarm`.
  - Errors: `PlatformException` with codes `UNSUPPORTED_VERSION` (below iOS 26), `NOT_AUTHORIZED`, `SCHEDULE_ERROR`, `BAD_ARGS`.
  - Its install guide also adds `NSSupportsLiveActivities`, a Bonjour / local-network entry with `NSLocalNetworkUsageDescription`, and a scene manifest to `Info.plist`.
  - **A local-network prompt would be strange for an alarm.** Find out which of these are really needed.
  - If the plugin needs them, write a small platform channel in our own Swift around `AlarmManager` instead.
- The app's iOS floor is **15.5** (`ios/Podfile`). Below iOS 26, fall back to a local notification with sound at alarm time. **It does not ring through silent mode.** The UI says so plainly.

### Not verified yet (do it first in the phase)
- **Android:**
  - `AlarmManager.setAlarmClock` and the exact-alarm permission story (`SCHEDULE_EXACT_ALARM` / `USE_EXACT_ALARM`) on current Android versions;
  - whether a Flutter package covers it, or a small Kotlin channel is cleaner.
- Can AlarmKit's stop/secondary button open the app on a deep link (alarm stopped → check-in)?
- Can the bundled `flutter_local_notifications` 18.x do the iOS < 26 fallback with a custom sound?

### Steps
1. **`WakeTimeRecommender`** (pure, tests first):
   - Inputs:
     - sleep need (from the score engine or the goal) and current debt;
     - **the user's own time to fall asleep**, measured from bedtime to the first non-awake segment in `SleepSegments` (median of the last 14 nights, default 15 min);
     - cycle length 90 min (personal estimate later);
     - tomorrow's first fixed event (planned workout time; `device_calendar` is already a dependency, but reading the calendar needs consent, so make it optional).
   - Output: `bedtime`, `alarm`, `cycles[]`, and feedback for a time the user picks.
2. **UI** in the Sleep tab "Tonight" card:
   - toggle Recommended / My own;
   - a time picker with cycle waves;
   - a handle that snaps to cycle ends, with a haptic on each snap;
   - mid-cycle shows orange with the feedback line.
3. **Platform layer:** `lib/services/platform/alarm_service.dart` (interface) with an iOS 26 AlarmKit implementation, an iOS < 26 notification fallback and Android. The choice goes through `PlatformCapabilities`.
4. **Permission screen:** iPhone rules from `CLAUDE.md`, one "Continue" button that always opens the system prompt (no Allow / Not now / Skip). `test/permission_wording_guard_test.dart` must pass. A refusal never blocks the user.
5. **Wind-down reminder:** a local notification 45 min before the recommended bedtime, using the existing scheduler pattern.
6. **Escalation:** `Info.plist` (`NSAlarmKitUsageDescription` and whatever else proves necessary), any `AndroidManifest.xml` permission, and a new native dependency. **Founder approval before touching them.**

**Tests:** recommender tables (short need, big debt, early training, user-picked times on and off cycle ends); the platform choice; the fallback path; the permission wording guard.

**On the phone (iOS 26):**
- An alarm set for 2 minutes ahead rings **with the phone on silent**.
- Stopping it opens the check-in.
- The wind-down notification arrives.

**On an older iOS or Android, if available:** the fallback behaves as the UI said it would.

### As built (2026-12-19)

Branch `feature/sleep-p8-alarm`. No schema change: the alarm the person set lives in `SharedPreferences` (`wake_alarm_v1`), on this device only.

**Answers to the "not verified yet" list** (Context7 and the iOS 26.5 SDK interface):
- **Android:** `flutter_local_notifications` 18.0.1 already has `AndroidScheduleMode.alarmClock` (`AlarmManagerCompat.setAlarmClock`), the alarm audio usage and the alarm category. No Kotlin and no new dependency. `AndroidManifest.xml` already declared `SCHEDULE_EXACT_ALARM` and `USE_EXACT_ALARM`, so it is untouched. Google Play may ask for a declaration of `USE_EXACT_ALARM` at store submission.
- **AlarmKit and the app:** `AlarmManager.AlarmConfiguration.alarm` takes a `stopIntent` and a `secondaryIntent`, both `LiveActivityIntent`. The same intent (`openAppWhenRun = true`) is passed to both, so Stop and the Open button each bring the app forward. Whether Stop really opens the app on a locked phone is not documented: it is the first thing to check on the device.
- **`flutter_alarmkit` was not used.** It needs a Widget Extension target, `NSSupportsLiveActivities`, Bonjour and local-network keys, a scene manifest and AppDelegate patching. `ios/Runner/AlarmKitBridge.swift` is a small channel of our own instead (`herculex/alarmkit`: `isSupported`, `authorizationStatus`, `requestAuthorization`, `schedule`, `cancel`, `takeOpenedPayload`).
- **Native changes (approved by the founder):** `NSAlarmKitUsageDescription` in `Info.plist`, `AlarmKitBridge.swift` in `project.pbxproj`, and one `attach` line in `AppDelegate.swift`. The Podfile, entitlements, `AndroidManifest.xml` and the drift `schemaVersion` were not touched.

**Open question 5, answered by the founder (2026-12-19): option B.** Below iOS 26 the recommended time is shown everywhere, and what is set is a notification called "Reminder", with the line "Won't ring if your phone is on silent. Set a clock alarm too."

**What was built**
- **`WakeTimeRecommender`** (`sleep/domain/wake_time_recommender.dart`, pure): cycle 90 min, shortfall tolerance 30 min, cycles `ceil((need - 30) / 90)` clamped to 3..7, debt repaid by at most 1 h (the same rule as `suggestedBedtime`), bedtime floored to 5 min. The alarm is the end of the last cycle at or before `wakeBy`, which is the earlier of (first session start - 60 min) and the usual wake. A time within 10 min of a cycle end counts as fitting. `wakeFeedback` says whether a picked time fits, cuts a cycle, is under the goal, or is later than the deadline; a "later" alternative past the deadline is never offered.
- **Fall-asleep time** (`sleep_latency.dart`): the median wait to the first non-awake segment over the newest 14 nights, at least 3 usable nights, else 15 min; waits over 90 min are dropped; clamped to 5..60.
- **Platform layer** (`services/platform/`): `AlarmService` with `AlarmKitAlarmService`, `NotificationAlarmService` (id 4120, channel `wake_alarm`; on Android `alarmClock` with an `inexactAllowWhileIdle` fallback, insistent, alarm sound) and `PlatformAlarmService`, which picks AlarmKit when iOS reports support. `PlatformCapabilities.hasWakeAlarm` hides the card where there is no alarm.
- **The card** (`SleepWakeAlarmCard`, `SleepCycleWaves`, `SleepAlarmAccessSheet`) sits directly under the Tonight card in the same layout slot. Recommended / My own, a draggable cycle picker that snaps to cycle ends with one haptic per new cycle, a feedback line (warning colour when it cuts a cycle), a wind-down checkbox that is off until ticked, and a "Set alarm" button. Nothing is set until it is pressed. A refusal sets nothing and changes nothing else. "Take it back" cancels the alarm and its reminder. The access screen is one "Continue" button that always opens the system prompt.
- **The wind-down reminder** is 45 min before the bedtime, id 4101 (the existing one), only when the box is ticked.
- **Check-in:** the alarm carries `sleepCheckInPayload(<wake morning>)`. On iOS 26 the native side keeps it when the alarm is stopped, and `app.dart` pulls it with `takeOpenedPayload` on launch and on resume (`_drainOpenedAlarm`), which opens the existing check-in. On the notification paths the existing `SleepCheckInTaps` dispatch does it.

**Checks:** whole suite 5,840 passed, 9 skipped; `dart analyze` at the 171 baseline (0 in the new files); `check_structure` at 62. The iOS release build compiles `AlarmKitBridge.swift` (iOS 26.0 and 26.1 forms of the alert) and carries the plist key; the Supabase check prints 0.

**Not built / differs from the plan**
- **The calendar input** (step 1, optional) is left out: the first fixed event is the first planned session of tomorrow.
- The alarm card is a separate card under Tonight, not inside it.
- **Not run on a device:** the AlarmKit ring on silent, Stop opening the check-in, and everything on Android and on iOS below 26. The Android insistent flag and `alarmClock` behaviour are from the plugin source and docs only.
- ~~The first fixed event is the earliest session of tomorrow that has a start time and is not done, skipped or moved; a session with no time counts as no event.~~ See the calendar paragraph below.

### As built (2026-12-20): the calendar as the alarm's first fixed event

Branch `feature/alarm-calendar-event`. No schema, plist, manifest or plugin change: `device_calendar` and the calendar keys were already there.

- **Rule** (`sleep/domain/calendar_first_event.dart`, pure): the earliest timed event on tomorrow's date. Not used: all-day events, events that began earlier or run past midnight, declined and cancelled ones, Herculex's own (the workout sync's calendar or its `[herculex_` marker), one with no start, one that starts before 04:00, and one that has already started. Wall-clock fields, so a 07:30 event is 07:30 on both daylight-saving days. `earlierFirstEvent` takes the earlier of that and tomorrow's first session; a tie goes to the session.
- **Reading** (`sleep/data/device_calendar_events_source.dart`): read-only, all calendars on the phone. A `CalendarSlot` has no title, so nothing about what an event is leaves the plugin call. It never asks: `canRead` is the plugin's own read-and-write answer, so a write-only grant (what the workout sync needs on iPhone) counts as no. A failed read is no event, logged by exception type only.
- **On the card:** the recommender has a new anchor, `WakeAnchorKind.calendarEvent`. The why-line reads "The alarm is an hour before your first calendar event tomorrow." (no title, no time) and the late-pick warning names the calendar event. With no consent nothing changes at all.
- **Not built:** an "also use my calendar" screen. The calendar is used only when full access was already granted elsewhere (Settings, calendar sync). Whether to add a screen in front of the system prompt is the founder's call.
- **Tests:** `calendar_first_event_test.dart` (no events, all-day, two events in either order, declined/cancelled/own, no start, another day, past midnight, 00:30 and 03:59, already started, both DST days, session versus event, tie), `wake_alarm_calendar_test.dart` (consent false: asked once and never read; earliest event; no phone calendar; a failing read; the plugin's read-only permission call), plus the copy tests.


---

## Open questions for the founder (answer before the phase that needs them)

1. **Phase 3:** answered 2026-12-14: the user sets the time, default 09:00, noon at the latest.
2. **Phase 5:** answered 2026-12-14: Insights stays its own page, with one entry card on Home and one in Labs.
3. **Phase 5:** answered 2026-12-14: yes, after one confirm that lists every move. The next upper day comes to today, the leg day moves to tomorrow, and the sessions after it shift up to the first free day (a rest day counts as free). Never two sessions on one day, never a dropped one; completed and skipped sessions stay.
4. **Phase 6:** should AI rewrite the top coach item into the coach voice, or stay deterministic for now?
5. **Phase 8:** answered 2026-12-19: ship the fallback with a clear note (option B), not hide the alarm on older iOS.

## Size at a glance

| Phase | What | Rough size | Schema change |
|---|---|---|---|
| 1 | Wording fixes, contradictions | ½–1 day | no |
| 2 | Sleep tab | ~1 day | no |
| 3 | Morning check-in | 1½–2 days | no (prefs) |
| 4 | New Sleep page (+ ranges, gaps, regularity, card order) | 3–4 days | no |
| 5 | Insights page | ~3 days | no |
| 6 | One coach list, notification, Home line | ~3 days | no |
| 7 | Animations | 1–2 days | no |
| 8 | Alarm | 3–4 days + device | no (native + plist, escalation) |
