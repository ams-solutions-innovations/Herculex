# Next-session prompts — 2026-12-06

One prompt per task, one task per chat. Session record:
`.planning/STATE.md` → "Session update — 2026-12-06".

This file replaces `2026-12-03-NEXT-PROMPTS.md`. W1b, S1, S2 and P2 are carried
over unchanged: nothing under `lib/`, `ios/` or `test/` changed since they were
written, so their anchors hold.

**Wait for the founder's greenlight** (2026-12-06: work resumes when the
founder gives it).

## Execution order

1. **D1**: deploy the AI function and verify it live. Needs the founder at a
   laptop. Until it runs, production may lack Labs explanations and
   multi-photo check-ins.
2. **P5R**: the two-account device run (both test accounts are already gone).
3. **W1b**: design the Apple Health / Health Connect workout import.
4. **S1**: iOS store-readiness files. Before the first TestFlight upload.
   Needs founder approval (`Info.plist`).
5. **S2**: report and block in Gym Buddy. Needs a founder decision first.
6. **P2**: Google sign-in on iOS. BLOCKED on the iOS OAuth client id. Not in
   parallel with anything else that edits `supabase_auth_service.dart`.

How the founder and Martin work (founder, 2026-12-06): both do everything,
each integrating their own ideas now, polishing together later. None of these
prompts is Martin's to run.

## Founder actions (not prompts)

### Delete the temporary disk image

`/Volumes/PortableSSD/hx-verify-temp.sparsebundle` (14 GB), made on 12-05 for
the Android build. Claude Code's safety check refused to remove it. It holds
only a build clone and a Gradle cache. If a volume called `hxverify` is
mounted, eject it first.

### Device checks on the iPhone 15

The phone already runs the code of `fbc7d8dc` (installed the night of
2026-12-02; same git tree as the 2026-12-03 build, whose re-install failed
only because the phone was unavailable).

- **Permissions (needs delete + reinstall; unsynced data is lost).**
  Onboarding shows one "Continue" per permission and no other way past. Each
  Continue opens the iOS prompt. Deny one: a "Skipped" notice appears and
  onboarding carries on. Settings → Herculex then lists the rows.
- **Barcode scanner and Gym Buddy QR scanner:** the camera prompt appears,
  and scanning works. A denied camera never jumps to Settings by itself.
- **Existing install:** the notification prompt appears at the next workout
  or rest timer, and the notification arrives.
- **Confirmation link:** sign up with email A, then email B, then tap A's
  link. "Link not accepted" appears. A still signs in with email + password.
- **Apple Health:** connect, kill, relaunch: still connected, steps update
  without tapping sync.
- **Calendar card:** says Google Calendar isn't set up on iPhone; Connect is
  disabled; nothing crashes.
- **Vivid Green, light mode:** card edges are visible.
- **Hevy import** on a **test account** (never the founder's own data):
  import, check "Imported from Hevy", then Undo.
- Still owed from 2026-12-02 morning: back-swipe pages, Exercise Library
  transitions, "Signed in as" line, and Martin's three PR #4 checks (listed in
  `2026-12-02-NEXT-PROMPTS.md`, "Founder actions").
- Android 13+ (Martin): onboarding shows "Continue" plus "Not now"; "Not now"
  asks for nothing.

### Decisions and settings

- TestFlight: answered 2026-12-03: no. "Cut build" means a release build
  installed on the iPhone.
- Google Cloud iOS OAuth client (unblocks P2 and iPhone Google Calendar).
- Supabase Site URL is still `http://localhost:3000` (before the web ships).
- Google Cloud billing for the Gemini key: closed on 10-21; no note since
  says it was reopened.

---

## D1 — Deploy `gemini-analyze` and `delete-account`, then verify live

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
Flutter: ~/flutter-3.44/bin/flutter
Branch: master (code only if live holds something git lacks)
Phase/plan: none

GOAL
Production runs master's two functions, and on a phone a Labs explanation, a
front/side/back check-in and a scan of an uncatalogued barcode all succeed.

