# Apple Watch Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the grey-list watch app with the approved design, and put heart rate into the workout result on watch and phone.

**Architecture:** The sync, storage and Apple Health code stays; the screens are new. Decisions (steps, colours, finish questions, heart rate summary) go into pure Swift in `ios/WatchShared/`, tested on the Mac without a watch. The phone adds a few fields to what it sends and reads the heart rate back from the finished workout.

**Tech Stack:** SwiftUI (watchOS 10+), HealthKit, WatchConnectivity, Flutter 3.44, Riverpod, drift.

**Spec:** `docs/superpowers/specs/2026-12-28-apple-watch-redesign.md`

**Risk:** HIGH (Apple Health, phone–watch sync). Founder approval needed before Task 1. Branch: `feat/watch-redesign`.

## Stages

Each stage ends with a build on the founder's iPhone and watch.

1. **Workout** (Tasks 1–9): sets, rest, options, finish, heart rate, result. The founder can train with it.
2. **Everything else** (Tasks 10–11): Home, food, body, watch face.
3. **Your own version** (Tasks 12–13): "My watch" on the phone, colours, tiles.

## Global Constraints

- watchOS 10.0. No new packages, no new permissions, no database version change.
- Layout is drawn at 184 × 224 pt and scaled by `min(width / 184, height / 224)`. Check 40, 44 and 49 mm.
- No text under 11 pt. No text outside its tile's rounded corners.
- New fields only. Never rename or remove one: Wear OS reads the same messages.
- Heart rate stays local. It is never written to a synced table and never logged.
- Exactly one Apple Health workout per session. Do not change `resolveOwnership`, `saveIfOwned` or `rebuildFinishedWorkout`.
- Files under 600 lines. `package:herculex/...` imports. Times through `Clock`.
- Flutter is `~/flutter-3.44/bin/flutter`. Analyse with `~/flutter-3.44/bin/dart analyze lib test tool scripts docs`.
- Every existing watch function stays reachable.

## Review Focus

1. **Workout finished from the phone:** the phone ignores the watch's final message once a session has ended, so its heart rate would be lost. Expected: heart rate still appears. Task 2.
2. **Heart access denied, or watch worn loosely:** no 0 bpm and no empty graph. Show "—", hide the heart tiles. Tasks 1 and 7.
3. **Exercise never done before:** no best, no last time. Blue weight, no "Last time" line, no false record. Tasks 1 and 4.
4. **Watch app killed mid-workout:** heart rate before the crash still counts. Task 3.
5. **"Keep in routine" delivered twice, or the routine was deleted meanwhile:** nothing doubled, nothing crashes, the workout is still saved. Task 2.

## Files

| File | Job |
| --- | --- |
| `ios/WatchShared/WorkoutLogic.swift` (new) | Pure rules: steps, colours, plates, rest phases, finish questions |
| `ios/WatchShared/HeartSummary.swift` (new) | Pure: samples to average, highest, short graph |
| `ios/HerculexWatch/Design/` (new) | `HxTheme.swift`, `HxParts.swift` (rings, tiles, buttons), `WeightShape.swift` |
| `ios/HerculexWatch/Workout/` (new) | `SetScreen`, `ValueStrip`, `RestScreen`, `StackScreen`, `OptionsScreen`, `FinishScreens`, `ResultScreen`, `HeartScreen`, `RecordScreen` |
| `ios/HerculexWatch/Home/`, `Food/`, `Body/` (new) | Stage 2 screens |
| `ios/HerculexWatch/WatchViews.swift` | Shrinks to navigation and the kept detail screen |
| `ios/HerculexWatch/WatchStore.swift`, `WorkoutHealth.swift` | Small additions |
| `ios/HerculexWatch/WatchDemo.swift` (new, DEBUG only) | Sample data for pictures of each screen |
| `lib/features/workouts/data/watch_lift_history.dart` (new) | Last time and best for the watch |
| `lib/features/workouts/data/templates_repository/session_merge.part.dart` (new) | "Keep in routine" |
| `lib/features/workouts/data/workout_heart_repository.dart`, `domain/workout_heart_summary.dart` (new) | Heart rate result |
| `tool/watch_logic_selftest/` + `.sh` (new) | Swift checks on macOS, run by `flutter test` |

