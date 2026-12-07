# Import workouts from Apple Health / Health Connect (B1)

Parent: `2026-12-07-open-items.md`, task B1. Design approved by the founder
2026-12-07.

## What the user gets

- Profile → Your Data → **Import workouts** gets a second section, "From Apple
  Health" (Android: "From Health Connect"), above the import history.
- One button, **Continue**, reads the last 90 days (Android: 30) and shows the
  workouts Herculex does not have yet. Each has a checkbox, ticked by default.
- Nothing is written until **Import N workouts**. Undo works as for Hevy.
- An imported entry is a summary: activity, start and end, kcal, distance, the
  app that recorded it. No sets, so PRs and volume do not change. The weekly
  workout streak counts it.
- Opening it shows that summary. It has no "send to Health" button (that would
  write the workout back into Health as a second copy) and no workout report.

## Home card (founder chose this 2026-12-07, over "fully automatic")

So a workout done without Herculex does not cost the streak.

- "Workout found in Apple Health": activity, duration, day and time, recording
  app. **Add** (one tap) and a close button. Newest first, one at a time.
- Shown only with `hasOwnGrant`; the card never opens a permission prompt.
- Looks back 7 days. Leaves out walks and anything under 10 minutes (a watch
  records those on its own); the import screen still lists them.
- Added or closed is remembered (Health uuid, SharedPreferences), so an entry
  the user deleted or undid is not offered again. The import screen still is.
- Add writes through the same repository and logbook as the screen, so Undo
  works. Refreshes after each health auto-sync and when sessions change.

## Rules

- Requires `HealthService.hasOwnGrant` (Health permission belongs to the phone,
  sessions are synced to the account). Without it, Continue runs
  `requestPermissions` first; a refusal never blocks and never opens Settings.
- Skipped: workouts Herculex wrote itself (source starts `com.ams.herculex`),
  ones overlapping **any** existing session (logged or imported, including one
  still running), and ones already imported (same Health uuid).
- Two Health entries overlapping each other (watch and Strava recording one
  run) become one: the one with more data, then the longer one.
- A later Hevy import **replaces** a Health summary of the same workout
  (overlap of at least half the shorter one), only if that summary has no
  exercises and no photo.
- No schema change, no Supabase migration, no new permission in
  `AndroidManifest.xml` or `Info.plist`.

## Not in this version

Heart rate; more than 30 days on Android (needs `READ_HEALTH_DATA_HISTORY`);
writing anything without a tap.

## Files

| File | Change |
|---|---|
| `workout_import/domain/imported_workout.dart` | `ImportSource.appleHealth` / `.healthConnect`, `isHealth`; `ImportedWorkout.externalId`, `.caloriesKcal`; `sourceKey` uses `externalId` when set |
| `workout_import/domain/health_workout_selection.dart` (new) | pure: own-write filter, one of overlapping entries, overlap share |
| `workout_import/data/health_workout_mapper.dart` (new) | `HealthDataPoint` → `ImportedWorkout` |
| `workout_import/data/workout_import_repository.dart` | health overlap rule, `caloriesBurned`, replace summaries on a set import, preview returns the fresh list |
| `workout_import/application/health_import_providers.dart` (new) | state and controller for the section |
| `workout_import/presentation/health_import_panel.dart` (new) | the section |
| `workout_import/presentation/workout_import_view.dart` | show the section when the platform has Health |
| `workouts/presentation/views/workout_history_view.dart` | summary block; hide sync and report for Health entries |
| `workout_import/data/handled_health_workouts_store.dart` (new) | ids added or closed |
| `workout_import/presentation/missed_workout_card.dart` (new) | the Home card |
| `dashboard/presentation/dashboard_view.dart` | place the card under the weekly report card |

## Tasks (test first, one commit each, branch `feature/health-workout-import`)

- [ ] 1. Domain: sources, `externalId`, selection rules. `test/features/workout_import/health_workout_selection_test.dart`
- [ ] 2. Mapper. `test/features/workout_import/health_workout_mapper_test.dart`
- [ ] 3. Repository: overlap rule, calories, undo, Hevy replaces summary. Extend the repository tests.
- [ ] 4. Controller + panel: grant gate, nothing written before confirm, unticked rows left out. `test/widgets/health_import_panel_test.dart`
- [ ] 5. Session detail for a Health entry. `test/widgets/health_session_detail_test.dart`
- [ ] 6. Home card: filters, add, close, never prompts. `test/widgets/missed_workout_card_test.dart`
- [ ] 7. `dart analyze`, full `flutter test`, structure check, merge, push, build, send.
