# Next-session prompts — 2026-12-02

## Evening update: read this first

A second session ran on the evening of 2026-12-02. Its record is in
`.planning/STATE.md` → "Session update — 2026-12-02 evening".
- It **replaces** the execution order and **W1** below. W1's Hevy CSV part
  shipped; what's left is W1b.
- P5R, P3 and the morning founder checks further down still stand.
- P7 and P2 get the deltas in this section.

### Execution order (evening)

1. **Founder: device check of the evening build** (`b05d83e2`). The list is
   below. Every fix from this evening is unproven on a phone until then.
2. **P5R**: unchanged (below).
3. **P7**: permissions. Part of step (a) is done; read "P7 delta" first,
   then the 2026-12-01 prompt.
4. **P3**: unchanged.
5. **P2**: Google sign-in on iOS, which now also unblocks Google Calendar on
   iPhone. Still BLOCKED on the founder's iOS OAuth client id. See "P2 delta".
6. **W1b**: design importing Apple Health / Health Connect workouts into
   Sessions. The prompt is below; it replaces W1.

### Founder device checks (evening build)

- **Camera.** Barcode scanner → "Grant camera permission" shows the iOS
  dialog. Settings → Herculex then has a Camera row, and scanning works. Do
  the same with the Gym Buddy QR scanner.
- **Apple Health.** Connect once, then kill and relaunch the app.
  Integrations and the Apple Health page both say connected. Steps update
  without tapping sync, which shows auto-sync is running.
- **Calendar on iPhone.** The Google Calendar card says it isn't set up on
  iPhone yet, and Connect is disabled. Nothing crashes. The "On this phone"
  calendars still connect.
- **Vivid Green, light mode.** Card edges are visible against the
  background.
- **Hevy import.** Use a **test account**, not the founder's own profile.
  (Founder, 2026-12-02: his own Hevy file was only an example; never import
  his data.)
  1. Workouts → Sessions → "Import from Hevy", pick a Hevy export CSV, and
     import it.
  2. A session shows "Imported from Hevy".
  3. Undo in Profile → Your Data → Import workouts removes them.

### P7 delta (anchors re-verified on `b05d83e2`)

- **Done in `b05d83e2`:** `ios/Podfile:49` (post_install) appends
  `PERMISSION_CAMERA=1`, `PERMISSION_EVENTS=1` and
  `PERMISSION_EVENTS_FULL_ACCESS=1` to `GCC_PREPROCESSOR_DEFINITIONS`.
  - Built in the Mac copy: the Pods project carries `PERMISSION_CAMERA=1`.
  - Installed on the iPhone 15. The founder device check is OWED.
- **Still to do in P7 step (a):** append `PERMISSION_MICROPHONE=1`,
  `PERMISSION_SPEECH_RECOGNIZER=1` and `PERMISSION_NOTIFICATIONS=1` to the
  same list. Steps b–e are unchanged.
- **Anchors** (they replace the 2026-12-01 ones):
  - `ios/Podfile:49`: the macro list.
  - `lib/services/platform/workout_notification_service.dart:184`:
    `requestAlertPermission: false`.
  - `lib/services/platform/workout_notification_service.dart:255`:
    `requestNotificationsPermission()`, Android only.
  - `lib/features/onboarding/presentation/views/onboarding_view.dart:25`:
    `enum _Step`.
  - `lib/features/nutrition/presentation/views/barcode_scanner_view.dart:68`
    and `lib/features/buddy/presentation/buddy_join_scanner_view.dart:54`:
    `Permission.camera.request()`.
  - `lib/features/workouts/data/device_calendar_backend.dart:44`.
  - `lib/features/health/data/health_service.dart:117`:
    `requestPermissions`. It now remembers the grant; see STATE.
  - `lib/features/nutrition/data/speech_to_text_service.dart:77`:
    `initialize()`.
- **Dead hypothesis:** the iOS usage strings are fine. `Info.plist` already
  has camera and all three calendar keys.