New Swift files are added to the HerculexWatch target with the `xcodeproj` gem (installed, 1.27.0).

---

## Stage 1: Workout

### Task 1: Rules without a screen

**Files:** Create `ios/WatchShared/WorkoutLogic.swift`, `ios/WatchShared/HeartSummary.swift`, `tool/watch_logic_selftest.sh`, `tool/watch_logic_selftest/main.swift`, `test/watch_logic_swift_test.dart` (same pattern as `test/watch_outbox_swift_test.dart`).

**Produces:**

```swift
enum LoadKind { case barbell, dumbbell, stack, plate }          // init(equipment: String?)
enum LoadColour: String { case blue, green, yellow, orange, red, brown, purple, black }
enum WorkoutLogic {
  static func oneRepMax(_ kg: Double, _ reps: Int) -> Double     // moved from WatchStore.evaluatePR
  static func colour(kg: Double, best: Double) -> LoadColour
  static func size(kg: Double, best: Double, kind: LoadKind) -> Double   // 0...1
  static func bump(_ kg: Double, by: Int, fast: Bool, kind: LoadKind) -> Double
  static func platesPerSide(_ kg: Double) -> [Double]
  enum RestPhase: Equatable { case tired, recovering, almostReady, ready, count(Int), done }
  static func rest(remaining: Double, total: Double) -> RestPhase
  struct Changes: Equatable { let setsLeft: Int; let added: [String]; let swapped: [String]; let extraSets: [String: Int] }
  static func changes(payload: WatchJSON) -> Changes
  enum FinishStep { case askSets, askKeep, result }
  static func nextStep(_ c: Changes, routineId: String?, setsConfirmed: Bool) -> FinishStep
}
struct HeartSummary { let average: Int; let highest: Int; let samples: [[Int]]   // [second, bpm]
  static func make(_ raw: [[Int]], maxPoints: Int = 120) -> HeartSummary?
  var json: WatchJSON }
```

- [ ] **Step 1: Failing checks** in `main.swift`:

```swift
expect(colour(kg: 20, best: 100) == .blue);   expect(colour(kg: 50, best: 100) == .green)
expect(colour(kg: 60, best: 100) == .yellow); expect(colour(kg: 70, best: 100) == .orange)
expect(colour(kg: 78, best: 100) == .red);    expect(colour(kg: 85, best: 100) == .brown)
expect(colour(kg: 92, best: 100) == .purple); expect(colour(kg: 100, best: 100) == .purple)
expect(colour(kg: 100.25, best: 100) == .black); expect(colour(kg: 60, best: 0) == .blue)
expect(size(kg: 20, best: 100, kind: .barbell) == 0)
expect(bump(30, by: 1, fast: false, kind: .dumbbell) == 30.25)
expect(bump(30.25, by: 1, fast: true, kind: .dumbbell) == 32)
expect(bump(20, by: -1, fast: false, kind: .barbell) == 20); expect(bump(0, by: -1, fast: false, kind: .stack) == 0)
expect(platesPerSide(85) == [25, 5, 2.5]); expect(platesPerSide(20) == [])
expect(rest(remaining: 84, total: 90) == .tired); expect(rest(remaining: 44, total: 90) == .recovering)
expect(rest(remaining: 12, total: 90) == .almostReady); expect(rest(remaining: 4.5, total: 90) == .ready)
expect(rest(remaining: 2.4, total: 90) == .count(3)); expect(rest(remaining: 0, total: 90) == .done)
expect(HeartSummary.make([]) == nil); expect(HeartSummary.make([[0, 0], [5, 0]]) == nil)
expect(HeartSummary.make([[0, 100], [5, 140]])!.average == 120)
// 1000 samples: at most 120 points, and the highest one survives the shortening
```

  Plus `changes`: a skipped set only → `setsLeft`; a set added → `extraSets`; an exercise without `watch_exercise_origin == "routine"` → `added`; swapped → `swapped`, not `added`. `nextStep` with no routine id never returns `.askKeep`.

