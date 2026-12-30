# Herculex Lessons

## A third design, and shapes filled with text colours — 2026-12-30

- **Status tokens are tuned as text colours.** Filling a shape with one and
  drawing its details in the page colour gave near-black eyes on bright discs
  at night, and near-black discs by day. Fill shapes with a wash of the colour.
- **Open a drift database in `setUp`, not inside `testWidgets`.** A throwaway
  render test hung for ten minutes on it, and `--timeout` did not stop it.
- **Check a see-through surface as it composites.** Contrast against the token
  alone passes for a fill the gradient shows through.

## Adding a second Simplified design — 2026-12-30

- **Run the whole suite, not the design tests.** Several tests loop over
  `HxDesign.values`, so a new value is checked in files that never mention it.
  `test/design_system/` passed while the dashboard, sleep and watch tests had
  nine failures.
- **`design == HxDesign.sage` usually means `design.isSimplified`.** Auto night,
  widget theme sync and the day/night setting all did. Grep for it.
- **A design without drawings lays out shorter pages**, so widgets far down get
  built in tests for the first time. That is how the sleep-against-RPE header
  overflow showed up.
- **A card that only its tint or shadow separated vanishes** when a design has
  white tiles and no shadows.
- **Look at a rendered image before calling a design done.** Grey cards and a
  button in the wrong font passed every test. A throwaway widget test with
  `FontLoader` and `RenderRepaintBoundary.toImage` is enough.

## A bug photo from someone else's phone — 2026-12-30

- **Check the current code before fixing.** The striped "overflowed" warning
  only shows in debug builds; here the bug had been fixed five days earlier and
  the phone ran an older build.

## A test that cannot fail for the reason it was written — 2026-12-24

- **A button fix that did nothing passed its test.** `FilledButton.tonal` and
  `FilledButton` both read `filledButtonTheme`, so swapping them changes no
  colour; the faint button came from a `Theme` override in the card around it.
  The test pumped the button alone and was green before the change. Pump the
  widget the user sees, and watch the test fail on the old code.