### P2 delta

The blocker and steps are the 2026-12-01 P2 prompt's. Its anchors hold,
with one correction: `CFBundleURLTypes` is `ios/Runner/Info.plist:41`, and
the scheme to extend is the `CFBundleURLSchemes` array at `:48`.

**Additionally, Google Calendar.**
- What happened: two device crashes on 2026-12-02,
  `Runner-2026-12-02-153346.ips` and `Runner-2026-12-02-212259.ips`.
  Connect Google Calendar → `GIDSignIn signInWithOptions` raised an
  NSException → abort.
- What `775b7733` added: `GoogleSignInCalendarAuth.isConfiguredFor`
  (`lib/features/workouts/data/google_calendar_auth.dart:29`), wired at
  `lib/features/workouts/application/calendar_providers.dart:132`. It applies
  the same rule as `supabase_auth_service.dart:166`.
- What unlocks it: once `GOOGLE_IOS_CLIENT_ID` is defined and the reversed id
  is in `Info.plist`, the calendar's Connect button enables itself. No other
  change is needed.
- Extra device check for P2: Calendar settings → Connect Google Calendar →
  picker → the "Herculex" calendar is created, and nothing crashes.

## W1b: Design how Apple Health / Health Connect workouts become sessions

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
Flutter: ~/flutter-3.44/bin/flutter
Branch: docs/health-workout-import (new, from master)
Phase/plan: none yet. The output proposes a GSD phase.

GOAL
An approved design, written to docs/health-workout-import-plan-<date>.md,
plus a new phase appended to .planning/ROADMAP.md. It covers turning
workouts other apps save to Apple Health / Health Connect (Apple Fitness,
and Garmin or Strava through Health) into Herculex sessions, each counted
once. No app code.

EVIDENCE
Founder, 2026-12-02: wants workouts from apps "such as Hevy or Apple
Fitness" in Herculex.
- The Hevy CSV import shipped in fe55545f (lib/features/workout_import/).
- Health workouts are still read only for recovery and CNS load, never as
  sessions: health_service.dart:187 readWorkouts, consumed through
  health_providers.dart:91 externalWorkoutsProvider.
- Traced 2026-12-02: the recovery engines (recovery_providers.dart:26, :51)
  and analytics_providers.dart:79 add Health workouts on top of logged
  sessions with no time-overlap check.

LOC
- lib/features/health/data/health_service.dart:187 readWorkouts
- lib/features/health/data/health_service.dart:249 writeWorkoutToHealth:
  Herculex's own exports, which are read back
- lib/features/health/application/health_providers.dart:91, :109: the 14-day
  and 60-day reads
- lib/features/workout_import/data/workout_import_repository.dart:43
  sessionUuidFor (deterministic uuid v5)
- lib/features/workout_import/data/workout_import_repository.dart:213 _plan
  (skips duplicates and overlaps)
- lib/features/workout_import/data/workout_import_repository.dart:124 undo
- lib/features/workout_import/domain/imported_workout.dart:7 ImportSource,
  :24 importedNotePrefix, :28 importSourceOf (the source marker lives in the
  notes)
- lib/data/local/database.dart:129 schemaVersion 54

WHY
Apple Fitness, Garmin and Strava users don't see their cardio in Herculex's
week. Recovery already counts it, but Sessions doesn't.

HOW
Use superpowers:brainstorming with the founder, then
superpowers:writing-plans. The design must answer:
a. Summary-only sessions (type, start/end, kcal, distance, HR; no sets): how
   they look in Sessions, and what they do to PRs (nothing) and to weekly
   volume.
b. Counting once:
   - Herculex's own Health exports must be filtered out by source and by
     time overlap.
   - Recovery/CNS already count Health workouts through
     externalWorkoutsProvider. An imported Health workout must count once,
     so pick one path.
   - Hevy also writes its workouts to Apple Health, so someone who imported
     the Hevy CSV must not get the same workouts again from Health.