- [ ] **Step 2:** `sh tool/watch_logic_selftest.sh` — FAIL, functions missing.
- [ ] **Step 3:** Implement. `WatchStore.evaluatePR` uses `oneRepMax`. `makeExercise` marks routine exercises `origin: "routine"`; `addExercise` marks `origin: "added"` or `"swapped"` with `replacedName`; `appendSet` marks the set `added: true`.
- [ ] **Step 4:** Run again — PASS. Commit `feat(watch): workout rules with checks`.

### Task 2: Phone side

**Files:** Create `watch_lift_history.dart`, `session_merge.part.dart`, `workout_heart_summary.dart`, `workout_heart_repository.dart`. Modify `wear_workout_sync_service.dart` (`_exerciseJson`, routine list, session payload), `apple_watch_workout_sync.part.dart`, `templates_repository.dart`. Test: `test/apple_watch_workout_sync_test.dart`, new `test/watch_lift_history_test.dart`, `test/keep_in_routine_test.dart`.

**Produces, phone to watch:** per exercise `equipment`, `restSeconds`, `lastWeight`, `lastReps`, `bestOneRepMaxKg`; per routine `routineId` (also on scheduled entries); per message `rpeEnabled`. Missing values are left out, not sent as 0.

**Produces, watch to phone (final message):** `heartRate: {average, highest, samples}`, `keepInRoutine: true`, `routineId`, `notes: [String]`, and per set `tools: [String]`.

```dart
Future<LiftHistory?> WatchLiftHistory.of(ExerciseCatalogData exercise); // last working set; own 1RM, else best estimate
Future<void> TemplatesRepository.keepSessionChanges({required int templateId, required int sessionId});
WorkoutHeartSummary? WorkoutHeartSummary.fromJson(Map<String, dynamic>? json);
Stream<WorkoutHeartSummary?> WorkoutHeartRepository.watch(int sessionId); // from apple_watch_sessions.payload_json
```

- [ ] **Step 1: Failing tests**
  - Lift history: last finished working set, warm-ups ignored; a typed-in 1RM beats the estimate; never done → null.
  - Final message with `heartRate` → `watch(sessionId)` gives average 126, highest 153.
  - **Session already ended on the phone**, then the watch's final message arrives → heart rate is stored; sets, end time and calories unchanged.
  - Heart rate is in no synced table and not in the outgoing queue.
  - `keepSessionChanges`: added exercise appended, extra set appended, swapped exercise replaced in place; a skipped set removes nothing; existing target weights unchanged.
  - Same message twice → one extra set. Routine deleted → workout saved, no crash.
  - Two tools on a set → two accessories attached. Notes are appended to the session notes as "Incline press, set 3: Felt heavy".
- [ ] **Step 2:** Run the three files — FAIL.
- [ ] **Step 3:** Implement. In the "already ended" early return, update only `heartRate` in the stored payload. The merge runs inside the same `applyOnce` transaction.
- [ ] **Step 4:** Run them plus `test/wear_sync_contract_test.dart test/wear_workout_sync_service_test.dart` — PASS. Commit `feat(watch): send last lifts, receive heart rate and routine changes`.

### Task 3: Record the heart rate

**Files:** Modify `WorkoutHealth.swift`, `WatchStore.swift`. Test: `tool/watch_logic_selftest/main.swift`.

**Produces:** `WorkoutHealth.summary: HeartSummary?`, `WorkoutHealth.isLive: Bool` (a reading in the last 15 s).

- [ ] **Step 1:** Failing check for `HeartLog.append(_ log: [[Int]], second: Int, bpm: Int) -> [[Int]]`: one sample per 5 seconds, 0 bpm ignored, time never goes backwards.
- [ ] **Step 2:** Run — FAIL. Implement, run — PASS.
- [ ] **Step 3:** In `didCollectDataOf`, append and write to disk under `heartLog[id]` every 30 s. `recover()` loads it. `clear(_:)` removes it.
- [ ] **Step 4:** `finish()` puts `heartRate` into the final message before `health.finish`. Average and highest come from HealthKit's own statistics when present, otherwise from the log. Discard sends none.
- [ ] **Step 5:** Commit `feat(watch): keep the heart rate of the workout`.

### Task 4: Look, and the set screen

**Files:** Create `Design/*`, `Workout/SetScreen.swift`, `Workout/ValueStrip.swift`, `WatchDemo.swift`. Copy both font files into the watch target (`UIAppFonts` in the watch `Info.plist`).

