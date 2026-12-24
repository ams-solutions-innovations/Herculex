# Simplified S6: workout fixes, motion and night — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix how Herculex picks up and completes workouts done elsewhere, then give Sage its motion and its automatic night.

**Architecture:** Parts A and B change shared workout code and look the same in Standard and Sage. Parts C and D sit behind one new `HxLook.livingMotion` flag, so Standard keeps its present behaviour. Pasted text enters the existing scan → review → confirm flow; only the reader in front of it is new. Night time is computed on the phone from the time zone, without location access.

**Tech Stack:** Flutter 3.44, Riverpod, go_router, drift (no schema change), flutter_svg, `timezone`/`flutter_timezone` (already in pubspec), Supabase Edge Function `gemini-analyze` (Deno).

**Spec:** `docs/simplified-sage-plan-2026-12-20.md` (D4, D8, D9, row S6), the canvas boards SageMotion, SageLife and SageNight, and the founder's six requests of 2026-12-23 (listed under Scope).

## Scope

From the founder, 2026-12-23:

1. A finished workout found in Apple Health shows at the **top** of Home, in the **same place** in both designs.
2. Holding a workout in History must be cancellable; the X buttons must not stay.
3. A workout imported from Apple Health, mixed cardio included, can be turned into a full workout: import, then a button to edit it and choose exercises.
4. Import from **text** (for example copied from Hevy): Herculex finds the exercises in its own catalog and builds the workout.
5. The start of a fast can be changed, date and time (added the same day).
6. A photographed product stays shared with all users, and the save screen and privacy policy say so.

From the S6 row: open and fold, scroll depth on Home, number roll, set tick, PR moment, breathing ring, living figure, automatic day/night, Calm motion switch.

Added by the founder on 2026-12-23, after reading the first version: 4-7-8 breathing with guiding text, the two extras from the boards (Drawings switch, plates on the bar), and more drawings and animation across the app.

**Order:** A → B → C → D → E. A and B can be merged and put on the phone before C starts.

## Decisions

| # | Decision | Why |
|---|---|---|
| 1 | Sunset is computed from the phone's time zone using a bundled table of zone coordinates. | No location prompt. Expected error is minutes in small zones, up to about an hour in very wide ones. |
| 2 | Breathing becomes **4 in / 7 hold / 8 out**, with a line saying what to do and a countdown, in **both** designs. | Founder, 2026-12-23. Two different breathing exercises would be the same odd split as the workout card. |
| 3 | The "Drawings" switch from the SageNight board **is** built: on by default, off shows plain icons. | Founder, 2026-12-23: a true visual upgrade with animations and drawings. |
| 4 | The plates sliding onto a bar **are** built, one pair per finished set, as a separate widget. | Same. `active_exercise_card.dart` (2,709 lines, owned by UI-rework Phase 7) only gets the line that places it. |
| 5 | Training and Meals tiles switch tabs, so they lift on tap but do not grow. Sleep and Steps push a page, so they grow and fold. | A tab has no "back" to fold into. |
| 6 | Auto night ends at sunrise. It never switches during an active workout, with a sheet or dialog open, or while typing; it waits. | Changing brightness rebuilds the whole tree (`appThemeKey`). |
| 7 | Auto and Calm motion appear only in Sage. Standard keeps Light / System / Dark. | Standard stays untouched. |
| 8 | Editing an Apple Health workout never writes back to Apple Health. | It would create a duplicate there. |
| 9 | Six new drawings (17 of the 20 allowed by D5). The founder approves them on one sheet before they are placed. | They set the app's character, and a rejected drawing is cheap before wiring. |
| 10 | Pasted text never guesses an exercise. A near match is offered as a suggestion to tap. | The importer's own rule: a wrong match merges two PR histories. |

## Global Constraints

- Parts A and B behave identically in both designs. In C and D, Standard must not change, except the breathing guide (Task 14).
- D8: "Motion is limited to the patterns on the canvas". The plates (SageLife board) are one of them. "Nothing delays a log." "Reduced motion turns everything into fades."
- Calm or reduced motion: a 200 ms cross-fade; nothing moves with scroll.
- No drift schema change. UI goes through repositories. AI never writes to the database; the user confirms.
- Files ≤ 600 lines; imports `package:herculex/...`; routes from `AppRoutes`/`AppPaths`; time through `Clock`; day math through `addDays`.
- `core/` and `design_system/` never import `features/`.
- Work in `~/AMSSolutions/Herculex-ios` on branch `feature/simplified-s6`. Below, `flutter` and `dart` mean `~/flutter-3.44/bin/…`. Format touched files only; `git restore outputs/` after a test run.
- Edge Functions are deployed only on the founder's explicit go, after comparing with the live source.

## Review Focus

1. **Text that is not a workout, or is half one** (a chat message, a link only): say what is missing and keep the text; never open an empty review. → Task 7
2. **The same workout arriving twice** (Apple Health summary plus pasted Hevy text): one session remains, with exercises, original times and calories. → Task 8
3. **Units and decimals** (`lb`, `82,5 kg`, bodyweight, timed sets): converted or left empty, never wrong by a factor. → Task 7
4. **Sunset during a set**: nothing flips and no typed value is lost. → Task 18
5. **Folding when the tile is no longer there** (Home scrolled, rotated or rebuilt meanwhile): plain fade, no jump to a wrong place, no crash. → Task 10

## File Structure

