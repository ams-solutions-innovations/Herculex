# Next-session prompts — 2026-12-07

One prompt per task, one task per chat. Session record:
`.planning/STATE.md` → "Session update — 2026-12-07".

This file replaces `2026-12-06-NEXT-PROMPTS.md`. D1, P5R, W1b, S1, S2 and P2
are carried over with their anchors re-checked on 2026-12-07.

The founder's own to-do list is in Todoist (project Herculex, task
`6j6Mgwh6c3HX2jPM`), in Slovenian, with click-by-click steps.

## Execution order

1. **B1**: put the new build on the iPhone. Nothing below can be checked on the
   phone without it.
2. **Founder actions**: SMTP, email templates, device checks.
3. **D1**: deploy the AI function. Needs the founder at a laptop. I1 needs it.
4. **P5R**: the two-account device run.
5. **W1b**: design the Apple Health / Health Connect workout import.
6. **R1**: routine import (design). Talk to Martin first.
7. **I1**: workout import from an image (design). After D1.
8. **H1**: Android widget counts burned calories with the setting off. Small.
9. **S1**: iOS store-readiness files. Before the first TestFlight upload.
10. **S2**: report and block in Gym Buddy. Needs a founder decision first.
11. **P2**: Google sign-in on iOS. BLOCKED on the iOS OAuth client id. Not in
    parallel with anything else that edits `supabase_auth_service.dart`.
12. **F1**: one flaky gamification test. Small, any time.

How the founder and Martin work (founder, 2026-12-06): both do everything,
each integrating their own ideas now, polishing together later. None of these
prompts is Martin's to run. The one exception is not a leftover: three tests in
`test/widgets/planned_workout_preview_view_test.dart` fail since Martin's
`e237facc` (they pass one commit earlier). Todoist `6j7mHH3Xfw5Q3PcP`.

## Founder actions (not prompts)

### Supabase dashboard (project ldzgyzigvbwofbswitrv)

- Custom SMTP (Resend) and Site URL: Todoist `6j7m8Vr77C8VhfcP`. Until then
  confirmation emails reach team members only.
- Paste the six email templates from `supabase/templates/`: Todoist
  `6j7m8VqGVCcgq7Vw`. Never `supabase config push`.

### Device checks on the iPhone (after B1)

Steps are written in each Todoist task: weight sheet keyboard
(`6j7PVMGJgJm9x26P`), password reset (`6j6Mh2C7JvQRWCGv`), confirmation email
(`6j6MgxQVqRWJq2Fv`), email design (`6j6Mh2PWgfHx267v`), Apple Health weight
(`6j7PVG3vFcp2R8Pw`), burned calories (comment on `6j7m6mGJV6WWp2PP`).
An Android phone that connected Health earlier needs one tap on Sync before
weigh-ins import by themselves.

Still owed from earlier sessions (list in `2026-12-06-NEXT-PROMPTS.md`,
"Device checks on the iPhone 15"): permissions screens, scanners, notification
prompt, Apple Health stays connected, calendar card, Vivid Green light mode,
Hevy import on a test account, back-swipe and library transitions, Martin's
PR #4 checks, Android 13+ onboarding.

### Other

- Which duplicate workout did you see? Same app twice is fixed. Hevy plus Apple
  Health showing the same workout is not (W1b).
- `/Volumes/PortableSSD/hx-verify-temp.sparsebundle` (14 GB) can be deleted.
  Eject `hxverify` first if mounted.
- Saved builds from before the disk cleanup:
  `/Volumes/PortableSSD/AMSSolutions/Herculex/build-keep-2026-12-07/`.
- Google Cloud iOS OAuth client (unblocks P2 and iPhone Google Calendar).
- Google Cloud billing for the Gemini key: closed on 10-21; no note since says
  it was reopened.

---

## B1 — Build the new version and install it on the founder's iPhone

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: master (no code)
Phase/plan: none

GOAL
The founder's iPhone runs origin/master and opens with their data.

EVIDENCE — how this was found
2026-12-07: six fixes merged and pushed; nothing was installed on the phone.

LOC
- .vscode/launch.json:10-12 the three --dart-define values

WHY
None of the 2026-12-07 fixes can be checked on a device until this runs.

HOW
1. cd ~/AMSSolutions/Herculex-ios && git checkout master && git pull --ff-only
2. ~/flutter-3.44/bin/flutter pub get (build folders were cleared on 12-07, so
   this build is slower than usual; CocoaPods may need to run again)
