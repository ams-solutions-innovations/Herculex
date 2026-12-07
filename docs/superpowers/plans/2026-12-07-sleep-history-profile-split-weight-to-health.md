# Sleep history, Profile/Settings split, weight → Health — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Past nights' sleep shows up (not only last night), Profile holds only the profile with Settings behind a gear, and a weight logged in Herculex also lands in Apple Health / Health Connect.

**Architecture:** Three independent parts, one branch each, mergeable in any order. Part A adds a pure night-grouping function and a once-a-day 30-night sleep backfill inside `HealthService.runDailySync`. Part B strips every non-profile section out of `ProfileView`, adds a gear to its header, and moves the three entries Settings was missing into its sub-pages. Part C adds `HealthService.writeWeightToHealth` and one `logBodyweight` entry point that every user-typed weigh-in goes through.

**Tech Stack:** Flutter 3.44 (`~/flutter-3.44/bin/flutter`), Riverpod, drift, `health` plugin via `HealthAdapter`.

**Spec:** Founder feedback 2026-12-07 (this conversation):
1. "Importalo mi je samo last night's sleep in ne ostale noči."
2. "Profile mora biti profile, ostalo je če klikneš na settings in potem se ti odprejo sub pages for different categories." Entry point chosen: **gear icon top-right**.
3. "Ko logam weight mi mora tudi na Apple Health." (The plus menu already has *Log weight*; the gap is the Health write.)

## Findings (what the code does today)