EVIDENCE — how this was found
2026-12-05: 440af273 (10-24) had committed the app side of Labs explanations
and multi-photo check-ins without the function side. Written 12-06 (3ac04ba5,
369dd675, merged 83db5a60): deno test 102 passed, 0 failed; deno check
passes. NOT deployed: no Supabase access and the founder had no laptop.
Probe of production on 12-05: gemini-analyze behaves like the 10-29 origin
check or newer; delete-account does not have it. Which gemini-analyze source
is live is unknown.

LOC
- supabase/functions/gemini-analyze/index.ts:313 handleRequest, :687
  labs_report, :765 validateRequestImages, :109 default model
- supabase/functions/gemini-analyze/gemini_transport.ts:98 requestGemini
- supabase/config.toml:11 and :23 (verify_jwt = true for both)
- outputs/maintenance-2026-10-21/gemini-v29.patch: the last recorded
  production delta
- docs/app-audit-2026-10-21.md:53 "Gemini operational blocker" (billing)
- Supabase project ref ldzgyzigvbwofbswitrv (NOT jioesomepkauponjrena)

WHY
Both features may fail for every user until this runs. delete-account in
production still answers any browser origin.

HOW
1. `npm install`, then `npx supabase login` in a real Terminal (it can't run
   from Claude's shell). Don't ask for keys in chat or hunt for them in files.
2. Save what is live; it is the comparison and the rollback:
     git worktree add --detach ../herculex-live master
     npx supabase functions download gemini-analyze --project-ref ldzgyzigvbwofbswitrv --use-api --workdir ../herculex-live
     npx supabase functions download delete-account --project-ref ldzgyzigvbwofbswitrv --use-api --workdir ../herculex-live
3. Look for live behaviour master lacks. The download may come back
   reformatted or without types, so search rather than diff:
     git grep --no-index -n -E "case \"|validateScanImages|labs_report" -- ../herculex-live/supabase/functions/gemini-analyze/index.ts
   validateScanImages: a several-photo label scan that was in production on
   10-21 and never in git. The app in git sends one photo. If live has a
   feature git lacks, show the founder and ask before overwriting it.
4. npx supabase functions deploy gemini-analyze delete-account --project-ref ldzgyzigvbwofbswitrv --use-api
   Keep JWT verification on and never prune. Rollback: the same command plus
   --workdir ../herculex-live.
5. Check the GEMINI_MODEL secret (`npx supabase secrets list`): if set, it
   overrides the new default.
Trap: "Herculex AI is currently at capacity" (code provider_quota) means
Google refused; look at billing before looking at code. The function log
line "gemini attempt" now carries Google's own status and reason.
Trap: a 429 "used up" message is the member's daily quota, a different thing.

VERIFICATION
- curl -s -o /dev/null -w "%{http_code}" -X OPTIONS -H "Origin: https://example.org" https://ldzgyzigvbwofbswitrv.supabase.co/functions/v1/delete-account
  prints 403, and the same for gemini-analyze.
- Founder on a phone: Labs "Explain with AI", a three-pose check-in and an
  uncatalogued barcode succeed; the function log shows outcome "success".

RULES
- Do ONLY this task.
- Risk: HIGH (production Edge Functions). Founder approval: REQUIRED, with
  the greenlight, before deploying.
- On failure use superpowers:systematic-debugging.

Report at the end: what live held that git didn't, deploy output, the three
live results.
```

---

## P5R — Run the two-account device sequence

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: master (no code expected)
Phase/plan: none. Follows plan 20261201-account-switch-isolation (P5)

GOAL
The founder has run P5's account-switch sequence on the iPhone and it passed.

EVIDENCE — how this was found
Account-switch bug, fixed 2026-12-01 (P5). Both aleksandar test accounts are
deleted (founder, 2026-12-05). The device run has not been reported.

LOC
- .planning/sessions/2026-12-01-NEXT-PROMPTS.md:369 (P5, HOW e)

WHY
Nothing has proven on a device that one account never sees another's data.

HOW
Founder on the phone: Clear All Data (unsynced data is lost) → sign up A →
onboard → sign out → sign up B → onboarding, not A's profile → sign out →
sign in A → A's data. Then airplane mode right after a sign-in → ghost mode.
Never touch Martin's account. A bug found here goes to a fix branch with a
failing test first.

VERIFICATION
The founder reports the sequence passing, or where it failed.

RULES
- Do ONLY this task.
- Risk: LOW for the run; CRITICAL for any auth or sync fix it leads to
  (founder approval REQUIRED before that code).
- On failure use superpowers:systematic-debugging.
```

---

## W1b — Design how Apple Health / Health Connect workouts become sessions

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
Flutter: ~/flutter-3.44/bin/flutter
Branch: docs/health-workout-import (new, from master)
Phase/plan: none yet. The output proposes a GSD phase.

GOAL
An approved design in docs/health-workout-import-plan-<date>.md, plus a new
phase appended to .planning/ROADMAP.md, for turning workouts other apps save
to Apple Health / Health Connect (Apple Fitness, and Garmin or Strava through
Health) into Herculex sessions, each counted once. No app code.

EVIDENCE — how this was found
Founder, 2026-12-02: wants workouts from apps "such as Hevy or Apple Fitness"
in Herculex. The Hevy CSV import shipped in fe55545f. Health workouts are
still read only for recovery/CNS load, never as sessions. Traced: recovery
and analytics add Health workouts on top of logged sessions with no
time-overlap check.

WHERE IT STANDS (2026-12-03)
superpowers:brainstorming was started; code was explored; the first question
was put to the founder and not yet answered:
  "How should they arrive? (A, recommended) Automatically: once Health is
  connected, new runs and rides appear in Sessions on their own, labelled
  with the app, and a deleted one stays deleted. Needs new source/health-id
  columns, so a schema bump 54 → 55 and a Supabase migration. (B) Only when
  you ask: an 'Import from Apple Health' button with a date range, logbook and
  Undo like the Hevy import. Could avoid a schema change, but workouts appear
  only when you remember to tap."
ANSWERED 2026-12-03: (B), a button. Founder: "button because user needs to
confirm". Don't ask again. Continue from there: the user sees what will be
imported and confirms before anything is written. HOW (c) is still open.

LOC
- lib/features/health/data/health_service.dart:187 readWorkouts
- lib/features/health/data/health_service.dart:249 writeWorkoutToHealth, :273
  _writeWorkoutWithOwnership: Herculex's own exports, which are read back
- lib/features/health/application/health_providers.dart:91
  externalWorkoutsProvider (14 days), :109 wideExternalWorkoutsProvider (60)
- lib/features/recovery/application/recovery_providers.dart:26, :51, :65
- lib/features/analytics/application/analytics_providers.dart:79
- lib/features/workout_import/data/workout_import_repository.dart:43
  sessionUuidFor (uuid v5), :124 undo, :213 _plan (skips duplicates, and
  overlaps only with Herculex-logged sessions)
- lib/features/workout_import/domain/imported_workout.dart:7 ImportSource,
  :24 importedNotePrefix, :28 importSourceOf (source marker lives in notes)
- lib/data/local/tables.dart:242 WorkoutSessions (no source columns)
- lib/data/local/database.dart:129 schemaVersion 54

WHY
Apple Fitness, Garmin and Strava users don't see their cardio in Herculex's
week, although recovery already counts it.

HOW
superpowers:brainstorming with the founder, then superpowers:writing-plans.
The design must answer:
a. Summary-only sessions (type, start/end, kcal, distance, HR; no sets): how
   they look in Sessions, and what they do to PRs (nothing) and weekly volume.
b. Counting once: filter Herculex's own exports by source and time overlap
   (health 13.3.1 HealthDataPoint carries uuid, sourceId, sourceName,
   sourcePlatform); an imported Health workout must not also be counted
   through externalWorkoutsProvider; Hevy writes to Apple Health too, so a
   Hevy CSV importer must not get those workouts twice.
c. Real columns (source, external id) vs the notes-prefix approach. Columns
   mean all five schema chores in CLAUDE.md; WorkoutSessions is synced.
d. Direct APIs (Strava OAuth via an Edge Function, Garmin, Hevy Pro API key):
   verdict only, from current docs.
Done already, don't redo: Hevy CSV format, exercise mapping, logbook, Undo.
Known: Info.plist already has both Health usage strings.

VERIFICATION
The founder approves the doc, a ROADMAP phase is appended (no renumbering),
and `git diff --stat master` shows no lib/ changes.

RULES
- Do ONLY this task (design). Stop once it is approved and merged.
- Risk: MEDIUM. Founder approval of the design is REQUIRED before any code.
- Never import the founder's own Hevy or Health data.
```

---

## S1 — iOS store-readiness files

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: fix/ios-store-readiness (new, from master)
Phase/plan: none

GOAL
A release build's Info.plist describes every protected resource the app
touches, the app ships a privacy manifest, and the founder has decided
whether iPad is supported.

EVIDENCE — how this was found
Founder shared Tremble's App Store rejection record on 2026-12-02. Checking
Herculex against it, verified on 2026-12-03:
- No PrivacyInfo.xcprivacy anywhere under ios/ outside Pods.
- Info.plist has no NSPhotoLibraryUsageDescription, while the app picks
  gallery photos through image_picker 1.2.2, whose README says: "App Store
  policy requires including the plist entry."
- The camera string mentions only barcodes; the camera also takes progress,
  physique, food and exercise-scan photos and reads Gym Buddy QR codes.
- The microphone string names "Rambler AI".
- The Runner target is iPhone + iPad.
- Account deletion doesn't revoke Sign in with Apple tokens (no revoke code in
  supabase/functions or lib/features/auth, 2026-12-03). Apple's account
  deletion page and TN3194 say apps offering it should. Server work with an
  Apple key: ask the founder whether it joins S1 or gets its own prompt.
  https://developer.apple.com/support/offering-account-deletion-in-your-app

LOC
- ios/Runner/Info.plist:7-8 NSCameraUsageDescription
- ios/Runner/Info.plist:9-10 NSMicrophoneUsageDescription
- ios/Runner.xcodeproj/project.pbxproj:796, :929, :984
  TARGETED_DEVICE_FAMILY = "1,2" (the "4" lines are the watch targets)
- lib/features/onboarding/presentation/widgets/onboarding_permission_step.dart
  — in-app wording that the usage strings should agree with

WHY
Missing purpose strings and manifests get uploads rejected; an iPad-enabled
app needs iPad screenshots and iPad review.

HOW
1. Verify the CURRENT Apple rules for privacy manifests and required-reason
   APIs before writing the manifest (docs, not memory). Check what the
   plugins already declare in their own manifests.
2. Propose the exact strings and the manifest to the founder, then edit.
3. Ask the founder: iPhone only, or keep iPad.
4. Add a test that reads Info.plist and fails if a required key is missing.
Traps: check the BUILT app (Tremble Rule #384): `plutil -p
build/ios/iphoneos/Runner.app/Info.plist`, and look for localized
InfoPlist.strings overriding it (none found 2026-12-03). The Terms/Privacy
consent line already exists (legal_consent_note.dart); an earlier report that
it was missing was wrong.

VERIFICATION
- plutil -lint ios/Runner/Info.plist → OK
- flutter test all pass; analyze 0 errors
- Release build: the built Info.plist has the new keys, and
  Runner.app/PrivacyInfo.xcprivacy exists

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: HIGH (Info.plist, project file). Founder approval: REQUIRED before
  code.
- On failure use superpowers:systematic-debugging.

Report at the end: files changed, verification output, commit SHA, deviations.
```

---

## S2 — Report and block in Gym Buddy

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new, from master
Phase/plan: none (Phase 11 shipped with v1.0)

GOAL
A founder decision on whether Gym Buddy needs "report" and "block" before
store submission and, if yes, both reachable from wherever another person's
name is shown.

EVIDENCE — how this was found
Tremble lessons (2026-12-02): App Review guideline 1.2 wants report and block
reachable where users see each other's content. Herculex check on 2026-12-03:
no report or block code under lib/features/buddy. A joined buddy session
sends the profile name and avatar id to the other participant. Friends are
not live.

LOC
- lib/features/buddy/application/buddy_providers.dart:67-68 name + avatar id
  handed to the session controller
- lib/features/buddy/data/buddy_remote_gateway.dart:169, :188, :208
  buddy_session_events / buddy_participants
- lib/features/buddy/presentation/gym_buddy_hub_view.dart:642 friends not live
- supabase/migrations/0011_buddy_sessions.sql

WHY
Possible 1.2 rejection. The exposure is small (people join by scanning each
other's QR code, avatars are presets), which is why this is a decision first.

HOW
1. Read the current guideline 1.2 text and trace every place another user's
   free text or name is shown.
2. Give the founder a recommendation with the cost. Brainstorm before any
   code. A report needs somewhere to land: that is a table, RLS and a
   Supabase migration.

VERIFICATION
The decision is recorded in STATE.md with its date. If built: tests for
report and block, full suite green, RLS checked.

RULES
- Do ONLY this task. Stop after the decision (or the merge).
- Risk: HIGH if built (RLS, migration, user data). Founder approval: REQUIRED
  before code.
- On failure use superpowers:systematic-debugging.

Report at the end: the recommendation, the decision, anything changed.
```

---

## P2 — Turn on Google sign-in for iOS (BLOCKED)

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new branch from master
Phase/plan: none

GOAL
On the iPhone, "Continue with Google" opens the account picker and signs in to
Supabase, and Calendar settings → Connect Google Calendar works, with no crash.

EVIDENCE — how this was found
2026-12-01 and 2026-12-02 crash reports: GIDSignIn signInWithOptions raises an
NSException (abort) when no iOS client id is configured. Guards now show a
message instead. BLOCKED until the founder supplies the iOS OAuth client id:
.vscode/launch.json had no GOOGLE_IOS_CLIENT_ID on 2026-12-03.

LOC
- ios/Runner/Info.plist:41 CFBundleURLTypes; schemes array at :48
  (only io.supabase.herculex)
- lib/core/utils/env.dart:24 googleIosClientId
- lib/features/auth/data/supabase_auth_service.dart:50 clientId, :208 iOS guard
- lib/features/workouts/data/google_calendar_auth.dart:29 isConfiguredFor,
  wired at lib/features/workouts/application/calendar_providers.dart:132
- .vscode/launch.json:5 the "Herculex (Supabase)" configuration

WHY
Google is one of three sign-in options on the first screen, and iPhone Google
Calendar is disabled until this lands.

HOW
1. Add the reversed client id (com.googleusercontent.apps.<id-prefix>) as a
   second CFBundleURLSchemes entry. Without it the SDK aborts for "missing URL
   scheme", which Dart can't catch.
2. Pass --dart-define=GOOGLE_IOS_CLIENT_ID=<id> in launch.json and the iOS
   build command.
3. Founder (Supabase → Auth → Google): add the iOS client id to Client IDs and
   enable "Skip nonce check".
4. serverClientId stays the web id.
Traps: don't drop either guard; a build without the define must not crash.
The calendar button enables itself once the define exists.

VERIFICATION
- analyze 0 errors; flutter test all pass; plutil -lint ios/Runner/Info.plist
- Device: Google sign-in succeeds; Connect Google Calendar creates the
  "Herculex" calendar

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: HIGH (auth, Info.plist). Founder approval: REQUIRED before code.
- On failure use superpowers:systematic-debugging.

Report at the end: files changed, verification output, commit SHA, deviations.
```