c. Whether v1's "no schema change" approach still holds, or this import
   earns real columns (source, external id). v1 put the source in a notes
   prefix, used a deterministic sessionUuid, and kept the logbook per device
   in preferences. Real columns mean a schema bump 54 → 55 with all five
   chores in CLAUDE.md, and a Supabase migration (WorkoutSessions is synced).
d. Direct APIs (Strava OAuth through an Edge Function, Garmin, Hevy's Pro API
   key): a verdict only. Check current docs, not memory.
Already done, don't redo: the Hevy CSV format, its exercise mapping, the
logbook and Undo.

VERIFICATION
The founder approves the doc, a ROADMAP phase is appended, and `git diff
--stat master` shows no lib/ changes.

RULES
- Do ONLY this task (design). Stop once the doc is approved and merged.
- Risk: MEDIUM. Founder approval of the design is REQUIRED before any code.
- Never import the founder's own Hevy or Health data.
```

---

Session record (morning): `.planning/STATE.md` → "Session update — 2026-12-02".
Previous list: `.planning/sessions/2026-12-01-NEXT-PROMPTS.md` (P2, P3, P7 are
carried over from it, unchanged except for the anchors corrected below).

## Execution order

1. **Founder: device check of the 2026-12-02 build** (see Founder actions).
   Everything merged today is unproven on a phone until then.
2. **P5R: finish account-switch verification.** Founder-gated: it deletes
   two production Auth accounts. Run once the founder confirms the addresses.
3. **P7: permissions on iPhone and in onboarding.** Ready. Prompt text in the
   2026-12-01 file; use the corrected anchors below.
4. **P3: notice when a confirmation link fails.** Ready. Prompt text in the
   2026-12-01 file; its anchors still hold on `master` today.
5. **P2: Google sign-in on iOS.** BLOCKED on the founder's iOS OAuth client
   ID. Don't run it in parallel with P3 (both edit
   `supabase_auth_service.dart`).
6. **W1: design workout import** (Apple Health / Health Connect, Garmin,
   Strava, Hevy, pre-existing history). Design only, no code; independent of
   the others, so it can run in parallel with P3 or P7.

Done since the 2026-12-01 list: **P5** (account-switch isolation, merged
2026-12-02) and **P6** (opaque page transitions, `fd86d21d`). Both still owe a
device check.

### Anchor corrections for P7 (re-verified 2026-12-02 on `cae38293`)

PR #4 shifted two of P7's anchors; the rest still hold:
- `lib/features/health/data/health_service.dart:104` `requestPermissions`
  (was :103)
- `lib/services/platform/workout_notification_service.dart:181-186` `init()`
  with `request*Permission: false` (was :181-184), and `:250-255` the
  Android-only `requestNotificationsPermission()` (was :248-253)

## Founder actions (not prompts)

- **Device check of build `cae38293` on the iPhone:**
  - Back-swipe Profile → Settings → Account, and Profile → Gym Buddy / My
    Gyms: nothing from the screen underneath shows through.
  - Profile → Exercise Library (and Insights, Measurements, Fasting,
    Supplements, Labs): it slides in, has a back button, and swipe-back works.
  - Account screen and the bottom of Profile: "Signed in as" with the whole
    email on one line.
  - Profile → Your Data → Apple Health opens Health Integrations.
  - Martin's PR #4, now merged. Its three unticked device checks, verbatim
    from the PR:
    - Reopen a past workout from history, kill the app, relaunch: the
      workout is still marked as being edited, and "Done editing" restores
      its original end time.
    - With a supplement reminder set, let a background notification action
      fire: the next reminder is at local time, not UTC.
    - Open the Gym Buddy hub on an install that had demo data: the demo
      buddies and PRs (Sara Vidmar, Luka Novak, Miha Kranjc) are gone, and
      the hub says friends are not live yet. Expected: PR #4 deletes them.
- **PR #4 is merged** (founder's call, 2026-12-02). Tell Martin; his branch
  `fix/code-review-2026-11-29` is deleted.
- Still open from 2026-12-01: Google Cloud iOS OAuth client (unblocks P2);
  Supabase Site URL still `http://localhost:3000` (before the web ships).