**Produces:** `SetScreen(exercise: Int, set: Int)`, `WeightShape(kind:colour:size:)`, `ValueStrip(value:onBump:)`, `HxTheme`, launch argument `-demo <screen>`.

- [ ] **Step 1:** Fonts and theme. Demo mode opens any screen with the sample Push A workout.
- [ ] **Step 2:** `WeightShape` for barbell, dumbbell, stack and plate; size and colour from `WorkoutLogic`.
- [ ] **Step 3:** `SetScreen` as in the spec. Crown changes the ringed value. Previous, next, swipe between sets. Haptic click per step, success on Log set.
- [ ] **Step 4:** Exercises in time, distance or calories show those strips instead of weight and reps.
- [ ] **Step 5:** Build for the watch simulator, take pictures at 40, 44 and 49 mm with values 7.5, 102.25, 0 and a never-done exercise. Expected: no cut text, strip in the same place while the value is big.
- [ ] **Step 6:** Commit `feat(watch): new set screen`.

### Task 5: Rest

**Files:** Create `Workout/RestScreen.swift`. Modify `WatchStore.saveSet`.

- [ ] **Step 1:** `saveSet` uses the exercise's `restSeconds`, or 90, and starts no rest when an already completed set is edited.
- [ ] **Step 2:** Ring, words, "Ready?" and 3-2-1 from `WorkoutLogic.rest`, all from the end time so it stays right after the wrist drops. Haptic on 3, 2, 1 and a stronger one at 0. Then the next set opens.
- [ ] **Step 3:** Pictures at 84, 44, 12, 4 and 3 seconds. Commit `feat(watch): rest from tired to ready`.

### Task 6: Stack, options, add and swap

**Files:** Create `Workout/StackScreen.swift`, `Workout/OptionsScreen.swift`. Reduce `WatchSetView` to "More details".

- [ ] **Step 1:** Stack with a column per exercise and a plus column; tap a column to select, Continue or Go to it.
- [ ] **Step 2:** Options in the spec's order. Set style shows the nine drawn styles, then the watch's other existing styles. RPE hidden unless `rpeEnabled`; RPE is rounded to 0.5.
- [ ] **Step 3:** Add and swap from the synced catalogue: same muscle first where known, voice search, picture where there is one.
- [ ] **Step 4:** More details and Remove exercise work as today. Commit `feat(watch): workout overview and options`.

### Task 7: Finish and result

**Files:** Create `Workout/FinishScreens.swift`, `ResultScreen.swift`, `HeartScreen.swift`, `RecordScreen.swift`. Modify `WatchStore.finish(discard:keepInRoutine:)`.

- [ ] **Step 1:** Finish follows `WorkoutLogic.nextStep`. Logging the last set goes the same way.
- [ ] **Step 2:** Discard needs a second tap and returns Home with "Workout discarded", not "Workout finished".
- [ ] **Step 3:** Result with six tiles. No heart rate → the two heart tiles are hidden. The Apple Health line shows the real `availability` text, never "Saved" before it is.
- [ ] **Step 4:** Records open the record screen instead of an alert.
- [ ] **Step 5:** Pictures of each. Commit `feat(watch): finish questions and result`.

### Task 8: Heart rate in the phone's result

**Files:** Create `lib/features/workouts/presentation/widgets/workout_heart_card.dart`. Modify `workout_finish_view.dart`, `workout_history_view.dart`. Test: `test/features/workouts/workout_heart_card_test.dart`.

- [ ] **Step 1: Failing test:** the card shows "126", "average", "153", "highest" and a graph; with no data it takes no space; fits at 320 pt width and text scale 1.3, Standard and Sage.
- [ ] **Step 2:** Run — FAIL. Implement with `hx` tokens. Run — PASS.
- [ ] **Step 3:** Show it in the finish view and in workout history. The view refreshes by itself when the watch data arrives late.
- [ ] **Step 4:** Commit `feat(workouts): heart rate in the workout result`.

### Task 9: On the founder's watch