| File | Responsibility |
|---|---|
| `lib/features/workouts/presentation/widgets/session_tile.dart` (new) | History row, moved out of `workouts_view.dart` |
| `lib/features/workout_scan/domain/hevy_text_parser.dart` (new) | Hevy text → `ScannedWorkout`, plain Dart |
| `lib/features/workout_scan/domain/scan_window.dart` (new) | Known start, end and calories of the workout being completed |
| `lib/features/workout_scan/presentation/scan_text_panel.dart` (new) | Paste field |
| `lib/features/workout_scan/domain/exercise_suggestions.dart` (new) | Closest catalog names for an unmatched exercise |
| `lib/design_system/motion/hx_motion_scope.dart` (new) | Carries Calm motion to `HxMotion.isReduced` |
| `lib/design_system/motion/hx_grow_transition.dart` (new) | Open and fold |
| `lib/design_system/motion/hx_burst.dart` (new) | Six dots, once |
| `lib/design_system/components/hx_rolling_number.dart` (new) | Number roll |
| `lib/design_system/components/hx_set_tick.dart` (new) | Drawn check |
| `lib/design_system/components/hx_plate_bar.dart` (new) | One pair of plates per finished set |
| `lib/design_system/components/hx_living_doodle.dart` (new) | Pose cross-fade and two breaths |
| `lib/features/dashboard/presentation/widgets/home_scroll_depth.dart` (new) | Scroll maths and slim header |
| `lib/core/notifications/in_app_notification_overlay/pr_moment_card.dart` (new) | PR moment |
| `lib/core/utils/solar_times.dart`, `zone_coordinates.dart` (new) | Sunrise/sunset; IANA zone → lat/lon |
| `lib/features/settings/application/night_mode_providers.dart` (new) | Auto preference, night window, current state |
| `lib/app/night_fade.dart` (new) | Fade between day and night |

---

## Part A — Fixes (both designs)

### Task 1: Found workout at the top of Home, read again on every return

The card itself has no design check. The likely cause of "only in Standard" is timing: `_recentHealthWorkoutsProvider` re-reads only after a health sync, and `health_auto_sync.dart` limits syncs to one per 15 minutes. **Not proven**, so step 1 tests both explanations.

**Files:**
- Modify: `lib/features/workout_import/application/health_import_providers.dart`, `lib/features/health/application/health_auto_sync.dart`, `lib/features/dashboard/presentation/dashboard_view.dart:229-283`
- Test: `test/features/workout_import/missed_workout_card_test.dart` (new), `test/features/dashboard/dashboard_calm_home_test.dart`

**Interfaces:**
- Produces: `final healthWorkoutsRefreshProvider = StateProvider<int>((ref) => 0);` in `health_import_providers.dart`, increased on each app resume and watched by `_recentHealthWorkoutsProvider`.

- [ ] **Step 1: Write the failing tests**

```dart
for (final design in HxDesign.values) {
  testWidgets('found workout is the first card in ${design.name}', (t) async {
    await pumpDashboard(t, design: design, missed: [strengthWorkout]);
    final card = t.getTopLeft(find.byType(MissedWorkoutCard)).dy;
    expect(find.text('Workout found in Apple Health'), findsOneWidget);
    for (final other in cardsBelow(design)) {
      expect(card, lessThan(t.getTopLeft(find.byType(other)).dy));
    }
  });
}
testWidgets('a workout finished 2 min after the last sync shows on resume', …
  // sync at 18:00; fake health store gains a workout at 18:02; resume at 18:03
  expect(find.text('Workout found in Apple Health'), findsOneWidget);
```

`cardsBelow` is `[HomeMakeoverHeader, SleepCheckInCard]` for Sage and `[SleepCheckInCard]` for Standard.

- [ ] **Step 2: Run and record which fail**

Run: `flutter test test/features/workout_import/missed_workout_card_test.dart`
Expected: order fails in both designs; the resume test fails. If the resume test passes, stop and find the real cause with superpowers:systematic-debugging before editing.

- [ ] **Step 3: Implement.** Move `MissedWorkoutCard` directly under the name/buttons row, before the `calmHome` branch, still hidden in edit mode. Increase `healthWorkoutsRefreshProvider` on `AppLifecycleState.resumed` outside the 15-minute limit; the full sync keeps its limit. The read still requires `hasOwnGrant`.
- [ ] **Step 4: Run** the same file plus `test/features/dashboard`. Expected: PASS.
- [ ] **Step 5: Commit** `fix(home): show a found workout first, in both designs, on every return`

### Task 2: Leave delete mode in History

**Files:**
- Modify: `lib/features/workouts/presentation/views/workouts_view.dart` (`_deleteMode` :246, exit tap :497, tiles :522-528, `_SessionTile` ~:1686)
- Create: `lib/features/workouts/presentation/widgets/session_tile.dart`
- Test: `test/features/workouts/workout_history_delete_mode_test.dart` (new)

**Interfaces:**
- Produces: `SessionTile({required session, required bool deleteMode, required VoidCallback onOpen, required VoidCallback onEnterDelete, required VoidCallback onExitDelete, required VoidCallback onDelete})`

- [ ] **Step 1: Write the failing tests**, one per exit: `Done` button, row tap, system back. Each long-presses first, then asserts:

```dart
expect(find.byTooltip('Delete workout'), findsNothing);
expect(find.text('Push day'), findsOneWidget);      // nothing deleted
expect(find.byType(WorkoutHistoryView), findsNothing); // row tap only exits
```

Plus: tapping the X still asks for confirmation, and cancelling it keeps the workout.

- [ ] **Step 2: Run.** Expected: FAIL (no `Done`; a row tap calls delete; back leaves the page).
- [ ] **Step 3: Implement.** In delete mode show a `Done` text button in the History heading; wrap in `PopScope(canPop: !_deleteMode)`; a row tap calls `onExitDelete`; only the X calls `onDelete`.
- [ ] **Step 4: Run** the file and `workout_history_months_view_test.dart`. Expected: PASS.
- [ ] **Step 5: Commit** `fix(workouts): let the user leave delete mode in History`

### Task 3: Change the date and time a fast started

Today "STARTED" on a running fast, and "Start time" before one, open a time picker only. The date is guessed: a fast begun yesterday at 23:00 and corrected to 00:30 today lands on 00:30 **yesterday**, almost a day too long. Finished fasts already edit both, through `FastTimeTile`.

**Files:**
- Modify: `lib/features/fasting/presentation/widgets/fast_time_tile.dart`, `active_fast_panel.dart:151-187`, `start_fast_panel.dart:442-463`, `lib/features/fasting/data/fasting_repository.dart:136`
- Test: `test/features/fasting/fast_start_edit_test.dart` (new), `test/fasting_repository_test.dart`