---

## P5R — Finish the account-switch verification

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: master (no code expected)
Phase/plan: none. Follows plan 20261201-account-switch-isolation (P5)

GOAL
Both 2026-12-01 test accounts are gone from Supabase Auth, and the founder
has run P5's device sequence (step e) on the 2026-12-02 build and it passed.

EVIDENCE
P5's VERIFICATION (2026-12-01-NEXT-PROMPTS.md, section P5) requires
"the founder's device test (step e) passes; both test accounts are gone
from Supabase Auth". The P5 code merged on 2026-12-02 (commits db6f1aa5 ..
12871821) but no session record says either step happened. Ask the founder
first whether they already did.

LOC
- Supabase project ref ldzgyzigvbwofbswitrv (NOT jioesomepkauponjrena)
- P5 step e text: .planning/sessions/2026-12-01-NEXT-PROMPTS.md, P5 HOW e

WHY
Founder decision 2 (2026-12-01): delete BOTH accounts, the original Gmail
one (A) and the one made that evening (B), A's data included. Until then
production holds data from the account-switch bug.

HOW
1. Ask the founder for the two email addresses and get an explicit yes for
   each deletion. Never infer them from logs.
2. Delete through the Supabase dashboard or the Auth admin API. Check
   whether user-owned rows cascade (supabase/migrations) and say what was
   removed.