- **`hxInk(colour)` is checked against a plain card only.** Text on a wash of its
  own colour needs `tint:` (the wash's alpha), or it lands under 4.5:1. The
  literal-colour guard cannot see this; `test/design_system/sage_wash_text_test.dart`
  measures the real box under the text.

## Migration fixtures and invariants that live outside the schema — 2026-08-19

- **A precondition asserted only in the migration step that first needed it
  is not an invariant, it's a coincidence.** `pending_sync_ops` has no Dart
  primary key beyond its autoincrement `id`; the `ON CONFLICT(entity_type,
  entity_id)` in all three outbox triggers is backed by a hand-made unique
  index. That index was created in `onCreate` and in the `from < 25` block —
  but `installSyncTriggers` also runs from the `from < 27` block, so an
  upgrade starting at v25 or v26 got triggers whose conflict target did not
  exist, and died on the first write to any synced table. Real devices all
  happened to pass through v25, which is why only the generated fixtures
  caught it. Fix: the function that writes the triggers now asserts the index
  they depend on, so the two cannot drift apart again.
- **`drift_dev schema dump` captures Drift-declared entities only.** Any
  index, trigger or constraint created through `customStatement` is invisible
  to `drift_schemas/*.json`, so a fixture built with `SchemaVerifier.startAt`
  is missing every one of them. That is not a fixture bug to work around —
  it is the fixture correctly showing that the artifact isn't part of the
  declared schema, and it is exactly how the bug above surfaced.
- **Work added to `beforeOpen` runs against every fixture, not just real
  databases.** The unconditional `ExerciseImporter.runFromAsset` refresh (so
  catalogue-only releases land without a migration) turned every hand-rolled
  narrow fixture — `schema_v21_test.dart` stamps down six tables — into a
  hard "no such table: exercise_catalog" on open. Guard such work on the
  table actually existing (`sqlite_master` lookup, the same idiom
  `installSyncTriggers` already used), never with a blanket `try/catch`,
  which would also swallow a genuinely broken importer.

## Cloud Sync (RB-02) Lessons — 2026-08-13

- **A pulled row and a locally-edited row look identical to a SQLite
  trigger.** `_applyPulledRow` writes a pulled row with a plain
  `INSERT ... ON CONFLICT DO UPDATE`, which fires the same outbox trigger a
  real local edit would. This left a phantom `pending_sync_ops` entry after
  every first-time pull, which then made the tombstone logic's local-wins
  check treat a freshly-arrived row as having an unpushed edit — silently
  blocking deletes for it. Any "apply a remote write via the same code path
  as a local write" design needs to purge its own echo, symmetrically on
  *every* write direction (delete already did this; upsert didn't). Caught
  only by the live round trip, not by any unit test against the fake — the
  fake didn't reproduce the trigger's behavior faithfully enough. Lesson:
  when a fake backend exists specifically to keep tests fast, periodically
  run the real thing anyway, because faithfulness gaps in the fake are
  exactly where bugs hide.
- **`flutter_test` blocks all real HTTP by default.** `TestWidgetsFlutterBinding`
  installs a `_MockHttpOverrides` that fails every request with a fake 400,
  specifically to stop widget tests from accidentally hitting the network.
  A test that *needs* a real request (ours does — it's the whole point) must
  `HttpOverrides.global = null;` after `ensureInitialized()`. It's set once
  at binding init, not reset per test, so doing this once in `main()` is
  enough for the whole file.
- **Two devices seeded from the same bundled assets can legitimately produce
  the same local autoincrement id for their first custom row.** Don't assert
  id divergence as proof that FK resolution worked — assert the *resolved
  relationship* (child's FK column equals the parent's actual local id),
  which holds regardless of whether the raw numbers happen to match.
- **Supabase dashboard "Add user" → "Create new user" needs "Auto Confirm
  User" checked**, or the account exists with a password set but
  `signInWithPassword` still rejects it (unconfirmed email). Fixable after
  the fact without recreating the user: `update auth.users set
  email_confirmed_at = now() where email = ...` (note: `confirmed_at` itself
  is a generated column, can't be set directly). A wrong/mistyped password
  can similarly be forced via `pgcrypto`:
  `update auth.users set encrypted_password = extensions.crypt('pw',
  extensions.gen_salt('bf')) where email = ...` — any valid bcrypt hash
  works, GoTrue reads the cost from the hash itself.
- **Realtime's first channel subscription on a fresh client can take several
  seconds** (websocket handshake + Realtime's own RLS authorization round
  trip). A 2-second warm-up before asserting hint delivery was too tight;
  5 seconds with a 30-second overall timeout was reliable. Keep this kind of
  assertion in its own opt-in test, isolated from the rest of a suite — it's
  the one piece of sync verification that's inherently timing-dependent
  rather than logic-dependent.
- **Proving RLS needs two real, distinct authenticated accounts** — there is
  no way to fake "a different user" when `user_id` has a foreign key to
  `auth.users`. One account can prove push/pull/delete; it cannot prove
  isolation.
- **The Supabase dashboard's "Total: N users (estimated)" footer is not a
  live count.** It comes from a stale `pg_class.reltuples` estimate and can
  read wildly wrong (10) right after a table's first writes when the real
  count (verified via SQL) is 1. Don't trust it for anything; query
  `auth.users` directly when the actual number matters.
- **Real device/emulator testing still isn't avoidable for everything.**
  Three things — sign-in actually starting the sync service, the Profile
  badge rendering, and offline/reconnect behavior — are about the app's own
  wiring, not the sync engine, and nothing headless can reach them. Extensive
  automated coverage narrows what manual testing is *for*; it doesn't
  eliminate the need for it.

## Watch Sync Lessons

- Wear Data Layer sync must avoid bidirectional reuse of the same durable path. DataClient can notify the writer too, so phone-to-watch and watch-to-phone state paths must remain distinct.
- Use MessageClient for fast active workout updates and DataClient for durable fallback. The fast path gives immediate UI feedback; the durable path catches reconnects.
- Avoid multiple `fireImmediately` listeners pushing active workout snapshots at session creation. If two async pushes both compute `isStart`, duplicate start messages or empty-first snapshots can happen.
- Mark a session as synced before awaiting expensive snapshot construction or platform sends. This closes the `START` vs `UPDATE` race.
- Do not emit JSON keys with null values unless every parser handles `JSONObject.NULL`. The watch parser crashed on `rpe: null`, dropping the entire phone-to-watch update.
- Inbound remote snapshots should not be immediately echoed back. Use a short suppression window while applying remote state.
- Persist inbound watch session state on the Android phone side, not only in Dart callbacks. Wearable listener services can receive data while Flutter is not running.
- Start time is part of workout session state. Include `startedAtEpochMs` in sync payloads so the watch timer does not reset when adopting a phone-started workout.
- UI navigation and state sync are separate concerns. Watch updates can persist quietly, but an explicit/active session should navigate the user to the active workout screen when the app is open.
- Always install/update both phone and watch APKs when testing cross-device behavior.

## Local Build Lessons

- On this machine, default `java.exe` points to Java 26 and breaks Gradle/Kotlin script parsing.
- Use `C:\Program Files\Android\Android Studio\jbr` as `JAVA_HOME` for Android compile checks.
- The active Wear OS source is under `android/wear`, not the older separate `herculex-wear` tree.
- `flutter run` / `flutter build apk` does not build or install the Wear module on its own — `android/app/build.gradle.kts` hooks `:wear:assembleDebug`/`:wear:assembleRelease` onto the phone's own assemble tasks so the watch module can no longer go stale silently. (The obvious fix, `wearApp(project(":wear"))`, is deprecated in AGP and slated for removal in 9.0, and only ever supported the legacy Wear 1.x auto-push-install model anyway — it does nothing for a standalone Wear OS 3+ app like this one.) Installing the built APK onto the watch is still a separate `adb install` step.
- Two Gradle projects (`android/wear` and the now-retired `herculex-wear`) once declared the same `applicationId = "com.ams.herculex"`, so building/installing one from Android Studio silently overwrote the other on the watch. When phone→watch sync fails but food/macros still work, suspect a stale watch APK before suspecting the code — check `adb shell dumpsys package com.ams.herculex | grep lastUpdateTime` against when you last built the *correct* module.
- Phone→watch workout state travels on two channels that must both be implemented on the watch: DataClient `/herculex/state/active_workout` (durable) and MessageClient `/herculex_active_session_start|update|end` (fast path). A watch build missing `onMessageReceived` **or** the `MESSAGE_RECEIVED` intent-filter drops the fast path entirely and silently.
- MessageClient paths must start with the manifest's declared `pathPrefix` (`/herculex`) or they are silently undeliverable — no error, no log, the message just never arrives. `WearSyncPaths.kt` constants must stay byte-identical between `android/app` and `android/wear`.
- Gradle module `build/` directories get accidentally `git add`ed if nobody's watching (`herculex-wear/app/build/`, `android/wear/build/` both were, one containing a build from a previous app package name). `android/*/build/` and `android/build/` are now gitignored — if a build directory shows up in `git status`, gitignore it before committing, don't just move on.
- Working on external FAT/exFAT/APFS portable drives creates macOS `._*` AppleDouble resource fork sidecars that corrupt Git pack indices and pollute `git status`. Always include `._*` and `.AppleDouble` in `.gitignore` and run `find . -name "._*" -delete` prior to index operations.

## Authentication, Spam Prevention & Rate Limiting Lessons

- **Never rely exclusively on backend validation for registration fields.** Client-side pre-flight validation via `AuthValidator` (RFC 5322 regex for email, 2–30 char whitelisting for display names, 8–72 char length guards for passwords) stops malformed or bloated requests before they touch the network or trigger expensive cryptographic hashing routines on the server.
- **Enforce a password ceiling (72 characters max).** Bcrypt ignores input beyond 72 bytes. Allowing unbounded password lengths exposes authentication endpoints to algorithmic CPU exhaustion (Denial of Service) during password hashing.
- **Client-Side Anti-Hammering (Double-Tap Debouncing + Consecutive Failure Lockouts).** Users or automated UI scripts can fire duplicate network requests on button taps. Enforcing an in-flight flag (`_authBusy`) and a sliding-window failure lockout (`AuthRateLimiter` 30s lockout after 5 failures) prevents race conditions, credential brute-forcing, and unnecessary API consumption.
- **TextField `maxLength` with `counterText: ''`.** Flutter `TextField` displays character counter widgets by default when `maxLength` is specified. Setting `counterText: ''` in `InputDecoration` enforces native OS keyboard-level character limits without altering visual UI styling.

## GDPR Article 9 & App Store Privacy Architecture Lessons

- **Keep high-frequency motion traces and media strictly local.** Full accelerometer/gyroscope raw samples (`rep_motion_samples`) and food/progress photos contain biometric and sensitive lifestyle markers. Storing them exclusively in local SQLite/Drift—never syncing them to Supabase—completely removes cloud GDPR Article 9 special-category compliance overhead and eliminates massive cloud storage bills.
- **Separate HealthKit/Health Connect aggregation from raw health storage.** Herculex only records computed daily metabolic summaries (burned kcal, step totals) rather than raw medical or biometric telemetry, preserving user privacy while fulfilling personalized macro recommendations.
- **Never couple separate app properties in privacy documentation.** Projects must maintain clear and distinct privacy boundaries. In-app data governance copy and web-hosted privacy policies must be project-specific and transparent ("loud and clear") without cross-referencing unrelated apps.


## Turning health research into app logic — 2026-12-08

From planning sleep intelligence ([plan](docs/superpowers/plans/2026-12-08-sleep-intelligence.md)).

- **Check an LLM research report against the SDK before designing on it.**
  The Gemini report said iOS 27 exposes HRV as RMSSD. `health` 13.3.1 has
  no iOS RMSSD type: iOS gives SDNN, Health Connect gives RMSSD. The two
  are different measures, so they get separate baselines and are never
  pooled. Read the plugin's `heath_data_types.dart` (sic) first.
- **The plugin's units differ by platform.** iOS blood oxygen comes back
  as a 0–1 fraction and Android as 0–100. Android skin temperature is
  baseline + delta, or delta alone when the device gives no baseline.
  Normalise in one pure function and test each quirk.
- **A new Health type gets its own permission set.** Adding a type to the
  set that `checkHasPermissions` checks makes Health Connect answer "not
  granted" for everyone who connected earlier, and sync stops without a
  word (same trap as the weight write on 2026-12-07).
- **`loggedAt` is when food was logged, not when it was eaten.** Anything
  that needs eating time (late meal, caffeine timing) uses `eaten_at`
  (Phase 1B), the meal slot, or asks the user. Labs already refuses to infer
  times from it. Worse, the old optional time row (setting
  `nutrition_log_timestamp_v1`, off by default) *overwrote* `loggedAt`, so
  for old rows the two meanings can't be told apart: leave them untimed,
  never backfill. One column, one meaning.
- **Read for every consumer before adding a value to a shared table.** A
  `scale` pose in `progress_photos` would have gone straight into the
  body-fat AI through `getRecentPhotos`. Grep every reader of the table,
  not just the screen you're changing.
- **SharedPreferences sync only through the `SyncedPreferenceKeys`
  allowlist.** A new prefs key holding health data (tags, trials) stays
  local only while its name matches no synced prefix (`meal_` is one).
  Pin that with a test.
- **Research gives directions, not thresholds.** Every constant the papers
  don't fix goes in one params class, labelled heuristic with its reason.
  The old `SleepScoreEngine` used an 8 h goal for everyone and fixed deep
  and REM bands (15–25 %, 20–25 %), while the research says sleep need
  runs 7.3–9.3 h per person and wrist-measured stages are estimates.
- **Strain is not a diagnosis.** A higher sleeping heart rate with lower
  HRV looks the same after alcohol, hard training, stress or the start of
  an illness. Even in prospective studies, an illness alert was right only
  4–10 % of the time. Look for several body systems moving together over
  several nights, and list possible contributors instead of naming a cause.

## Health Connect and unattended runs — 2026-12-09

- **On Android the `health` plugin returns an empty list when a read fails.**
  Never treat an empty answer as "no data": keep what is already stored, signal
  by signal.
- **Health Connect gives nothing older than 30 days before the first grant**
  without `READ_HEALTH_DATA_HISTORY`. A long back-fill needs it.
- **A permission request that includes an already-granted type reports success
  even if the user declines everything new.** Check the new types one by one.
- **`drift_dev schema dump` can hang after writing the JSON.** Check the file,
  then kill it.
- **Check the weekly usage limit before a multi-agent run.** One implementer
  plus one reviewer per task cost about 300–500k tokens a task; five tasks and
  one phase review used the rest of a nearly full week.

## Sleep intelligence build — 2026-12-12

- **Production can run older code than git.** The live `gemini-analyze` had
  no transport, no labs kind and an older check-in validation. Download it
  (`functions download … --use-api`) and diff before any deploy; here every
  live-only line traced to a commit git had already replaced.
- **Supabase CLI.** 3.6.0 does not see the stored login: use
  `npx supabase@3.5.0`. In agent mode a deploy stops with a consent error until
  it is re-run with `--yes` (the person's standing permission covers it).
- **A reply check built for another contract is not strict enough.** The
  weekly report's number check allows the integers 0–60 and reads numbers out
  of id strings. For the sleep coach that let `22:22`, `30 min`, "2 nights"
  (from `spo2`), `5,6`, fullwidth digits and "two drinks" through. Read numbers
  from numeric values only, require every clock time to be in the payload,
  refuse decimal commas, non-ASCII digits and spelled-out quantities, and
  NFKC-normalise first. The banned-phrase list needs the curly apostrophe too.
- **Two copies of one list drift.** The banned phrases live in Dart and in the
  Edge Function; a Deno test now reads the Dart file and compares them.
- **A refusal should not cost a quota unit twice.** The guard's 422 spent one
  of five daily units; one regeneration inside the same unit is cheap.
- **Cached AI text needs a basis.** A reply stored per night went stale when
  evening tags or the outlook changed. Store what it was written from and show
  it only while that still matches. Capture the `ProviderContainer` before the
  await so a reply that arrives after the page closed is still kept.
- **New `DateTime` columns go in `dateTimeColumns`** of the sync table specs,
  or they sync as the wrong type.
- **The physique legacy migration runs on every launch** and moves every
  `progress_photos` row: a new photo pose (the scale photo) has to be excluded
  there, in the gallery and in the AI scan.
- **Riverpod.** Reading a lazy provider, or invalidating one while it builds,
  hangs: check `ref.exists` and `hasValue` first. `WidgetRef` and `Ref` are
  different types, so cross-caller functions are exposed as a
  `Provider<Future<void> Function()>`.
- **exFAT SSD.** `._*` files inside `.git` give "non-monotonic index" errors;
  delete them before every git command there. `flutter test` does not run on
  the SSD at all: build and test in a worktree on the internal disk.
- **The no-verify hook** blocks a `git commit` command that also holds a `-n…`
  token (even `find -name`). Run the commit on its own.
- **Structure checks catch UI habits:** `showSnackBar` is refused (use
  `AppNotice`, and let a test run the notice's timer out), and a file past 600
  lines is a violation, so a new interface can force a split.

## 2026-12-12 — account gate and account data choice

- **A new gate has more than one door.** The router gate did not cover widgets,
  notification buttons, app shortcuts or the watch; the watch was found only by
  the final review. Anything that reads or writes account data without the
  router has to ask `appUnlockedProvider` or follow the account phase.
- **Static channel handlers outlive their provider.** Blocking the watch in the
  channel itself held; asking each sender would have missed some.
- **A check that passes unwired proves nothing.** The first watch assertion
  (`syncWorkouts` = `[]`) was also what an empty database sends. Assert
  something only the new code produces.
- **Flutter on the exFAT SSD** can also fail with "Unable to delete
  …/ios/Flutter/ephemeral/Packages/.packages". Mirror the tree to the internal
  disk and test there.


## 2026-12-14 — sleep and Labs wording

- **A source-scanning wording guard misses a word right after `\n`.** The
  escape letter glues to it (`\nBaseline`), so the word boundary never matches.
  Decode escapes before matching.
- **Screen text is not only in `presentation/`.** State names, limitations and
  protocols built in `domain/` and `data/` reach the screen too, and a saved
  experiment keeps the sentence it was created with.
- **`flutter test` can run on the exFAT SSD** if `._*` files in `lib`, `test`,
  `assets`, `tool` and `scripts`, plus `build/native_assets`,
  `build/unit_test_assets` and both `Flutter/ephemeral/Packages`, are deleted
  first (replaces the note above that it does not run there at all).

## 2026-12-14 — Sleep tab

- **Tab numbers hide outside the provider writes.** Android home-screen widgets
  send their own numbers (`openTab` in `HxWidgetProvider`), and `index != 2`
  comparisons passed a guard that only looked for assignments. Name the tab
  everywhere, and translate native numbers in `MainTab.fromWidgetArg`.
- **A phone build needs no push.** The APFS clone can fetch a branch straight
  from the SSD repo: `git fetch <ssd-repo-path> <branch>`.

## 2026-12-14 — morning check-in

- **A notification button writes from another isolate.** The open app's
  SharedPreferences cache does not see it: `reload()` on resume before reading.
- **A new `DayExposure` needs an entry in `outlook_suggestions.dart`**, or the
  "every exposure with advice has it" test fails.
- **The commit hook reads `-n` anywhere on the line as `--no-verify`** (`grep -n`,
  `find -name`). Run `git commit` as its own command.
- **`dart analyze <single files>` crashes the analysis server here.** Analyze the
  folders: `lib test tool scripts docs`.
- **iPhone drops every notification tap** unless
  `UNUserNotificationCenter.current().delegate` is set. Setting it also shows
  notifications over the open app, and iOS 14+ goes by `presentBanner` and
  `presentList` (both on by default), not `presentAlert`.

## 2026-12-14 — new Sleep page

- **Look at a new page before the phone does.** A throwaway widget test that
  saves PNGs caught a repeated sleep-debt line, night bars from zero that hid
  every difference, and a higher HRV shown as a warning.
- **A page test that reaches `todaysScheduledWorkoutProvider` must override
  it**, or `LocalDayNotifier` leaves a pending timer and the test fails.
- **`intl` exports its own `TextDirection`.** In a file that paints text,
  import it with `show DateFormat`.

## 2026-12-14 — new Insights page

- **One number, one calculation.** Insights and Trends each worked out the
  weight pace their own way and gave goal dates a week apart. The outlook now
  reads the same trend the chart draws.
- **Screen tests that stub the reads prove nothing about the reads.** Test the
  providers too, in a plain `test` against an in-memory database. A widget test
  over drift-backed cards hangs, so override their providers there.
- **`flutter test` can fail on the SSD** ("Unable to delete
  ios/Flutter/ephemeral/..."). Run the suite from a fresh clone on the internal
  disk.
- **`router.dart` sits near the 600-line limit.** Give a feature's new routes
  their own file, as `insights_routes.dart` does.

## 2026-12-20 — Sleep history

- Exercise date changes through the page controls in widget tests so the
  same provider container observes both nights. With an externally owned
  container, unmount the page and pump one event turn to let Riverpod
  dispose the last history subscription before the timer check.

## 2026-12-23 — Exercise artwork tools

- **`tool/generate_exercise_artwork.ps1` must check shipped `.webp` files, not
  only intermediate `.png` outputs.** Otherwise exercises whose artwork is
  already committed under `assets/images/exercises/<slug>.webp` get
  regenerated whenever the staging folder is empty.
- **Keep `tool/import_exercise_artwork.py`'s `MANIFEST` path in sync when files
  move.** After moving `exercise_artwork_manifest.dart` into
  `lib/features/workouts/presentation/widgets/`, the importer still pointed at
  `presentation/exercise_artwork_manifest.dart`.
- **Large domain/repository files (`calisthenics_progression.dart`,
  `templates_repository.dart`) stay under the 600-line limit via `.part.dart`
  splits** (`calisthenics_progression/paths.part.dart`,
  `templates_repository/session_export.part.dart`).
- **Windows generated plugin registrants** (`linux/`, `macos/`, `windows/`)
  can show up as modified solely from LF/CRLF normalization; check
  `git diff --ignore-cr-at-eol --stat` before assuming plugin changes.

## 2026-12-23 — Insight claims, test output, iOS build

- **A "weeks of data" floor from first to last date is fooled** by one old entry
  beside a recent burst. Require one unbroken stretch (`hasSolidStretch`,
  `lib/core/utils/evidence_stretch.dart`).
- **A link between sleep and a lift reads progress as sleep** unless long and
  short nights are compared within the same short period, and chance spread is
  ruled out (a shuffle test).
- **`flutter test` ends with "All other tests passed!" when tests are skipped.**
  A script waiting for "All tests passed" never finishes; match "tests passed".
- **"Watch companion app found" in the build output does not mean it shipped.**
  Check that `Runner.app/Watch` exists.