- [ ] **Step 1:** Analyse clean, `dart run tool/check_structure.dart`, full `flutter test` from the internal clone, both Swift checks, code review of the diff.
- [ ] **Step 2:** `flutter build ios`, install on iPhone and watch.
- [ ] **Step 3: Founder trains with it.** To confirm: heart rate moves during sets; the result shows average and highest on both; Apple Health has one workout with heart rate and calories; the Move ring counts it; once finished from the phone instead; "Keep in routine" changed the routine.
- [ ] **Step 4:** Fix what he finds. Update `docs/apple-watch.md`.

---

## Stage 2: Everything else

### Task 10: Home and body

**Files:** Create `Home/HomeScreen.swift`, `Home/MoreScreen.swift`, `Home/WorkoutsScreen.swift`, `Body/ReadinessScreen.swift`, `Body/MusclesScreen.swift`, `Body/FastingScreen.swift`.

**Produces:** `HomeTile: String, CaseIterable { workout, food, readiness, water, fasting, heart }`; `HomeScreen(tiles: [HomeTile])`.

- [ ] **Step 1:** Home shows one card state, never both. Tile text inside the corners at every size.
- [ ] **Step 2:** Workouts, readiness, muscles (map shapes from `body_map_geometry.dart`), fasting. Now Playing, settings, sync status and last workout move to the second page's end.
- [ ] **Step 3:** No data from the phone yet → "Open Herculex on your iPhone", never zeros.
- [ ] **Step 4:** Pictures, commit `feat(watch): new Home and body screens`.

### Task 11: Food and watch face

**Files:** Create `Food/*.swift`. Modify `HerculexWatchWidgets.swift`.

- [ ] **Step 1:** Food, protein week, water, log food, Rambler. Portion and meal choice stay available. Rambler picks the meal by the time of day, not always lunch.
- [ ] **Step 2:** Bars are empty at 0, not full.
- [ ] **Step 3:** Watch face pieces in the new look, "7 of 19 sets" during a workout.
- [ ] **Step 4:** Pictures, install, commit `feat(watch): new food screens and watch face`.

---

## Stage 3: Your own version

### Task 12: Layout and colours travel to the watch

**Files:** Create `lib/features/watch/domain/watch_layout.dart`, `application/watch_layout_provider.dart`. Modify `wear_sync_service.dart`, `AppleWatchBridge.swift`, `WatchStore.receive`, `HxTheme.swift`. Test: `test/features/watch/watch_layout_test.dart`.

**Produces:** message kind `layout`: `{version, updatedAtEpochMs, tiles: [{id, shown}], colours: "phone" | theme id, palette, switches: {heart, weightColours, autoRest, askKeep, rpe}}`.

- [ ] **Step 1: Failing tests:** roundtrip; unknown tile ids kept, not dropped; missing tiles added at the end; "phone" sends the current palette and again when the phone's theme or design changes; newest edit wins between phone and watch.
- [ ] **Step 2:** Implement and pass. Android ignores the new message.
- [ ] **Step 3:** The watch obeys each switch: heart off hides the live heart rate but still records it; weight colours off draws the weight in the theme colour; automatic rest off starts no rest; ask to keep changes off never asks and never saves to the routine; RPE as in Task 6.
- [ ] **Step 4:** Commit `feat(watch): layout and colours from the phone`.

### Task 13: "My watch" page and hold to arrange

**Files:** Create `lib/features/watch/presentation/views/my_watch_view.dart`, `widgets/watch_preview.dart`, `Home/EditHomeScreen.swift`. Modify `routes.dart` and the settings page.

- [ ] **Step 1: Failing widget test:** drag Heart to the top changes the preview; hiding a tile removes it; picking Sage recolours the preview; "Weight, reps and Log set" have no switch.
- [ ] **Step 2:** Build the page with tabs Home, Workout, Colours. Pass.
- [ ] **Step 3:** Hold a tile on the watch: up, down, hide. The change reaches the phone.
- [ ] **Step 4:** Final checks as Task 9 Steps 1–2, install, commit `feat(watch): arrange your watch`.

---

## Known limits

- Heart rate recorded before this update has no graph from the watch.
- Heart rate stays on this iPhone, so a new phone will not show it for old workouts. Apple Health still has it.
- "Keep in routine" is asked only for workouts that came from a routine, not for free workouts.
- Heart rate, haptics and Apple Health can only be proven on the real watch.