3. Release build with the three --dart-define values as separate arguments
   (zsh does not word-split a variable). Check:
   strings …/App.framework/App | grep -c 'supabase.co --dart-define'  → 0
4. xcrun devicectl device install app --device <id> build/ios/iphoneos/Runner.app
Warning to give the founder BEFORE installing: this build upgrades the on-device
database to v55 (Martin's e237facc); an older build cannot be put back on top.

VERIFICATION
devicectl reports the install, and the founder opens the app and sees their data.

RULES
- Do ONLY this task. Never delete the app from the phone.
- Risk: MEDIUM (on-device database upgrade). Founder approval: REQUIRED before
  installing.
```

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
  columns, so a schema bump (54 → 55 then; now 55 → 56) and a Supabase migration. (B) Only when
  you ask: an 'Import from Apple Health' button with a date range, logbook and
  Undo like the Hevy import. Could avoid a schema change, but workouts appear
  only when you remember to tap."
ANSWERED 2026-12-03: (B), a button. Founder: "button because user needs to
confirm". Don't ask again. Continue from there: the user sees what will be
imported and confirms before anything is written. HOW (c) is still open.

LOC
- lib/features/health/data/health_service.dart:190 readWorkouts
- lib/features/health/data/health_service.dart:252 writeWorkoutToHealth, :276
  _writeWorkoutWithOwnership: Herculex's own exports, which are read back
- lib/features/health/application/health_providers.dart:91
  externalWorkoutsProvider (14 days), :109 wideExternalWorkoutsProvider (60)
- lib/features/recovery/application/recovery_providers.dart:26, :51, :65
- lib/features/analytics/application/analytics_providers.dart:79
- lib/features/workout_import/data/workout_import_repository.dart:49
  sessionUuidFor (uuid v5), :130 undo, :234 _plan (skips duplicates, and
  overlaps only with Herculex-logged sessions), :15
  importDuplicateTolerance
- lib/features/workout_import/domain/imported_workout.dart:7 ImportSource,
  :24 importedNotePrefix, :28 importSourceOf (source marker lives in notes)
- lib/data/local/tables.dart:242 WorkoutSessions (no source columns)
- lib/data/local/database.dart:129 schemaVersion 55 (Martin, e237facc)

WHY
Apple Fitness, Garmin and Strava users don't see their cardio in Herculex's
week, although recovery already counts it.

ADDED 2026-12-07
- Burned calories (Todoist 6j7m6mGJV6WWp2PP): the day's Active Energy only
  counts toward the calorie budget when Profile.countBurnedCalories is on, and
  it is off by default (dashboard_providers.dart:200). The founder has a
  four-step phone check in that Todoist task; read its result first.
- Duplicates: a CSV re-import now also matches an earlier import of the same
  app by start and end within 60 s (6th fix of 2026-12-07). Reuse that rule.
  A Hevy CSV workout and the same workout from Apple Health are NOT matched
  yet: that case belongs to this design.
- Accounts: Health workouts would be synced data, so require
  HealthService.hasOwnGrant (health_service/_weight_samples.part.dart:9).
  Health Connect's permission belongs to the phone and outlives a switch.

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

## R1 — Design the import of workout routines

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
Flutter: ~/flutter-3.44/bin/flutter
Branch: docs/routine-import (new, from master)
Phase/plan: none yet

GOAL
An approved design for bringing routines from another app into Herculex. No app
code.

EVIDENCE — how this was found
Founder, Todoist 6j7PV8gv6vC6PqMP "Import workout routines" (2026-12-05).

LOC
- lib/features/workout_import/domain/hevy_csv.dart:29 parseHevyCsv (finished
  workouts only)
- lib/features/workout_import/domain/import_exercise_resolver.dart:51 exercise
  name matching to reuse
- lib/features/workouts/presentation/views/templates_view.dart:115 TemplatesView
- assets/programs/catalog.json (program format, reworked by e237facc)

WHY
People who switch apps have to rebuild their routines by hand.

HOW
superpowers:brainstorming with the founder first. Open questions:
1. From which app? Hevy's CSV holds finished workouts only, no routines; Hevy's
   API needs Hevy Pro. Check current docs before promising a source.
2. Into what: Herculex templates or programs?
Martin reworked templates and programs in e237facc: agree with him before
touching those screens. Preview and confirm before anything is written.

VERIFICATION
The founder approves the design doc; git diff --stat master shows no lib/ change.

RULES
- Do ONLY this task (design). Risk: MEDIUM. Founder approval REQUIRED before code.
- Never import the founder's own Hevy data.
```

---

## I1 — Design the import of workouts from an image

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
Flutter: ~/flutter-3.44/bin/flutter
Branch: docs/image-workout-import (new, from master)
Phase/plan: none yet

GOAL
An approved design for turning a photo or screenshot of a workout into a
session the user checks and confirms. No app code.

EVIDENCE — how this was found
Founder, Todoist 6j7PV9MhxVMPF5JP "Import workouts by image" (2026-12-05).

LOC
- supabase/functions/gemini-analyze/index.ts:313 handleRequest; request kinds
  end at :70 "labs_report"
- lib/services/ai/gemini_backend_service.dart: app side of the calls
- lib/features/workout_import/domain/imported_workout.dart:80 ImportedWorkout
- lib/features/workout_import/data/workout_import_repository.dart:49 session id,
  :130 undo

WHY
A way in for people whose old app has no export, or who log on paper.

HOW
D1 must be done first (the live function may not match git). Then
superpowers:brainstorming: screenshot of another app, handwritten log, or both?
House rule: the AI never writes to the database; the user sees the result,
edits it and confirms. Reuse the Hevy exercise matching, logbook and Undo.

VERIFICATION
The founder approves the design doc; git diff --stat master shows no lib/ change.

RULES
- Do ONLY this task (design). Risk: HIGH if built (Edge Function, AI input).
  Founder approval REQUIRED before code.
```

---

## H1 — Android widget adds burned calories while the setting is off

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
Flutter: ~/flutter-3.44/bin/flutter
Branch: fix/widget-burned-calories (new, from master)
Phase/plan: none

GOAL
With "Include Burned Calories" off, the home-screen widget shows the same
remaining calories as the app.

EVIDENCE — how this was found
Traced on 2026-12-07 while diagnosing missing exercise calories. Not reproduced
on a device.

LOC
- lib/features/nutrition/application/nutrition_providers.dart:1089-1097 adds
  exerciseKcal to remainingKcal whether or not the setting is on
- lib/features/dashboard/application/dashboard_providers.dart:200-206 the app:
  exercise counts only when countBurnedCalories is true

WHY
App and widget disagree about what the user may still eat.

HOW
Failing test first with the setting off and an active_kcal sample, then make the
widget path follow the app's rule. Check what the widget shows as "goal" with
the setting on, so goal minus food plus exercise stays consistent.

VERIFICATION
The new test fails before and passes after; flutter test no worse than the
recorded baseline; analyze 0 errors.

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: LOW. On failure use superpowers:systematic-debugging.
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
- lib/features/buddy/presentation/gym_buddy_hub_view.dart:645 friends not live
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
- lib/features/auth/data/supabase_auth_service.dart:50 clientId, :235 iOS guard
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

---

## F1 — A gamification test that sometimes fails

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
Flutter: ~/flutter-3.44/bin/flutter
Branch: fix/wear-achievement-unawaited (new, from master)
Phase/plan: none

GOAL
test/gamification/gamification_service_set_pr_test.dart cannot fail because of
a watch message that is still in flight when the test ends.

EVIDENCE — how this was found
2026-12-07, one full flutter test run on master: "MissingPluginException(No
implementation found for method sendAchievement on channel
com.example.herculex/wear)" ... "This test failed after it had already
completed". Alone it passed 6 of 6.

LOC
- lib/features/gamification/application/gamification_providers.dart:272 calls
  wearSync.sendAchievementNotification without awaiting it
- lib/features/nutrition/data/wear_sync_service.dart:601 invokeMethod
  'sendAchievement', the call that throws
- test/gamification/gamification_service_set_pr_test.dart:142

WHY
A random red test hides real ones. On a phone without a watch the same call may
also be an unhandled error.

HOW
The service catches PlatformException only; MissingPluginException (no such
channel: tests, and iPhone) escapes. Reproduce first with a test that sends an
achievement with no channel handler. Fix inside the service, not in the test,
and check the file's other watch calls for the same gap.

VERIFICATION
The reproducing test fails before and passes after; full flutter test no worse
than the recorded baseline.

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: LOW. On failure use superpowers:systematic-debugging.
```
