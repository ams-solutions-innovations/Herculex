# Handoff to Martin — 2026-12-04

You can pick the app up from `master`. Read the two warnings under "Before you
start" first.

## Get set up (Windows)

```bash
git fetch --prune
git checkout master
git pull --ff-only
flutter pub get
```

- Your PR #4 is merged (`cae38293`) and `fix/code-review-2026-11-29` is deleted
  on GitHub. If your local copy of that branch has commits you never pushed,
  keep it and rebase them onto `master`.
- Flutter 3.44 (verified with 3.44.9). New dependency: `file_selector`.
- Run the "Herculex (Supabase)" launch configuration. Without its
  `--dart-define`s the app has no backend and every sign-in fails with "This
  build has no backend configured".

## Before you start

1. **Signing in with a different account wipes the phone**: database, photos
   and preferences, including anything not yet synced. Signing back in with the
   same account keeps the data. Don't switch accounts on a phone whose data you
   care about without checking sync first.
2. **Do not deploy `gemini-analyze` from `master` yet** (found 2026-12-05).
   `440af273` committed the app side of two features without the function side:
   - the app sends `kind: "labs_report"`; `index.ts` answers "Unsupported
     Herculex AI analysis kind";
   - the app sends 1–3 current check-in photos; `index.ts` demands exactly one;
   - `labs_guard.ts` and `gemini_transport.ts` are never imported, and the
     transport test expects a `validateRequestImages` export that doesn't exist.

   Whether production has that code is unknown until its source is downloaded.
   If it does, deploying `master` removes it. If you have an `index.ts` on your
   machine with `labs_report` in it, push it on a branch.

   Production today: `gemini-analyze` has the 10-29 origin check or newer;
   `delete-account` does not (it still answers any browser origin, which the
   phone app doesn't depend on).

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
- **Schema** stays at 54. No `supabase/` changes in this period.

## Verified on 2026-12-04 (`3decf222`, on macOS)

| Check | Result |
| --- | --- |
| `flutter test` | 4371 passed, 9 skipped, 0 failed |
| `dart analyze lib test tool scripts docs` | 0 errors, 0 warnings (infos only) |
| `check_structure` | 61 violations, the existing baseline |
| `flutter build apk --debug` | built |
| `:wear:assembleDebug`, `:wear:testDebugUnitTest` | build successful |
| Production tables from the October migrations | respond (read-only check) |
| `flutter build apk --release` (R8) and `:wear:assembleRelease` (12-05) | both built; debug-signed (no `key.properties`), not run on a device |
| `deno test` in `gemini-analyze` (12-05) | **fails**: `gemini_transport_test.ts`, see above; the other 61 tests pass with `--no-check` |
| `deno check` on both function entry points (12-05) | passes |

Not covered: a Windows build and any run on an Android phone or watch,
debug or release. `20261021115928_restrict_friendship_lookup` and
`20261027140000_v39_planner_sync_wiring` add no table or column, so they were
not checked one by one.

## Your device checks (Android)

- Android 13+: onboarding shows "Continue" and "Not now"; "Not now" asks for
  nothing; no notification prompt at app start.
- Reopen a past workout from history, kill the app, relaunch: still marked as
  being edited, and "Done editing" restores the original end time.
- With a supplement reminder set, fire a background notification action: the
  next reminder is at local time, not UTC.
- Gym Buddy hub on an install that had demo data: the demo buddies are gone and
  the hub says friends are not live yet.

## Open work

Full prompts: `2026-12-03-NEXT-PROMPTS.md`. Say which one you take, so two
people don't edit the same files.

| Item | State |
| --- | --- |
| `gemini-analyze` server side (above) | Aleksandar's session; don't edit `supabase/functions/` meanwhile |
| P5R: account switching | both test accounts deleted (Aleksandar, 12-05); the two-account device run is not reported yet |
| W1b: import Apple Health / Health Connect workouts | design in progress; a button, user confirms |
| S1: iOS store-readiness files | needs approval; needs a Mac to verify |
| S2: report and block in Gym Buddy | needs a decision first |
| P2: Google sign-in on iOS | blocked on the iOS OAuth client id |

## Where the truth lives

Read `CLAUDE.md` and the top of `.planning/STATE.md`. `README.md`,
`HANDOFF.md`, `CONTEXT.md` and `BLOCKERS.md` are months out of date.