3. Founder runs step e on the phone: Clear All Data → sign up A → onboard →
   sign out → sign up B → onboarding (not A's profile) → sign out → sign in
   A → A's data. Then airplane mode right after a sign-in → ghost mode.
Traps: a bug found here goes to a new fix branch with a failing test
first; don't patch on master.

VERIFICATION
- The founder confirms both deletions in chat; the dashboard shows
  neither address.
- The founder reports step e passing (or a screenshot of where it fails).

RULES
- Risk CRITICAL (production Auth). Founder approval REQUIRED before any
  deletion or production query. Do ONLY this task.
- On failure use superpowers:systematic-debugging.

Report at the end: what was deleted (with the founder's confirmation),
device result, any follow-up prompt.
```

---

## W1 — Design how workouts from elsewhere get into Herculex

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: docs/workout-import-design (new, from master)
Phase/plan: none yet. The output proposes a new GSD phase.

GOAL
An approved design, written to docs/workout-import-plan-<date>.md, plus a
new phase appended to .planning/ROADMAP.md, for bringing workouts done
elsewhere into Herculex's Sessions history: (1) Apple Health / Health
Connect workouts, (2) pre-existing history from other apps (Hevy, Strong
and similar CSV exports), (3) Garmin, Strava and Hevy directly, each with a
verdict on whether it is feasible and worth it. No app code in this task.

EVIDENCE
Founder, iPhone, 2026-12-02: "There isn't way to add workouts from other
apps or Apple Health connection", and at close-out: "how to import workout
data preexisting + from garmin or strava or Hevy". Traced on 2026-12-02:
- Health workouts ARE read, but only for recovery and CNS load, never as
  sessions: health_service.dart:173 readWorkouts, called from
  health_providers.dart:86 (14 days) and :111 (60 days); mapped by
  external_workout_cns_mapper.dart:11.
- The sessions table has no notion of an outside source: tables.dart:242
  WorkoutSessions (name, startedAt, endedAt, notes, sessionRpe, gymId,
  microWorkoutId, sessionUuid, buddySessionId; synced via SyncColumns).
- Herculex WRITES its own sessions to Health: health_service.dart:235
  writeWorkoutToHealth → :259 _writeWorkoutWithOwnership, with the
  watch_health_exports ownership table (phone vs watch).
- d6474650 added the only entry point: Profile → Your Data → "Apple Health"
  (health_apps_tile.dart:23, caption promises recovery only). The Workouts
  tab got no entry on purpose until the import exists.

LOC
- lib/features/health/data/health_service.dart:173 readWorkouts; :235/:259 export path
- lib/features/health/application/health_providers.dart:86, :89 externalWorkoutsProvider, :111
- lib/features/health/domain/external_workout_cns_mapper.dart:11
- lib/data/local/tables.dart:242 WorkoutSessions
- lib/data/local/database.dart:129 schemaVersion => 54
- lib/features/workouts/application/workouts_providers.dart:111 recentSessionsProvider
- lib/features/workouts/presentation/views/workouts_view.dart:154 _RecentTab (the Sessions list)
- lib/features/health/presentation/health_apps_tile.dart:23 caption to update when import ships
- lib/features/programs/data/program_csv_io.dart: existing CSV parsing precedent
- lib/data/local/exercise_merge.dart: existing exercise-matching code (check if reusable for name mapping)

WHY
People switching from Hevy/Strong arrive with years of history and see an
empty app; Garmin/Strava/Apple Fitness users log cardio elsewhere and expect
it in their week. Without it the Health row is the only bridge and it only
feeds recovery.

HOW
Use superpowers:brainstorming with the founder, then superpowers:writing-plans.
Questions the design must answer:
a. Model: summary-only imports (type, start/end, energy, distance, HR,
   no sets) vs imports with sets (CSV with exercise/sets/reps/weight). New
   columns on WorkoutSessions (source, external id, activity type…) or a
   separate table? Either way it is a schema bump 54 → 55: all five chores in
   CLAUDE.md "Schema changes are five chores", including the Supabase
   migration, because WorkoutSessions is synced.
b. Double counting, two kinds:
   - Herculex's own exports read back from Health. Filter by the sample's
     source (bundle com.ams.herculex, and the watch) and by time overlap
     with existing sessions.
   - Recovery/CNS engines already count Health workouts through
     externalWorkoutsProvider. If imports become sessions, those engines
     must not count them twice. Pick one path.
c. Sources: verify against CURRENT official docs before deciding (don't
   trust memory):
   - Garmin: is there a consumer API, or only the business Health API?
     Practical path may be Garmin Connect → Apple Health / Health Connect.
   - Strava: OAuth API; the client secret can't ship in the app, so a
     Supabase Edge Function is needed. Rate limits, terms of use.
   - Hevy: public API needs a per-user Pro API key; CSV export for everyone.
   - Strong and other loggers: CSV export formats.
d. Exercise mapping for CSV imports: names → ExerciseCatalog; unmatched
   names become custom exercises or ask the user. What do imported sets do
   to PRs, e1RM, volume and the weekly report?
e. UI: where import lives (Workouts tab entry, Sessions badge for imported
   sessions, undo/delete an import), and the web (CSV can work there; Health
   is native-only, see PlatformCapabilities.hasHealthPlatform).
f. Phasing: likely (1) Health import, (2) CSV import, (3) direct APIs, each
   shippable alone. Risk and effort per phase.
House rule from 06-AI-SPEC.md still applies if any AI matching is proposed:
deterministic first, AI bounded, AI never writes to the database, user
confirms.

VERIFICATION
- docs/workout-import-plan-<date>.md exists and answers a–f, with the
  source-API facts cited (URL + date read).
- .planning/ROADMAP.md has a new phase appended at the end (don't renumber
  or reorder existing phases).
- STATE.md records the founder's approval and decisions with the date.
- git diff shows no changes under lib/ or test/.

RULES
- Do ONLY the design. Stop after the docs are merged to master.
- Risk HIGH for what it designs (schema, sync, external OAuth secrets).
  Founder approval REQUIRED before any implementation starts.
- On a dead end use superpowers:systematic-debugging; don't guess.

Report at the end: the design's decisions, the proposed phases, open
questions for the founder, commit SHA.
```
