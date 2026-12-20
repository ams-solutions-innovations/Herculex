# Todoist feedback batch: plan (2026-12-20)

Source: the founder's bug and annoyance tasks in Todoist "💪🏻Herculex" (18–20 Dec),
the founder's answers on 20 Dec, and a read-only look at the code.
One wave per chat. Each item: what the founder wants, what the code does today, the fix, and the size.

Sizes: **S** ≤ ½ day · **M** 1–2 days · **L** 3+ days.

---

## Wave 1: quick wins for daily use (S)

### 1.1 Fasting: edit when a fast ended · S–M
- **Want:** after ending a fast through a template/schedule, change the real end time. Also go back later and fix it.
- **Today:** `FastingRepository.endSession` stamps `now` (or the scheduled time). The history details sheet (`fasting_history.dart` `_showHistoryDetails`) shows Started/Ended read-only. The only edits are `updateSessionStartTime` and `updateSessionTarget`; nothing writes `endedAt` after the fact except `updateSessionCompletion`.
- **Fix:**
  - Add `updateSessionTimes(id, {startedAt, endedAt})` with validation: end after start, not in the future, no overlap with the next session.
  - Make Started and Ended tappable in the details sheet (date + time picker).
  - The end-fast dialog gets an "Ended at" row, defaulting to now.
  - Re-run the scheduler/notifications after an edit, as `end_fast_dialog.dart` already does.
- **Tests:** repository validation, plus a widget test for the edit flow.

### 1.2 Sleep: the answer stays visible and editable for that day · S–M
- **Want:** after submitting the morning answers, "your answer" stays on the page and can be edited all day, also after the hour passes.
- **Today:** `SleepCheckInCard` returns `SizedBox.shrink()` once `day.checkIn != null` (line 27). It is only built when `night.isToday` (`sleep_tracking_view.dart:298`).
- **Fix:** when answered, show the answered state from `sleep_check_in_result.dart` with an Edit action. The action opens `SleepCheckInSheet` prefilled; saving overwrites the stored answer. Keep it editable for the whole sleep day (`sleep_day.dart` cutoff), and editable on past nights when opened from history.
- **Check:** felt-vs-measured and Insights read the edited value. No cache of the old answer.

### 1.3 Sleep page animation on every visit · S
- **Want:** the ring/intro plays every time the Sleep page opens.
- **Today:** `SleepIntroStore.shouldPlayOn(dayIso)` gates it to once a day.
- **Fix:** play on every visit, i.e. each time the tab becomes active, not every rebuild. Reduce Motion still skips it. Retire or repurpose the store.

### 1.4 Day/night switch animation · S
- **Want:** an animated transition when switching between the day and night views on Sleep.
- **Fix:** an `AnimatedSwitcher` cross-fade + slight slide between the two, using the shared motion tokens. Reduce Motion: instant.

### 1.5 "Back to today" when browsing nights · S
- **Want:** when you tap to another night, make it obvious, with a pill like "Back to today".
- **Fix:** while the selected night ≠ today, show a floating pill with the night's date and a "Today" button. Animate the date header on change.

### 1.6 Weight photo: centre the text · S
- The "add photo" area in the weigh-in sheet: centre its label and icon. Find it from `log_bodyweight.dart` / the weigh-in sheet.

### 1.7 Ugly widget when finishing or discarding a workout · S
- Find the sheet/snackbar shown on finish and discard, then restyle it with the design system (HxCard/glass, spacing, type). Founder screenshot needed if it isn't obvious.

### 1.8 Insights "Today's call" sentence (existing task) · S
- `brief_calls.dart:200,206` still says "Do one set less per exercise". Match the real adjustment and add an Apply button. Wording: founder.

---

## Wave 2: navigation and nutrition visuals (M)

### 2.1 Navbar: drag the lens + swipe between pages on iOS · M
- **Want:**
  1. Like iOS 26 / Apple Fitness: press and drag along the navbar and a glass "lens" follows the finger; release on a tab to switch.
  2. Swiping left/right switches pages on iOS the same way it does on Android, especially on the navbar.
- **Today:** `main_scaffold.dart` wraps the tabs in a `PageView` on both platforms, so the page swipe *should* work. Something on iOS (back-swipe, an inner horizontal scroller, or the navbar sitting above the PageView in the Stack) is eating it: find out on the device first. `hx_nav_bar.dart` (200 lines) has no drag handling.
- **Fix:**
  - Horizontal drag on `HxNavBar` moves a lens indicator (a magnified glass blob, spring physics). It snaps to the nearest tab on release and also drives `PageController`.
  - Fix the iOS page swipe once the cause is known.
  - Haptic tick per tab crossed. Reduce Motion: no stretch.

### 2.2 Nutrition visuals: progress that makes sense · M
- **Want:** progress reads at a glance. Colour goes from green toward red as you approach the goal, and red only means **over**. The current Nutrient Overview (with the "pie chart") makes no visual sense: small, barely visible text, no sense of progression.
- **Today (screenshots 18 Dec):**
  - The kcal ring and the "1561" are red while under goal.
  - The Energy card has a large empty area.
  - Percentages mean different things on the same screen: Protein 18% (share of energy) vs 43% (of goal).
  - Meal cards show "636 of 628 kcal" in red, and Snacks shows "C 180%".