- **Sleep:** `HealthService.runDailySync` ([health_service.dart:149](../../../lib/features/health/data/health_service.dart#L149)) reads one window, yesterday 10:00 → now, and stores the total under **today's** `dateIso` only. Nothing ever reads earlier nights, so `health_samples` holds one `sleep_hours` row per day the app happened to be opened. Sleep view, Insights, Labs, TDEE and weekly report all read those rows.
- **Profile:** the mobile list ([_body.part.dart:543-783](../../../lib/features/profile/presentation/profile_view/_body.part.dart#L543)) carries App Appearance, Notifications, Your Data, Gym Buddy, Library, a Settings row and Account under the profile form. Settings ([settings_view.dart](../../../lib/features/settings/presentation/settings_view.dart)) already has the sub-pages; they only miss **Weekly reports**, **Import workouts**, the **Health apps** tile and **Switch account**.
- **Weight:** `quickLogWeight` ([quick_log_weight.dart](../../../lib/features/measurements/presentation/quick_log_weight.dart)) writes the drift row only. `HealthDataType.WEIGHT` is requested **read-only** (`_readWriteTypes` in health_service.dart:85). Android already declares `WRITE_WEIGHT`; iOS `NSHealthUpdateUsageDescription` does not mention weight.

## Global Constraints

- Flutter: `~/flutter-3.44/bin/flutter`; analyze with `~/flutter-3.44/bin/dart analyze lib test tool scripts docs` (whole-project analyze crashes on the Mac). 0 errors.
- `dart format` only the files you touched. `git restore outputs/` after `flutter test`.
- No hand-written file over 600 lines. `health_service.dart` is already 789: new `HealthService` code goes in new `part` files under `lib/features/health/data/health_service/`.
- Time through `Clock`; calendar-day math through `addDays` / `calendarDaysUntil`. No new `DateTime.now()`.
- Imports `package:herculex/...`; routes via `AppRoutes.*`.
- No permission prompt without the user acting. A refused Health permission never blocks logging and never opens Settings.
- Health writes only when `HealthService.hasOwnGrant` is true (Health Connect's grant outlives an account switch).
- Risk: A = MEDIUM, B = LOW, C = **HIGH** (Health permission set + `Info.plist`): founder approval before merge.

## Review Focus

1. **A manually entered night must survive the backfill.** `health_samples` has no source column, so the backfill only fills dates with no `sleep_hours` row → test in Task A2.
2. **Existing Android users must not lose auto-sync.** Adding WEIGHT write to the permission set that `checkHasPermissions` checks would make Health Connect answer `false` and silently stop every sync → `checkHasPermissions` keeps the old set; test in Task C1.
3. **A weight Herculex wrote must not come back as an import.** After the user deletes a weigh-in in Herculex, the next sync would re-import Herculex's own Health sample → `readWeightSamples` skips our own source; test in Task C1.
4. **A nap is not a night.** A 15:00 nap belongs to that day; a nap ending 17:30 the day before must not inflate today → cutoff test in Task A1.
5. **Phone + watch double-recording** (overlapping stages from two sources) must not be counted twice → overlap test in Task A1.

---

## Part A — Sleep history (branch `fix/sleep-history`)

### Task A1: Group sleep intervals into nights

**Files:**
- Create: `lib/features/health/domain/sleep_nights.dart`
- Test: `test/features/health/sleep_nights_test.dart`

**Interfaces:**
- Produces: `const sleepDayCutoffHour = 18;` and
  `Map<String, double> sleepHoursByNight(Iterable<(DateTime, DateTime)> intervals)` → `{dateIso: hours}`.
  Rule: drop intervals with `end <= start`; sort; merge overlapping/touching intervals (same algorithm as today's `_readSleepHours`, minutes / 60); assign each merged block to the date of its **end**, moved to the next calendar day (`addDays(1)`) when `end.hour >= sleepDayCutoffHour`. `dateIso` is `yyyy-MM-dd` local. Plain Dart, no Flutter import.

- [ ] **Step 1: Write the failing tests**

```dart
test('a night 23:00–07:00 belongs to the day you woke', () {
  expect(sleepHoursByNight([(DateTime(2026, 12, 5, 23), DateTime(2026, 12, 6, 7))]),
      {'2026-12-06': 8.0});
});
test('three nights become three days', () {
  final r = sleepHoursByNight([
    (DateTime(2026, 12, 3, 23), DateTime(2026, 12, 4, 6)),
    (DateTime(2026, 12, 4, 23), DateTime(2026, 12, 5, 7)),
    (DateTime(2026, 12, 5, 22), DateTime(2026, 12, 6, 6, 30)),
  ]);
  expect(r, {'2026-12-04': 7.0, '2026-12-05': 8.0, '2026-12-06': 8.5});
});
test('a 15:00 nap counts for that day, one ending 18:30 for the next', () {
  final r = sleepHoursByNight([
    (DateTime(2026, 12, 6, 14), DateTime(2026, 12, 6, 15)),
    (DateTime(2026, 12, 6, 17, 30), DateTime(2026, 12, 6, 18, 30)),
  ]);
  expect(r, {'2026-12-06': 1.0, '2026-12-07': 1.0});
});
test('overlapping phone and watch stages are counted once', () {
  final r = sleepHoursByNight([
    (DateTime(2026, 12, 5, 23), DateTime(2026, 12, 6, 7)),   // phone
    (DateTime(2026, 12, 5, 23, 30), DateTime(2026, 12, 6, 3)), // watch
  ]);
  expect(r, {'2026-12-06': 8.0});
});
test('zero-length and inverted intervals are ignored', () {
  final t = DateTime(2026, 12, 6, 3);
  expect(sleepHoursByNight([(t, t), (t, t.subtract(const Duration(hours: 1)))]), isEmpty);
});
```

- [ ] **Step 2:** `~/flutter-3.44/bin/flutter test test/features/health/sleep_nights_test.dart` → FAIL (file missing).
- [ ] **Step 3:** Implement `sleepHoursByNight` as specified.
- [ ] **Step 4:** Same command → PASS.
- [ ] **Step 5:** `git commit -m "feat(health): group sleep intervals into nights"`

### Task A2: Backfill the last 30 nights during the daily sync

**Files:**
- Create: `lib/features/health/data/health_service/_sleep_nights.part.dart` (extension on `HealthService`, `part of '../health_service.dart'`)
- Modify: `lib/features/health/data/health_service.dart` — add the `part`, replace the body of `_readSleepHours` to use `sleepHoursByNight` and take today's key, call the backfill at the end of `runDailySync`
- Test: `test/features/health/health_sleep_read_test.dart` (extend; make `_IPhoneHealth.getHealthDataFromTypes` also filter points to those overlapping `[startTime, endTime]`)

**Interfaces:**
- Consumes: `sleepHoursByNight`, `sleepDayCutoffHour` (A1).
- Produces: `Future<int> backfillSleepNights({int nights = 30})` on `HealthService` — returns how many days it wrote. Field `String? _sleepBackfilledOn` on `HealthService` (dateIso of the last run, in memory).
  - Reads the same five sleep types as `_readSleepHours` from `today.addDays(-nights)` at `sleepDayCutoffHour` to `today` at 00:00 (today's own night stays the daily read's job, which may still overwrite it).
  - Writes a `sleep_hours` row only for dates that have none (one query for the existing dates, then inserts in one transaction). Never deletes.
  - Runs at most once per calendar day: `runDailySync` calls it when `_sleepBackfilledOn != todayIso`, sets the field after success. A failed read returns 0 and leaves the field unset; it never fails `runDailySync`.
- `_readSleepHours(midnight, endTime)`: same query window as today; value = `sleepHoursByNight(...)[todayIso]`; `empty` when absent. The existing 5.5 h test must keep passing.

- [ ] **Step 1: Write the failing tests** (same file, `FakeClock(DateTime(2026, 12, 7, 12))`, points built with the existing `_stage`)

```dart
test('past nights are imported, not only last night', () async {
  // SLEEP_LIGHT 23:00–07:00 ending on Dec 4, 5, 6 and 7
  await service.runDailySync();
  expect(await sleepRows(db), {
    '2026-12-04': 8.0, '2026-12-05': 8.0, '2026-12-06': 8.0, '2026-12-07': 8.0,
  });
});
test('a night entered by hand is not overwritten', () async {
  await SleepRepository(db, clock).saveManualSleep(dateIso: '2026-12-05', totalHours: 6.0);
  await service.runDailySync();
  expect((await sleepRows(db))['2026-12-05'], 6.0);
});
test('the 30-night read runs once a day', () async {
  await service.runDailySync();
  await service.runDailySync();
  expect(health.sleepReadsFrom.where((d) => d.isBefore(DateTime(2026, 12, 6))).length, 1);
});
test('a failing backfill does not fail the daily sync', () async {
  // health throws only for windows starting before Dec 6
  final read = await service.runDailySync();
  expect(read.sleepHours.isAvailable, isTrue);
});
```

`sleepRows(db)` is a local helper: `{dateIso: value}` of `kind == 'sleep_hours'`. `health.sleepReadsFrom` records `startTime` of each read containing a sleep type (add to `_IPhoneHealth`).

- [ ] **Step 2:** `~/flutter-3.44/bin/flutter test test/features/health/health_sleep_read_test.dart` → new tests FAIL.
- [ ] **Step 3:** Implement as specified.
- [ ] **Step 4:** Same command → all PASS. Then `~/flutter-3.44/bin/flutter test test/features/health test/features/sleep test/features/analytics` → PASS.
- [ ] **Step 5:** `git commit -m "fix(health): import the last 30 nights of sleep, not only last night"`

---

## Part B — Profile is the profile, Settings behind a gear (branch `feature/profile-settings-split`)

### Task B1: Give Settings everything Profile used to hold

**Files:**
- Modify: `lib/features/settings/presentation/data_library_settings_view.dart` — add tiles **Weekly reports** (`AppRoutes.weeklyReports`, `Icons.calendar_view_week_rounded`), **Import workouts** (`AppRoutes.workoutImport`, subtitle `From other apps, and your import history`), and `HealthAppsTile()` when `platformCapabilitiesProvider.hasHealthPlatform`, all in the data card next to Insights/Cloud sync.
- Modify: `lib/features/settings/presentation/account_settings_view.dart` — add a **Switch account** tile (`Icons.swap_horiz_rounded`, `confirmSignOut(context, ref, switchAccount: true)`) directly above Sign Out, signed-in only.
- Modify: `lib/features/settings/presentation/settings_view.dart` — Data & Library subtitle: `Health apps, sync, import, export, libraries`.
- Test: `test/features/settings/settings_views_test.dart`

- [ ] **Step 1: Failing tests**: extend `'Data & Library holds sync, export and the libraries'` with `'Weekly reports'`, `'Import workouts'`, `'Health Connect'` (tests run as Android); add `'Account offers Switch account when signed in'` expecting `find.text('Switch account')`.
- [ ] **Step 2:** `~/flutter-3.44/bin/flutter test test/features/settings/settings_views_test.dart` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Same command → PASS.
- [ ] **Step 5:** `git commit -m "feat(settings): weekly reports, import, health apps and switch account in Settings"`

### Task B2: Strip Profile down and add the gear

**Files:**
- Modify: `lib/features/profile/presentation/profile_view/_body.part.dart` — mobile list ends at `_SaveButton`; delete the App Appearance, Notifications, Your Data, Gym Buddy & Friends, Library, Settings and Account sections. Desktop: remove `_DesktopQuickActionsCard` and `_DesktopToolsCard` from the left column (the rail already carries the tools).
- Modify: `lib/features/profile/presentation/profile_view/_identity.part.dart` — `_AvatarHeader` and `_DesktopIdentityCard` get a top-right `IconButton(icon: Icon(Icons.settings_rounded), tooltip: 'Settings', onPressed: () => context.push(AppRoutes.settings))`, min 48×48. Delete `_DesktopQuickActionsCard`, `_DesktopToolsCard`.
- Modify: `lib/features/profile/presentation/profile_view.dart` — drop imports that become unused (`analyze` lists them).
- Delete: `lib/features/profile/presentation/widgets/profile_account_card.dart` and `test/features/profile/widgets/profile_account_card_test.dart` once nothing references them (Switch account now lives in Settings → Account, B1).
- Modify copy that points at the old place: `onboarding_permission_step.dart:74` → `'Settings, under Data & Library.'`; doc comments in `workout_import_view.dart:33` and `health_apps_tile.dart:8` → `Settings → Data & Library`.
- Test: `test/features/settings/settings_views_test.dart` (the profile test at ~line 195), `test/features/onboarding/onboarding_permissions_test.dart:235` (`contains('Data & Library')`).

- [ ] **Step 1: Failing tests**: rewrite the profile test to
  - expect `Body Stats`, `Biological Sex`, `Activity Level` still present;
  - expect `findsNothing` for `App Appearance`, `Your Data`, `Library`, `Gym Buddy & Friends`, `Widget Theme`, `Export Data (JSON)`;
  - tap `find.byTooltip('Settings')` and expect the Settings hub (`find.text('Data & Library')`).
- [ ] **Step 2:** Run both test files → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run both files plus `test/features/auth/ghost_mode_screens_test.dart` and `test/features/profile` → PASS. `dart run tool/check_structure.dart` → clean.
- [ ] **Step 5:** `git commit -m "feat(profile): profile only, settings behind a gear"`

---

## Part C — A logged weight goes to Apple Health / Health Connect (branch `feature/weight-to-health`) — HIGH, founder approval

### Task C1: `HealthService.writeWeightToHealth` and own-source filtering

**Files:**
- Create: `lib/features/health/data/health_service/_weight_write.part.dart`
- Modify: `lib/features/health/data/health_service.dart` — add the `part`; add `_connectPermissions` (= `_syncPermissions` with WEIGHT as `READ_WRITE`) and use it **only** in `requestPermissions`. `checkHasPermissions` keeps `_syncPermissions`.
- Modify: `lib/features/health/data/health_service/_weight_samples.part.dart` — skip points whose `sourceId == herculexHealthSourceId`.
- Modify: `ios/Runner/Info.plist` — `NSHealthUpdateUsageDescription`: `Record completed workouts, body weight, hydration, and nutrition data to Apple Health.`
- Modify: `test/support/fake_health_adapter.dart` — record `writes` (`List<({HealthDataType type, num value, DateTime at})>`), `writeAuthorized` (answer of `hasPermissions` for a WEIGHT `READ_WRITE` check, default `true`), `authorizationRequests` already exists; return `true` from `writeHealthData`.
- Test: `test/features/health/health_weight_write_test.dart`

**Interfaces:**
- Produces: `const herculexHealthSourceId = 'com.ams.herculex';` (iOS bundle id and Android applicationId are both this) and
  `Future<bool> writeWeightToHealth({required double kg, required DateTime at})` on `HealthService`:
  1. `!hasOwnGrant` → `false`, no plugin call.
  2. `hasPermissions([WEIGHT], permissions: [READ_WRITE])`; if not `true` → `requestAuthorization` for the same; still not granted → `false`.
  3. `writeHealthData(value: kg, type: WEIGHT, startTime: at, endTime: at)` (plugin default unit for WEIGHT is kg — confirm against the `health` version in `pubspec.lock` with Context7 before writing).
  4. Any exception → `false`. Never throws.

- [ ] **Step 1: Failing tests**

```dart
test('writes the weight in kg when the account connected Health', ...);
  // grants: remembered true → writes == [(WEIGHT, 82.4, at)]
test('does nothing without the account\'s own grant', ...);
  // grants: none → writes empty, authorizationRequests == 0
test('asks for write access once when only read was granted', ...);
  // writeAuthorized = false, authorize = true → authorizationRequests == 1, one write
test('a refused write permission returns false and does not throw', ...);
  // writeAuthorized = false, authorize = false → false, writes empty
test('checkHasPermissions does not demand weight write access', ...);
  // adapter answers false only when the permission list contains WEIGHT READ_WRITE → checkHasPermissions() is true
test('readWeightSamples skips samples Herculex wrote itself', ...);
  // one point sourceId 'com.ams.herculex', one 'com.withings' → only the Withings kg
```

- [ ] **Step 2:** `~/flutter-3.44/bin/flutter test test/features/health/health_weight_write_test.dart` → FAIL.
- [ ] **Step 3:** Implement as specified.
- [ ] **Step 4:** Same command, then `test/features/health` → PASS.
- [ ] **Step 5:** `git commit -m "feat(health): write body weight to Apple Health and Health Connect"`

### Task C2: One `logBodyweight` for every weigh-in the user types

**Files:**
- Create: `lib/features/measurements/application/log_bodyweight.dart`
- Modify: `lib/features/measurements/presentation/quick_log_weight.dart` — replace the `logMeasurement` + `invalidate` lines with `await logBodyweight(ref, value)`.
- Modify: `lib/features/measurements/presentation/metric_detail_view.dart:535` — the bodyweight branch (`WeightPickerSheet`) uses `logBodyweight` too.
- Test: `test/features/measurements/log_bodyweight_test.dart`

**Interfaces:**
- Consumes: `writeWeightToHealth` (C1).
- Produces: `Future<void> logBodyweight(WidgetRef ref, double kg)`:
  date = `clockProvider` now as `yyyy-MM-dd`; `measurementsRepositoryProvider.logMeasurement(metric: 'bodyweight')`; `ref.invalidate(latestBodyweightProvider)`; then, if `platformCapabilitiesProvider.hasHealthPlatform`, `unawaited(healthService.writeWeightToHealth(kg: kg, at: now))`. The drift write never waits on, or fails because of, Health.
- Not changed on purpose: the Health import (`syncHealthWeights`), profile-form saves (`LocalProfileRepository.save(syncToLog)`), body-fat AI. Edits and deletes of an existing weigh-in are not mirrored to Health (Health has no update; deleting needs the sample uuid we do not store).

- [ ] **Step 1: Failing tests** (ProviderScope with `FakeClock(DateTime(2026, 12, 7, 8, 30))`, test DB, `HealthService` on `FakeHealthAdapter` with a remembered grant):
  - `'logs today\'s bodyweight and mirrors it to Health'` → one `bodyweight` row `2026-12-07` = 82.4; adapter `writes` has one WEIGHT 82.4.
  - `'a Health failure still keeps the weigh-in'` → adapter `writeHealthData` throws; the row exists.
  - `'no Health write on a platform without Health'` → capabilities override `hasHealthPlatform: false`; `writes` empty.
- [ ] **Step 2:** `~/flutter-3.44/bin/flutter test test/features/measurements/log_bodyweight_test.dart` → FAIL.
- [ ] **Step 3:** Implement and switch the two call sites.
- [ ] **Step 4:** Same command, then `test/features/measurements test/features/dashboard test/features/health` → PASS.
- [ ] **Step 5:** `git commit -m "feat(measurements): logged weight also goes to Apple Health"`

---

## Finish (each branch)

- [ ] `~/flutter-3.44/bin/dart analyze lib test tool scripts docs` → 0 errors; `dart run tool/check_structure.dart` clean; full `flutter test > /tmp/…log` → no new failures; `git restore outputs/`.
- [ ] Merge to master (`merge: <branch>`), update `TASKS.md` / open-items plan.
- [ ] iPhone check by founder (one OTA build with all three): Sleep screen shows the past week; Profile ends at Save with ⚙ top-right; plus → Log weight → first time iOS shows the Health sheet with *Weight* write → the weigh-in appears in Apple Health → Browse → Body Measurements → Weight, source Herculex.
