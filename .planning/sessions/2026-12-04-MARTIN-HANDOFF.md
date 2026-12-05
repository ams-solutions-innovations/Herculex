# For Martin — where `master` stands, 2026-12-06

`master` is ready to build on. Nothing in this note is a task for you: carry on
with your own ideas. It tells you what changed and what could catch you out.

## Get set up (Windows)

```bash
git fetch --prune
git checkout master
git pull --ff-only
flutter pub get
npm install
```

- Your PR #4 is merged (`cae38293`) and `fix/code-review-2026-11-29` is deleted
  on GitHub. If your local copy of that branch has commits you never pushed,
  keep it and rebase them onto `master`.
- Flutter 3.44 (verified with 3.44.9). New dependency: `file_selector`.
- Run the "Herculex (Supabase)" launch configuration. Without its
  `--dart-define`s the app has no backend and every sign-in fails with "This
  build has no backend configured".

## Good to know

**Signing in with a different account wipes the phone**: database, photos and
preferences, including anything not yet synced. Signing back in with the same
account keeps the data.

**The AI function is fixed in git but not deployed.** `440af273` had the app
side of Labs "Explain with AI" and of multi-photo check-ins without the
function side. `gemini-analyze` on `master` now has both, and
`gemini_transport.ts` is wired in (your 10-21 production patch applied to
current code; it no longer refuses check-ins whose starting photos are all
"front"). Default model is `gemini-3.8-flash`. No database migration.
Aleksandar deploys it later. Until then those two features may fail against
production.

Only if your own work needs you to deploy `gemini-analyze` before that: save
the live copy first and check that nothing live is missing from `master`.

```bash
npm install
npx supabase login
git worktree add --detach ../herculex-live master
npx supabase functions download gemini-analyze --project-ref ldzgyzigvbwofbswitrv --use-api --workdir ../herculex-live
git grep --no-index -n -E "case \"|validateScanImages|labs_report" -- ../herculex-live/supabase/functions/gemini-analyze/index.ts
```

On 10-21 production also had a label scan with several photos
(`validateScanImages`) that was never in git. The app on `master` sends one.

## What changed, 2026-12-01 to 12-03

- **Auth and accounts:** one wipe routine and a session coordinator for account
  switching; ghost mode when the first pull doesn't arrive; sign-out lands on a
  full-page sign-in (`AuthSheet` is gone); deep links accept only PKCE `code`
  callbacks; an expired or foreign email link says "Link not accepted".
- **Permissions:** onboarding has a permission step. iPhone shows only
  "Continue"; Android also has "Not now". Notifications are asked at first real
  use, not at app start. All `image_picker` calls go through
  `services/platform/image_pick_guard.dart`.
- **Features:** Hevy CSV import (`features/workout_import/`); Apple Health /
  Health Connect row under Profile → Your Data; Terms and Privacy open in-app.
- **Fixes:** opaque screen transitions; back button and swipe-back on the
  rail-tool screens; Apple Health stays connected across launches; no more
  crash on Connect Google Calendar (iPhone); card edges in Vivid Green light.
- **Schema** stays at 54.

## Verified on macOS

| Check | Result |
| --- | --- |
| `flutter test`, whole suite (12-04, `3decf222`) | 4371 passed, 9 skipped, 0 failed |
| `dart analyze lib test tool scripts docs` (12-04) | 0 errors, 0 warnings (infos only) |
| `check_structure` (12-04) | 61 violations, the existing baseline |
| `flutter build apk --debug`, `:wear:assembleDebug`, `:wear:testDebugUnitTest` (12-04) | built; wear tests pass |
| `flutter build apk --release` (R8), `:wear:assembleRelease` (12-05) | both built; debug-signed (no `key.properties`), not run on a device |
| Production tables from the October migrations (12-04) | respond (read-only check) |
| `deno test` in `supabase/functions` (12-06, with the AI fix) | 102 passed, 0 failed |
| `deno check` on both function entry points (12-06) | passes |
| `flutter test test/features/weekly_report`, which reads the function source (12-06) | 492 passed |

Not covered: a Windows build; any run on an Android phone or watch, debug or
release; any live call to the new function code.

## Never confirmed on an Android device

For when we polish:

- Android 13+: onboarding shows "Continue" and "Not now"; "Not now" asks for
  nothing; no notification prompt at app start.
- Reopen a past workout from history, kill the app, relaunch: still marked as
  being edited, and "Done editing" restores the original end time.
- With a supplement reminder set, fire a background notification action: the
  next reminder is at local time, not UTC.
- Gym Buddy hub on an install that had demo data: the demo buddies are gone and
  the hub says friends are not live yet.

## Still on Aleksandar's side

Not yours; listed so we don't both end up in the same files. Details:
`2026-12-06-NEXT-PROMPTS.md`.

| Item | State |
| --- | --- |
| Deploy the AI function | waits for Aleksandar at a laptop with Supabase access |
| P5R: account switching | both test accounts deleted (12-05); the two-account device run is not reported |
| W1b: import Apple Health / Health Connect workouts | design in progress; a button, user confirms |
| S1: iOS store-readiness files | needs approval and a Mac |
| S2: report and block in Gym Buddy | needs a decision first |
| P2: Google sign-in on iOS | blocked on the iOS OAuth client id |

## Where the truth lives

Read `CLAUDE.md` and the top of `.planning/STATE.md`. `README.md`,
`HANDOFF.md`, `CONTEXT.md` and `BLOCKERS.md` are months out of date.
