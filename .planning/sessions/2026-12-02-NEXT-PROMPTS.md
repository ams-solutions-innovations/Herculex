# Next-session prompts — 2026-12-02

Session record: `.planning/STATE.md` → "Session update — 2026-12-02".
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