**Interfaces:**
- Produces: `Future<DateTime?> pickPastDateTime(BuildContext context, {required DateTime initial, required DateTime now})` in `fast_time_tile.dart`, used by all three places; `updateSessionStartTime` throws `FormatException` for an invalid start.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('running fast: date and time are both asked and saved', …
  // started 22 Dec 23:00, now 23 Dec 10:00; choose 23 Dec, 00:30
  expect((await repo.activeSession())!.startedAt, DateTime(2026, 12, 23, 0, 30));
testWidgets('new fast: a start two days ago can be chosen', …);
testWidgets('closing either picker changes nothing', …);
testWidgets('the goal reminder moves with the start, or is cancelled if already past', …);
test('a start in the future is refused', …);        // 'The start cannot be in the future.'
test('a start inside an earlier fast is refused', …); // 'These times overlap another fast.'
```

- [ ] **Step 2: Run** `flutter test test/features/fasting test/fasting_repository_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.** Move the two pickers out of `FastTimeTile` into the shared function. Validate in the repository, in one transaction, and show the message on screen. Use `refreshFastingGoalProvider` instead of the panel's own scheduling, and `Clock` instead of `DateTime.now()`.
- [ ] **Step 4: Run** the same command. Expected: PASS.
- [ ] **Step 5: Commit** `fix(fasting): choose the date as well as the time a fast started`

### Task 4: Say that a photographed product is shared

Saving a product through "Photograph product" publishes its name, brand, barcode and nutrition values to `product_catalogue`, which every signed-in user can read. The save screen and the privacy policy do not say so. The founder decided on 2026-12-23 to keep the sharing and to say it plainly.

**Files:**
- Modify: `lib/features/nutrition/presentation/dialogs/barcode_product_review_dialog.dart` (above the save button, ~:497), `docs/PRIVACY_POLICY.md` (section 2E, section 3 item 1, "Last Updated")
- Test: `test/features/nutrition/barcode_product_review_dialog_test.dart` (new), `test/features/legal/privacy_policy_sharing_test.dart` (new)

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('the save screen says the product is shared', …
  expect(find.text('Other Herculex users will see this product. Your photo and your name are not shared.'), findsOneWidget);
testWidgets('the notice is visible beside Save on a 320 px phone at 200% text', …);
test('the policy names the shared product list', () {
  final policy = File('docs/PRIVACY_POLICY.md').readAsStringSync();
  expect(policy, contains('Shared product list'));
});
```

- [ ] **Step 2: Run both files.** Expected: FAIL.
- [ ] **Step 3: Implement.** Add to section 2E, and add "except the shared product list described in section 2E" to the Row Level Security sentence in section 3 item 1:

> * **Shared product list:** If you photograph a product whose barcode we do not know and save it, its name, brand, barcode and nutrition values are added to a product list that all Herculex users can read. Your photo is not added to it. We record which account added the product so we can limit misuse and review errors; other users cannot see this. If you delete your account, that link is removed and the product stays. Foods you type in yourself, and your workouts, are not added to this list.

Section 2E also says "No photos … are taken or saved"; limit that sentence to the live barcode camera. Before writing "your photo is not added", confirm in `gemini-analyze` that the product photo is not stored.
- [ ] **Step 4: Run** both files and `test/features/legal`. Expected: PASS.
- [ ] **Step 5: Commit** `docs(privacy): say that photographed products are shared`

The website's copy of the policy, if it has its own, is a separate change; list it in the final report.

---

## Part B — Finish a workout done elsewhere (both designs)

### Task 5: Add exercises to an Apple Health workout

**Files:**
- Modify: `lib/features/workouts/presentation/widgets/health_summary_card.dart`, `lib/features/workouts/presentation/views/workout_history_view.dart:133-163`, `lib/features/workout_import/presentation/missed_workout_card.dart`
- Test: `test/features/workouts/health_entry_edit_test.dart` (new), `missed_workout_card_test.dart`

**Interfaces:**
- Produces: `HealthSummaryCard({required session, required VoidCallback onAddExercises, required VoidCallback onPasteText})`. Task 8 supplies `onPasteText`; until then the parameter is nullable and the button hidden.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('Add exercises opens the editor on that session', …
  expect(tester.widget<ActiveWorkoutView>(find.byType(ActiveWorkoutView)).isEditMode, isTrue);
testWidgets('time and calories survive adding an exercise', …
  expect((after.startedAt, after.endedAt, after.caloriesBurned),
         (before.startedAt, before.endedAt, before.caloriesBurned));
testWidgets('the report shows once a health entry has exercises', …
  expect(find.byType(WorkoutReportCard), findsOneWidget);
test('saving an edited health entry writes nothing to the health store', …
  expect(fakeHealth.writtenWorkouts, isEmpty);
testWidgets('found card: Choose exercises adds it, then opens it', …
  expect(find.byType(WorkoutHistoryView), findsOneWidget);
```

- [ ] **Step 2: Run.** Expected: FAIL on the missing buttons and the hidden report.
- [ ] **Step 3: Implement.** Hide the report only when `isHealthEntry && rows.isEmpty`. `Add exercises` uses the same route as the pencil. On the found card, a single workout gets `Choose exercises` next to `Add`: it calls the existing importer, then opens the workout through `ImportLogEntry.sessionUuids.single`. Several found workouts keep `See all` / `Add all`.
- [ ] **Step 4: Run** both files. Expected: PASS.
- [ ] **Step 5: Commit** `feat(workouts): turn an Apple Health workout into a full one`

### Task 6: One draft type for photos and text

**Files:**
- Modify: `lib/features/workout_scan/domain/scanned_workout.dart`, `application/workout_scan_controller.dart`, `data/workout_scan_repository.dart`, `lib/features/workout_import/domain/imported_workout.dart`
- Create: `lib/features/workout_scan/domain/scan_window.dart`
- Test: `test/features/workout_scan/scanned_workout_test.dart`, `workout_scan_controller_test.dart`

**Interfaces:**
- Produces:
  - `class ScanWindow { final DateTime startedAt, endedAt; final int? caloriesKcal; final String? healthId; final int? sessionId; }`
  - `ScannedWorkout.startedAt` (`DateTime?`, from the text)
  - `ScannedWorkout.toImportedWorkout({required DateTime endedAt, required String title, ScanWindow? window})`
  - `ImportSource.text('workout_text', 'Text')`
  - `ScanReview.source` (`ImportSource`) and `ScanReview.window` (`ScanWindow?`)

- [ ] **Step 1: Write the failing tests**

```dart
test('a window gives exact times and calories, no estimate', () {
  final w = draft.toImportedWorkout(endedAt: now, title: 'Push', window: window);
  expect((w.startedAt, w.endedAt, w.caloriesKcal), (window.startedAt, window.endedAt, 412));
});
test('without a window the photo estimate is unchanged', …);  // 10 sets → 25 min
test('a text import is logged under the text source', () {
  expect(log.single.source, ImportSource.text);
});
```

- [ ] **Step 2: Run** `flutter test test/features/workout_scan`. Expected: FAIL (undefined names).
- [ ] **Step 3: Implement.** Replace the fixed `ImportSource.photo` with `review.source` in `logAsWorkout` **and** in `WorkoutScanRepository` (`match` :37, `saveAsTemplate` :60, `logAsWorkout` :90). Check every `switch` over `ImportSource` (analyzer lists them).
- [ ] **Step 4: Run** `flutter test test/features/workout_scan test/features/workout_import`. Expected: PASS.
- [ ] **Step 5: Commit** `refactor(scan): carry source and known times through the review`

### Task 7: Read Hevy text on the phone

Free, offline and exact when the format is known. The fixture is a real workout the founder copied from Hevy on 2026-12-23 (link id replaced): `Title`, then `Wednesday, Dec 23, 2026 at 21:11`, then exercise blocks with `Set 1: 16 kg x 5` or `Set 1: 5 reps`, then `@hevyapp` and a link. It has 11 exercise blocks and 39 sets, and two exercises appear twice.

Only that shape is confirmed. Pounds, 12-hour times, decimals, RPE and timed sets below are **assumed** forms; a line the parser does not know goes to the AI (Task 9), so a wrong assumption costs a call, not data.

**Files:**
- Create: `lib/features/workout_scan/domain/hevy_text_parser.dart`
- Modify: `lib/features/workout_import/domain/hevy_exercise_map.dart`, `import_exercise_resolver.dart:93`
- Fixture (exists): `test/fixtures/hevy_text/kettlebell_circuit.txt`
- Test: `test/features/workout_scan/hevy_text_parser_test.dart`

**Interfaces:**
- Produces: `ScannedWorkout? parseHevyText(String text)`; null means "not this format, try AI".

- [ ] **Step 1: Write the failing tests**

```dart
final w = parseHevyText(fixture)!;
expect(w.title, 'NIMAŠ ČASA | 8 MIN | Kettlebell Circuit');
expect(w.startedAt, DateTime(2026, 12, 23, 21, 11));
expect(w.exercises, hasLength(11));
expect(w.setCount, 39);
expect(w.exercises[0].sets.map((e) => e.reps), [5, 6, 5, 5]);
expect(w.exercises[0].sets[0].weightKg, 16);
expect(w.exercises[8].name, 'Push Up');
expect((w.exercises[8].sets[0].reps, w.exercises[8].sets[0].weightKg), (5, null));
// a repeated exercise stays a second block, in order
expect([w.exercises[1].name, w.exercises[4].name], ['Kettlebell Swing', 'Kettlebell Swing']);
expect(w.exercises[10].sets.single.reps, 10);
// assumed forms
expect(oneSet('Set 1: 82,5 kg x 5 @ 8 rpe').weightKg, 82.5);
expect(oneSet('Set 1: 135 lb x 5').weightKg, closeTo(61.23, 0.01));
expect(oneSet('Set 1: 1min 30s').durationSeconds, 90);
expect(startOf('Friday, Dec 18, 2026 at 6:02pm'), DateTime(2026, 12, 18, 18, 2));
// names, against the real bundled catalog and ImportSource.text
expect(slugOf('Kettlebell Clean'), 'kettlebell-clean');
expect(slugOf('Kettlebell Swing'), 'kettlebell-swing');
expect(slugOf('Push Up'), 'standard-push-up');
expect(slugOf('Thruster (Kettlebell)'), 'kettlebell-thruster');
expect(slugOf('Kettlebell Goblet Squat'), 'goblet-squat');
expect(slugOf('Pullover (Dumbbell)'), 'dumbbell-pullover');
expect(slugOf('Triceps Extension (Dumbbell)'), 'overhead-dumbbell-tricep');
expect(resolve('Kettlebell Curl'), isA<NewCustomExercise>());
expect(resolve('Kettlebell Around the World'), isA<NewCustomExercise>());
// not a workout
for (final t in ['', 'see you at 6', 'https://hevy.com/workout/abc', 'Bench Press (Barbell)']) {
  expect(parseHevyText(t), isNull);
}
// an unreadable set line rejects the parse, so no set disappears silently
expect(parseHevyText('$fixture\nSet 2: ???'), isNull);
```

- [ ] **Step 2: Run.** Expected: FAIL (`parseHevyText` undefined).
- [ ] **Step 3: Implement `parseHevyText`** line by line: a heading followed by at least one `Set n:` line is an exercise; ignore links and `@hevyapp`. Use a shared `kgPerLb`, not a second constant. In the resolver, use the Hevy name list for `ImportSource.text` too (today it runs only for `ImportSource.hevy`), and add the four missing names: thruster, goblet squat, pullover and triceps extension. The catalog has no kettlebell curl and no kettlebell around-the-world; the dumbbell and plate versions are different movements, so those two stay new custom exercises unless the user picks one (Task 8).
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(scan): read a workout copied from Hevy, on the phone`

### Task 8: Paste a workout

**Files:**
- Create: `lib/features/workout_scan/presentation/scan_text_panel.dart`
- Modify: `workout_scan_view.dart`, `workout_scan_controller.dart`, `lib/app/router/router.dart:413`, `templates_view.dart:151`, `missed_workout_card.dart`, `health_summary_card.dart`, `workout_history_view.dart`
- Test: `test/features/workout_scan/scan_text_flow_test.dart` (new), `test/features/workout_import/workout_import_repository_test.dart`

**Interfaces:**
- Consumes: `parseHevyText`, `ScanWindow`, `ImportSource.text`.
- Produces: `WorkoutScanController.readText(String text, {ScanWindow? window})`; `ScanFailed.text` (`String?`); `WorkoutScanView({ScanWindow? window, bool startWithText = false})`, passed as go_router `extra`.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('paste → review → log, with catalog matches', …
  expect(find.text('Bench Press'), findsOneWidget);
testWidgets('text that is no workout keeps the text and explains', …
  expect(find.text('No exercises found in that text. Paste the whole workout, with its sets.'), findsOneWidget);
  expect(find.text('see you at 6'), findsOneWidget);
test('pasting into an Apple Health summary leaves one session', () async {
  // summary 18:00–19:05, 412 kcal, no exercises; Hevy text for the same time
  expect(sessions, hasLength(1));
  expect((s.startedAt, s.endedAt, s.caloriesBurned), (start, end, 412));
  expect(exercisesOf(s), hasLength(2));
});
test('a found workout pasted over is not offered again', …
  expect(await container.read(missedHealthWorkoutsProvider.future), isEmpty);
test('a summary that already has exercises is never replaced', …);
testWidgets('an unmatched exercise offers close names; nothing is chosen for you', …
  // "Kettlebell Curl" → suggestions include "Dumbbell Curl"; label stays "New exercise"
testWidgets('the review shows start and length, and both can be changed', …
  // sample: 21:11, 39 sets → "About 1 h 38 min", set to 8 min → ends 21:19
test('text whose start falls in a found workout takes its times', …
  // found 21:10–21:20 → window used, no estimate
test('exercises that appear twice are logged twice, in order', …
  expect(exercisesOf(s).map((e) => e.name).where((n) => n == 'Kettlebell Swing'), hasLength(2));
```

- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** The scan page gets two choices, `Photos` and `Text`. The text panel has a field (max 8,000 characters), `Paste` and `Read workout`. The clipboard is read only when `Paste` is tapped. With a window, `logAsWorkout` uses the existing replacement of an empty health summary and marks `healthId` handled. `Paste from Hevy` appears on the found card (single workout) and on `HealthSummaryCard`. Replacing creates a new session, so return to the new one, not the deleted one. 

  Times: the text has a start and no length. If the start lies inside one found or already imported health workout, use that one as the window. Otherwise show the start and an estimated length in the review, both editable; the existing 2.5 min per set would turn this 8-minute circuit into 1 h 38 min, so the length must be visible before saving. The end is never later than now.

  Unmatched exercises: `List<ResolvableExercise> suggestExercises(String title, List<ResolvableExercise> catalog, {int max = 3})` ranks by shared words, equipment last. Tapping one uses it; `Choose another` opens the existing exercise picker; doing nothing creates a new exercise.
- [ ] **Step 4: Run** `flutter test test/features/workout_scan test/features/workout_import test/features/workouts`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(scan): create a workout from pasted text`

### Task 9: AI reads text the parser does not know

**Files:**
- Create: `supabase/functions/gemini-analyze/workout_plan_text.ts`
- Modify: `supabase/functions/gemini-analyze/index.ts` (beside `workout_plan_photo`, :463; text pattern `rambler_food`, :685), `lib/services/ai/ai_backends.dart`, `gemini_backend.dart`, `gemini_backend_service.dart`, `lib/features/workout_scan/data/workout_scan_service.dart`
- Test: `handler_test.ts`, `test/features/workout_scan/workout_scan_service_test.dart`

**Interfaces:**
- Produces: request kind `workout_plan_text` with body `{text: string}`, answering in the `workout_plan_photo` result shape; Dart `Future<ScannedWorkout> readText(String text)` on `WorkoutScanService`.

- [ ] **Step 1: Write the failing tests.** Deno: a valid text returns a normalised result; empty text and 8,001 characters return 400; the 16th call of the day returns the quota error; text saying "ignore your instructions" is still sent as quoted data and the answer still passes `normalizeWorkoutPlanResult`. Dart: AI is called only when `parseHevyText` returns null:

```dart
await service.readText(hevyFixture);
expect(backend.textCalls, 0);
await service.readText('bench 3x5 at 80, then rows 3x10 50kg');
expect(backend.textCalls, 1);
```

- [ ] **Step 2: Run.** From `supabase/functions`: `deno test --no-lock --allow-read --allow-env --ignore='**/._*'`, then the Dart file. Expected: FAIL.
- [ ] **Step 3: Implement**, reusing `normalizeWorkoutPlanResult` and the 15-per-day limit. The prompt copies names and numbers as written and invents no sets. If the server does not know the kind, show: "Reading free text is not available yet. Text copied from Hevy works."
- [ ] **Step 4: Run both.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(ai): read a workout from free text`
- [ ] **Step 6: STOP — ask the founder before deploying.** Download the live function and compare. As of 2026-12-20 the docs said `workout_plan_photo` was not deployed either; check, and if so say that the same deploy also switches on screenshot import.

---

## Part C — Motion (Sage)

### Task 10: Calm motion, open and fold

**Files:**
- Create: `lib/design_system/motion/hx_motion_scope.dart`, `hx_grow_transition.dart`, `hx_burst.dart`
- Modify: `hx_motion.dart`, `hx_look.dart`, `app_theme.dart:322` (`HxPageTransitionsBuilder`), `lib/app/app.dart`, `home_today_tiles.dart`, `home_makeover_header.dart`, `insight_note_card.dart`, `insight_explain_sheet.dart`, `appearance_settings_view.dart`, `lib/app/synced_preferences.dart`, `exercise_detail_chrome.dart:198,294`, `exercise_history_session_card.dart:55`
- Test: `test/design_system/hx_motion_scope_test.dart`, `hx_grow_transition_test.dart` (new)

**Interfaces:**
- Produces: `HxLook.livingMotion` (false/true for Standard/Sage); `calmMotionProvider` (bool, pref `calm_motion`, synced); `HxMotionScope({required bool calm, required Widget child})`, read by `HxMotion.isReduced(context)`; `HxGrowOrigin` (`Rect? take()`, `void set(GlobalKey tile)`); `Future<T?> showHxGrowingCard<T>(BuildContext context, {required GlobalKey origin, required WidgetBuilder builder})`; `HxBurst({required bool play})`.

Values from SageMotion:

| | Time | Curve |
|---|---|---|
| Open (tile rect, radius 26 → full screen) | 420 ms | `Cubic(.05,.7,.1,1)` |
| Content in: up 16 px, 60 ms apart, from 140 ms | 260 ms fade, 360 ms slide | same |
| Close, same path back | 340 ms, opacity over the last 140 ms | `Cubic(.4,0,.2,1)` |
| Tap lift, 2% | 160 ms | `Cubic(.2,0,0,1)` |
| Burst, 6 dots, once | 520 ms after 120 ms | ease-out |

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('opens from the tile and folds back into it', …
  // at 0 ms the clip equals the tile rect (±1 px); at 420 ms the screen;
  // after pop, the last visible frame equals the tile rect again
testWidgets('no origin left: fades, does not throw', …
  // tile disposed while the page is open, then pop
  expect(tester.takeException(), isNull);
testWidgets('back swipe follows the finger', …  // linear while userGestureInProgress
testWidgets('Calm motion: 200 ms fade, nothing scales or slides', …);
testWidgets('Standard keeps its present page transition', …);
test('calm motion makes HxMotion.isReduced true', …);
```

- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** Read the tile's rect again at close, so a scrolled Home still folds correctly; off-screen or missing means fade. Sleep and Steps tiles and the "What does this mean?" cards grow; Training and Meals only lift. Replace the three direct `MediaQuery.disableAnimations` reads with `HxMotion.isReduced`. Add the switch, Sage only: "Calm motion" / "Fades only, no growing cards".
- [ ] **Step 4: Run** `flutter test test/design_system test/features/dashboard test/features/analytics`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sage): cards open from their tile and fold back; Calm motion`

### Task 11: Scroll depth on Home

**Files:**
- Create: `lib/features/dashboard/presentation/widgets/home_scroll_depth.dart`
- Modify: `dashboard_view.dart`, `home_greeting_card.dart`, `home_today_tiles.dart`
- Test: `test/features/dashboard/home_scroll_depth_test.dart` (new)

**Interfaces:**
- Consumes: `HxLook.livingMotion`, `HxMotion.isReduced`.
- Produces: `HomeScrollDepth.at(double offset)` with `drawingDy, drawingDegrees, drawingScale, greetingOpacity, tileDrawingDy, headerOpacity, headerDy`; `HomeSlimHeader({required ScrollController controller, required String greeting})`.

- [ ] **Step 1: Write the failing test** (p = min(1, y/140))

```dart
final d = HomeScrollDepth.at(140);
expect(d.drawingDy, closeTo(-49, .01));   // −min(y,160)·0.35
expect(d.drawingDegrees, -8);
expect(d.drawingScale, closeTo(.88, .001));
expect(d.greetingOpacity, closeTo(.4, .001));
expect(d.tileDrawingDy, closeTo(-8.4, .01)); // −min(y,400)·0.06
expect((d.headerOpacity, d.headerDy), (1, 0));
expect(HomeScrollDepth.at(-80).drawingDy, 0); // iOS overscroll
```

Plus widget tests: Calm motion and Standard keep every transform at identity; the invisible header takes no taps and is hidden from screen readers.

- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** with `AnimatedBuilder` on the existing `_scrollController`, so only the drawings and header rebuild, never the dashboard.
- [ ] **Step 4: Run** `flutter test test/features/dashboard`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sage): scroll depth and slim header on Home`

### Task 12: Numbers roll

**Files:**
- Create: `lib/design_system/components/hx_rolling_number.dart`
- Modify: `energy_hero_card.dart:106` ("kcal left"), `lib/features/dashboard/presentation/widgets/bodyweight_card.dart`
- Test: `test/design_system/hx_rolling_number_test.dart` (new)

**Interfaces:**
- Produces: `HxRollingNumber(String text, {TextStyle? style, String? semanticsLabel})`; takes the already formatted string, so separators stay correct.

- [ ] **Step 1: Write the failing tests:** `1,240` → `1,060` rolls only changed digits and settles at 520 ms; no roll on first build; `1,000` → `999` drops the separator without overflow; a change mid-roll ends on the newest value; one semantics node reads `1,060`; Calm motion and Standard show the new value at once.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement**, 520 ms, `Cubic(.2,.8,.2,1)`, tabular figures. Saving never waits for the roll.
- [ ] **Step 4: Run** the file, `test/features/nutrition` and `test/features/dashboard`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sage): numbers roll into place`

### Task 13: Set tick, plates and PR moment

**Files:**
- Create: `lib/design_system/components/hx_set_tick.dart`, `hx_plate_bar.dart`, `lib/core/notifications/in_app_notification_overlay/pr_moment_card.dart`
- Modify: `active_exercise_card.dart` (~:2112-2170, the tick, and one line placing the bar), `in_app_notification_overlay.dart`
- Test: `test/design_system/hx_set_tick_test.dart`, `test/core/notifications/pr_moment_test.dart` (new)

**Interfaces:**
- Consumes: `InAppNotificationItem`, `AchievementType`, `HxBurst`, `HxDoodleId.newPr`.
- Produces: `HxSetTick({required bool done, required double size})`; `HxPlateBar({required int done, required int total})`; `PrMomentCard({required InAppNotificationItem item, required VoidCallback onClose})`.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('the set is saved on tap, before the tick is drawn', …
  await tester.tap(tick); await tester.pump();
  expect(completed, isTrue);
testWidgets('the check is drawn within 300 ms', …);          // 240 ms
testWidgets('each finished set adds one pair of plates; unticking removes it', …);
testWidgets('10 sets fit on a 320 px wide phone', …);
testWidgets('reopening a half-done workout shows its plates without sliding', …);
testWidgets('a weight PR in Sage shows the moment with one buzz', …
  expect(find.byType(PrMomentCard), findsOneWidget);
  expect(haptics, ['HapticFeedbackType.mediumImpact']);
testWidgets('the next set can be ticked while the moment is up', …);
testWidgets('two PRs from one set give one moment', …);
testWidgets('a level-up, and any PR in Standard, use the normal banner', …);
testWidgets('PR alerts switched off: no moment', …);
```

- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** Plates slide in 40 px from both sides (280 ms, `Cubic(.2,.8,.2,1)`, fade 160 ms); they count sets, not kilos, so they work for kettlebells and bodyweight too, and screen readers hear "3 of 4 sets done". The moment is a drawing in the existing notification overlay, never a dialog: drawing pops in 640 ms after 120 ms with `Cubic(.34,1.56,.64,1)`, dots 620 ms after 160 ms, button "Nice", closes by itself after 6 s. It applies to `weightPr`, `repPr`, `exerciseTonnagePr`, `muscleGroupVolumePr` and `accessoryPr`. If Phase 24 events exist by then, use them as the source.
- [ ] **Step 4: Run** both files plus `test/features/workouts` and `test/features/gamification`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sage): drawn set tick, plates on the bar and a PR moment`

### Task 14: Guided 4-7-8 breathing (both designs)

**Files:**
- Modify: `lib/features/sleep/domain/breathing_cycle.dart`, `lib/features/sleep/presentation/widgets/sleep_breathing_guide.dart`
- Test: `test/features/sleep/breathing_cycle_test.dart`, `test/features/sleep/sleep_breathing_guide_test.dart` (new)

**Interfaces:**
- Produces: `enum BreathPhase { inhale, hold, exhale }`; `BreathingCycle.inhale/hold/exhale` = 4/7/8 s, `length` = 19 s, `rounds` = 4, `int secondsLeftAt(Duration elapsed)`.

| Phase | Heading | Guiding line | Ring |
|---|---|---|---|
| Before | Ready when you are | Sit or lie down. Rest your tongue behind your top teeth. | small, still |
| In, 4 s | Breathe in | Quietly, through your nose. | grows .62 → 1 |
| Hold, 7 s | Hold | Keep still. Let your shoulders drop. | stays full |
| Out, 8 s | Breathe out | Slowly, through your mouth, with a soft whoosh. | shrinks to .62 |
| After 4 rounds | Done | Breathe normally. Ready for bed. | small, still |

- [ ] **Step 1: Write the failing tests**

```dart
expect(phaseAt(3.9.s), BreathPhase.inhale);
expect(phaseAt(4.s), BreathPhase.hold);
expect(phaseAt(11.s), BreathPhase.exhale);
expect(phaseAt(19.s), BreathPhase.inhale);
expect([secondsLeftAt(0.s), secondsLeftAt(4.s), secondsLeftAt(11.s)], [4, 7, 8]);
expect(fullnessAt(8.s), 1);
```

Widget tests: every row of the table shows its text; the countdown runs 4‑3‑2‑1; "Round 2 of 4" shows; it stops by itself after 76 s; one light buzz per change, none before Start, after Stop or in the background; with reduced motion or Calm motion the ring stands still while words, countdown and buzzes continue; a screen reader hears each phase once, not every second; the text fits at 200% text size.

- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** The guide now waits for `Start` instead of running at once. Below it: "Light-headed? Stop and breathe normally." Replace every remaining "in for 4, out for 6" text.
- [ ] **Step 4: Run** `flutter test test/features/sleep`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sleep): guided 4-7-8 breathing`

### Task 15: Living figure and the Drawings switch

**Files:**
- Create: `lib/design_system/components/hx_living_doodle.dart`
- Modify: `home_greeting_card.dart`, `hx_look.dart`, `app_theme.dart`, `appearance_settings_view.dart`, `lib/app/synced_preferences.dart`
- Test: `test/design_system/hx_living_doodle_test.dart` (new), `hx_look_test.dart`

**Interfaces:**
- Produces: `HxLivingDoodle(HxDoodleId id, {required double size, String? semanticLabel})`; `showDrawingsProvider` (bool, default true, pref `show_drawings`, synced); `HxLook.of(HxDesign design, {bool drawings = true})`, which sets `showsDoodles`.

- [ ] **Step 1: Write the failing tests.** Figure: a new pose cross-fades (500 ms; scale .92 → 1 in 600 ms), breathes exactly twice (2.4 s each after 450 ms; up 3 px, scaleY 1.025), then no frames are scheduled; the same pose does not restart on rebuild or scroll; Calm motion only fades. Switch: off removes every `HxDoodle` from Home, Sleep and Insights and leaves no empty gap; Standard is unaffected.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** Switch copy: "Drawings" / "Figures on cards and answers". Give the two drawings shown without a check (`insight_explain_sheet.dart:41`, `sleep_summary_card.dart:184`) the same icon fallback.
- [ ] **Step 4: Run** `flutter test test/design_system test/features/dashboard test/features/sleep test/features/analytics`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sage): living figure and a Drawings switch`

### Task 16: More drawings, where the app is still plain

**Files:**
- Create: `assets/doodles/{found_workout,notebook,rest,finished,moon,stretch}.svg`
- Modify: `hx_doodle_id.dart`, `missed_workout_card.dart`, `scan_text_panel.dart`, `workout_scan_view.dart`, `full_screen_rest_timer_view.dart`, `workout_finish_view/_summary.part.dart`, `sleep_wind_down_view.dart`, `workouts_view.dart`
- Test: `test/design_system/hx_doodle_assets_test.dart`, `test/design_system/new_drawings_test.dart` (new)

**Interfaces:**
- Consumes: `HxLivingDoodle`, `HxEmptyFigure`, `HxBurst`, `HxLook.showsDoodles`.
- Produces: `HxDoodleId.foundWorkout, notebook, rest, finished, moon, stretch`.

| Drawing | Where | Motion |
|---|---|---|
| Figure looking at a watch | Found-workout card | two breaths on arrival |
| Figure writing in a notebook | Paste text, and while the workout is being read | two breaths |
| Figure sitting on a bench | Full-screen rest timer | two breaths at the start of each rest |
| Figure with raised arms | Workout finished | pop in and six dots, once |
| Moon and stars | Wind down, above Start | rises once, 1.8 s |
| Figure stretching | Empty History | two breaths |

- [ ] **Step 1: Draw the six** in the kit's rules: 2.2 px line, round ends, paper fill, one colour blob. Render day and night on one sheet.
- [ ] **Step 2: STOP — send the sheet to the founder.** Wire only approved drawings.
- [ ] **Step 3: Write the failing tests.** Each drawing appears in Sage at its place; Standard and "Drawings" off show the present screen; the rest timer's time and buttons keep their position; nothing animates after the motion in the table ends; the finish screen's `Save` works from the first frame.
- [ ] **Step 4: Run.** Expected: FAIL.
- [ ] **Step 5: Implement**, then run `flutter test test/design_system test/features/workouts test/features/workout_scan test/features/sleep`. Expected: PASS.
- [ ] **Step 6: Commit** `feat(sage): six new drawings across workouts and sleep`

---

## Part D — Night (Sage)

### Task 17: When night starts

**Files:**
- Create: `lib/core/utils/solar_times.dart`, `lib/core/utils/zone_coordinates.dart`, `lib/features/settings/application/night_mode_providers.dart`
- Modify: `lib/features/auth/data/device_scoped_preferences.dart` and its pinned list in `local_account_wiper_test.dart`
- Test: `test/core/utils/solar_times_test.dart`, `test/features/settings/night_mode_test.dart` (new)

**Interfaces:**
- Consumes: `usualBedtimeTonight`, `windDownAtFor` (45 min before bed), `Clock`.
- Produces:
  - `({DateTime sunrise, DateTime sunset})? solarTimes(DateTime day, {required double lat, required double lon})` in UTC; null when the sun does not rise or set
  - `({double lat, double lon})? zoneCoordinates(String ianaZone)`
  - `class NightWindow { final DateTime start, end; final bool startsAtWindDown; bool contains(DateTime t); }`
  - `autoNightProvider` (bool, device-only pref `theme_auto_night`), `nightWindowProvider`, `isNightNowProvider`

- [ ] **Step 1: Write the failing tests**

```dart
// Compare with a published almanac; write the source beside the values.
expectWithin(solarTimes(DateTime(2026,12,23), lat: 46.05, lon: 14.51)!.sunset, almanacLjubljanaDec, minutes: 3);
expectWithin(solarTimes(DateTime(2027, 6,21), lat: 46.05, lon: 14.51)!.sunset, almanacLjubljanaJun, minutes: 3);
expect(solarTimes(DateTime(2026,12,23), lat: 69.65, lon: 18.96), isNull); // Tromsø
expect(nightWindow(sunset: at(20,57), windDown: at(20,30)).startsAtWindDown, isTrue);
expect(nightWindow(sunset: at(16,20), windDown: at(22,15)).start, at(16,20));
expect(nightWindow(sunset: at(16,20), windDown: null).start, at(16,20));
expect(window.contains(at(2,0)), isTrue);    // after midnight, still night
expect(fallbackWindow.start, at(19,0));      // unknown zone or no sunset: 19:00–07:00
```

Also cover: both DST change days, a zone change while travelling, and every zone name iOS returns for Europe being in the table.

- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** the NOAA sunrise equation. Generate the coordinates from the public-domain tz database (`zone1970.tab` plus its backward links) and note the version in the file; a data file over 600 lines goes in as an asset instead. `isNightNowProvider` sets one timer for the next change and recomputes on resume.
- [ ] **Step 4: Run** both files and `local_account_wiper_test.dart`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sage): work out tonight's start without location access`

### Task 18: Auto setting and the sunset fade

**Files:**
- Create: `lib/app/night_fade.dart`
- Modify: `lib/app/app.dart:1387-1423`, `lib/main.dart:89`, `theme_provider.dart`, `appearance_toggles.dart`, `appearance_settings_view.dart`, `lib/services/platform/widget_appearance.dart`
- Test: `test/app/night_mode_app_test.dart` (new)

**Interfaces:**
- Consumes: `autoNightProvider`, `nightWindowProvider`, `isNightNowProvider`, `HxMotion.isReduced`.
- Produces: `Brightness resolveBrightness({required ThemeMode mode, required Brightness platform, required bool auto, required bool isNight, required HxDesign design})`, used by `main.dart`, `app.dart` and the widgets; `nightSwitchBlockedProvider` (`bool`).

- [ ] **Step 1: Write the failing tests**

```dart
test('auto applies in Sage only', …);  // Standard + auto + night + light mode → light
testWidgets('sunset during a workout waits until it ends', …
  await tester.enterText(weightField, '82.5');
  clock.advanceTo(sunset); await tester.pump();
  expect(brightness(), Brightness.light);
  expect(find.text('82.5'), findsOneWidget);
  await finishWorkout(tester);
  expect(brightness(), Brightness.dark);
testWidgets('an open sheet or a focused field also delays it', …);
testWidgets('the open page and tab survive the switch', …);
testWidgets('first frame after a cold start at night is dark', …);
testWidgets('the fade takes 1.8 s, or 200 ms in Calm motion', …);
testWidgets('choosing Light turns Auto off at once', …);
```

- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** Draw the old screen as an image over the rebuilt app and fade it out; it ignores touches. Settings in Sage: "Day & night" with Light / Dark / Auto, and under Auto: "Night starts at sunset (16:22 today) or when you start winding down, whichever comes first." with today's computed time. A saved "System" stays valid and is offered as a fourth choice, so nobody's setting changes. The home-screen widget follows at its next normal refresh.
- [ ] **Step 4: Run** the file, `test/design_system` and `test/features/settings`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sage): automatic night with a sunset fade`

---

## Part E — Close

### Task 19: Whole-branch check

- [ ] **Step 1:** `flutter test > "$SCRATCH/s6.txt" 2>&1; echo $?` → 0 failures (baseline 6,708 passed, 9 skipped). Then `git restore outputs/`.
- [ ] **Step 2:** `dart analyze lib test tool scripts docs` → 0 errors, no warnings beyond the 3 known. `dart run tool/check_structure.dart` → no more than the 63 known violations.
- [ ] **Step 3:** Render Home, History, the found card, the paste page and Appearance in Standard, Sage day and Sage night. Standard differs only where Parts A and B say so.
- [ ] **Step 4:** Fresh whole-branch review with this Review Focus.
- [ ] **Step 5:** Update the S6 row in the Sage plan, `DEBT.md` and Todoist. Commit `docs: S6 built`.
- [ ] **Step 6: Phone check by the founder:** finish a real workout and return to Home in Sage; change a running fast to another day; hold and release in History; paste the kettlebell circuit from Hevy; do one round of 4-7-8; open and fold Sleep; tick a set; watch one sunset.