- **Fix:**
  - One progress colour scale, shared by the Food page rings, meal bars and Overview. Green → amber as you near the goal, red only above it.
  - Redesign the Overview hero: a big kcal number, a thick progress ring or bar, "X left" / "X over".
  - The macro split is a clear donut or stacked bar with readable labels; drop the empty space.
  - Label every % with what it is a share of, and fix the meal-card macro % (180% is a bug or a bad label).
  - Do a `ui-ux-pro-max` pass first and show the founder a mock before building.

### 2.3 Alcohol: count it as a drink + coach note · M
- **Want (founder's task text):** if a drink or alcohol was logged that day, the sleep evening tags already know it. Preselect the Alcohol tag and write it under Notes. Then give a coach-style heads-up, not softened: "this won't add up to your goal: it has N kcal, it will affect X and Y" (weight, water retention, sleep). Hercul Insights already calls it out.
- **Today:** `day_inputs_repository.dart` already computes `alcoholG` from logged food via `alcohol_estimate.dart`; `SleepTag.alcohol` exists.
- **Fix:**
  - Prefill the Alcohol tag + a note ("2 beers · ~300 kcal") in the evening/check-in sheet when `alcoholG > 0`.
  - Show a coach line on the food log and/or Today: kcal, effect on the goal, expected scale bump from water, and sleep impact.
  - The user can untick the tag.

### 2.4 Sleep: week and calendar view · M
- **Want:** a week strip or calendar for sleep, not only tapping left/right.
- **Fix:**
  - A week strip under the header, showing per-night duration/score dots; swipe it by week.
  - Tap the date for a month calendar sheet with a heat map.
  - Ties into 1.5 and the Phase 4 "90D / 1Y / All" task.

### 2.5 Barcode misses (White Monster) · M
- **Today:** lookups go to Open Food Facts (`openfoodfacts_client.dart`).
- **Fix:**
  1. Reproduce: was the scan read at all, or did OFF return nothing? Log the EAN.
  2. Try the region/world endpoints and EAN-8/UPC variants.
  3. Add a fallback source: USDA FoodData Central (free, US-heavy); FatSecret needs a key.
  4. On a miss, offer "Create this food" (or photo → AI label read) and save it locally, so the next scan hits.

### 2.6 Edit a logged weight's date and time (existing p2) · S–M
- As described in the task: reuse the full weigh-in sheet for edits.

---

## Wave 3: large features (L)

### 3.1 Lock-screen voice log widget ("food ramble") · L
- **Want:** tap a lock-screen widget → the app opens straight into the existing ramble voice flow (`rambler_food_dialog.dart`, `speech_to_text`) → talk → confirm, or say "ok that's it" → it logs and closes.
- **Today:** Android has `HxWidgetProvider` home widgets. iOS has **no iPhone widget extension**, only `HerculexWatchWidgets`.
- **Fix:**
  - A new iOS WidgetKit extension with `accessoryCircular` / `accessoryRectangular` lock-screen widgets. Tapping one opens the deep link `herculex://food/ramble?voice=1`. iOS 18+: a Control Center / Action button control via App Intent.
  - Routing auto-starts listening. Detect a stop phrase ("ok that's it" / "to je to"), then parse → confirm → log → close the app.
  - Android: a matching widget on the existing provider.
- **Risk:** Xcode target work next to the watch targets. Commit 58158c00 already broke watch embedding once, so keep `flutter build ios` green and check the watch app is still embedded.

### 3.2 Alternative visual style (Apple Health–inspired) · L
- **Want:** Martin likes the glassmorphism, so keep it as the default. Add a second style in Settings, inspired by Apple Health: solid grouped cards, flat colour accents, high contrast. Inspiration, not a copy.
- **Fix:**
  - Put a `HxVisualStyle { glass, solid }` switch in the theme. Glass components (GlassContainer, HxCard, the navbar) render the solid variant when it is set.
  - Do a mock first, then convert screen by screen (Home, Food, Sleep, Train, Profile).

### 3.3 Gym Buddy: join together or collab · L
- **Want:** when someone connects, they choose **Join workout** or **Collab**.
  - Join: both get the same exercises and sets. Each person completes their own sets independently, and you see the partner's progress, e.g. "Martin is still on set 3".
- **Today:** connecting only leads to creating a collab workout. The buddy transport already shares structure (`BuddyScope.both/mine`, choreography sender/applier).
- **Fix:**
  - A choice screen after the QR/deep-link join.
  - "Join" clones the host's live workout into the guest's own session, with structure kept in sync via the existing events. Set completion stays per device and is broadcast as presence only (`buddy_presence_bar.dart`).
- Needs a short design pass on edge cases: leaving, host discards, offline.

---

## Order and open questions
- Wave 1 → Wave 2 → Wave 3. 2.2 and 3.2 overlap (colours/cards), so do 2.2 with 3.2's tokens in mind.
- Founder decides:
  - the wording for 1.8;
  - the stop phrase(s) for 3.1 (English only, or Slovenian too?);
  - whether "Join" in 3.3 also syncs weights, or only sets/reps.
- Every wave ends with an install on the iPhone and a Todoist "check on the phone" task.

Prompt per wave: "Read docs/superpowers/plans/2026-12-20-todoist-feedback-batch.md and do Wave N."
