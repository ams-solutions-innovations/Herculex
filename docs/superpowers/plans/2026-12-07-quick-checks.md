# Herculex quick checks (Todoist, 2026-12-07) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the six bugs from the founder's Todoist list "herculex: quick checks" that need no new design, diagnose the seventh, and hand the three new features to design.

**Architecture:** Each task is one branch off `master`, test first, merged with `--no-ff` like the earlier `merge:` commits. Auth work follows the existing link-failure pattern (`AuthRepository.linkFailures()` → provider → listener widget above the navigator). Email delivery and templates are Supabase dashboard settings the founder applies; the repo keeps the templates as the source of truth.

**Tech Stack:** Flutter 3.44 (`~/flutter-3.44/bin/flutter`), Riverpod, go_router, drift, supabase_flutter (gotrue 2.27.1), `health` 13.3.1.

**Spec:** The Todoist parent task "herculex: quick checks" (`6j6Mgwh6c3HX2jPM`, project `6j52c7GW2XmMcRXw`) and the code findings of 2026-12-07 written into each task below. No separate design doc.

## Global Constraints

- Repo `/Volumes/PortableSSD/AMSSolutions/Herculex/Herculex`. Read `CLAUDE.md` first; its Commands and Gotchas sections apply to every task.
- Flutter is `~/flutter-3.44/bin/flutter`, never `flutter` on PATH (3.41.4 is Tremble's).
- Analyze with `~/flutter-3.44/bin/dart analyze lib test tool scripts docs` (whole-project analyze kills the analysis server on the Mac). 0 errors required; no new warnings in touched files.
- `dart format` only the files you touched.
- No hand-written file over 600 lines; `dart run tool/check_structure.dart` must not list a file this plan touched that it did not list before.
- After any `flutter test` run: `git restore outputs/`.
- If VS Code rewrote `pubspec.lock`: `git restore pubspec.lock && ~/flutter-3.44/bin/flutter pub get`.
- `.git` on the SSD collects `._*` files: `find .git -iname '._*' -delete` when git prints `non-monotonic index`.
- Imports are `package:herculex/...`. Time goes through `Clock`; calendar days through `addDays` / `calendarDaysUntil`.
- Risk: T2 and T3 touch auth = HIGH. **Get the founder's explicit "go" in chat before writing T2 or T3 code.** T1, T4–T7 are LOW/MEDIUM.
- Never use the founder's own Hevy or Health data, and never Martin's account. Test accounts only.
- Commit messages: conventional commits, ending with the attribution line the session gives you.
- Push to `origin` only with the founder's OK (Martin also pushes to `master`; `git pull --ff-only` before each merge).
- When a task is merged and verified, complete its Todoist subtask (IDs in each task) with `mcp__claude_ai_Todoist__complete-tasks`. New work found on the way → add a subtask under `6j6Mgwh6c3HX2jPM`, in Slovenian.
- Copy in the app is English.

## Review Focus

1. **Reset link opened on another device** (code verifier missing): must still show the existing "Link not accepted" notice, never the reset screen. → T2, test `a recovery link without a verifier is a link failure, not a recovery`.
2. **The recovery event replayed** to a listener created later (account wipe rebuilds providers): must not reopen the reset screen a second time. → T2, test `the same recovery is reported once`.
3. **Sheet dismissed by swipe or tap outside** while the weight field is being typed in: the keyboard must close too, not only on "Cancel". → T1, test `dismissing the sheet by tapping outside closes the keyboard`.
4. **A day that already has a manually logged weight**: a Health sample for that day must not overwrite it. → T5, test `a day with a logged weight keeps it`.
5. **Re-import after Undo**: the workouts come back (their soft-deleted rows must not block or collide). → T6, test `importing again after undo brings the workouts back`.

---

## Step 0: Baseline (before any task)

Martin's `e237facc` (schema v55, 81 files) landed on `master` on 2026-12-07 without a review or a recorded test run. Know what is already red before you change anything.

- [ ] `git pull --ff-only` and note the HEAD SHA.
- [ ] Run: `~/flutter-3.44/bin/flutter test > /tmp/hx-baseline.txt 2>&1; echo $?` then `tr '\r' '\n' < /tmp/hx-baseline.txt | grep -E "^[0-9:]+ \+[0-9]+.*(All tests passed|Some tests failed)" | tail -1`. Expected: ~4370+ passed. Record pass/skip/fail counts and the names of any failures.
- [ ] Run analyze (command above), record the error count. Run `dart run tool/check_structure.dart`, record the count (was 61 before `e237facc`).
- [ ] `git restore outputs/`.
- [ ] If anything is red: tell the founder, add a Todoist subtask "Martin e237fac: <what fails>", and do not fix it inside these tasks.

---

### Task 1: Weight sheet: keyboard stays open after cancelling (Todoist `6j7PVMGJgJm9x26P`)

"Ko daš vnos teže ampak se odločiš da prekličeš, ne izgine numpad." Assumed screen: the bodyweight sheet `WeightPickerSheet` (dashboard bodyweight card, quick log). If the founder says it is a set's weight field in a workout instead, stop and re-scope.

Found: the sheet has a manual-entry `TextField` with `_manualInputFocus`. Its close icon (`weight_picker_sheet.dart:356`), Cancel (`:483`) and Save (`:504`) all `Navigator.pop` without releasing focus, and swipe-down / barrier tap pop it with no hook at all. Focus then goes back to whatever the route below had, and the iOS number pad stays.

**Branch:** `fix/weight-sheet-keyboard`

**Files:**
- Modify: `lib/features/measurements/presentation/weight_picker_sheet.dart` (`show()` at :31, the three pop sites)
- Test: `test/weight_picker_sheet_test.dart`

**Interfaces:**
- Produces: `void _close([double? resultKg])` in `_WeightPickerSheetState`: unfocuses (`FocusManager.instance.primaryFocus?.unfocus()`), then `Navigator.of(context).pop(resultKg)`. `WeightPickerSheet.show` keeps its signature.

- [ ] **Step 1: Write the failing tests** in `test/weight_picker_sheet_test.dart`, reusing that file's existing pump helper. Each: open the sheet via `WeightPickerSheet.show`, enter manual editing the way the UI does (read the widget for the tap target), `await tester.enterText(find.byType(TextField), '81.4')`, assert `tester.testTextInput.isVisible` is true, then:
  - `cancel while typing a weight closes the keyboard`: tap `find.text('Cancel')`, `pumpAndSettle`, expect `tester.testTextInput.isVisible` false and `find.byType(WeightPickerSheet)` findsNothing, and the awaited `show` result is `null`.
  - `the close icon while typing closes the keyboard`: same via `find.byIcon(Icons.close_rounded)`.
  - `dismissing the sheet by tapping outside closes the keyboard`: `tester.tapAt(const Offset(10, 10))`, same expectations.
  - `saving while typing returns the typed weight and closes the keyboard`: tap the Save button, expect the result `81.4` (metric) and keyboard hidden.
- [ ] **Step 2: Run** `~/flutter-3.44/bin/flutter test test/weight_picker_sheet_test.dart`. Expected: the keyboard assertions FAIL. If they pass, the widget test does not reproduce the device bug: use superpowers:systematic-debugging (check what holds focus after the pop: `FocusManager.instance.primaryFocus`) before changing code.
- [ ] **Step 3: Implement** `_close`, route the three pop sites through it, and in `show()` chain `.whenComplete(() => FocusManager.instance.primaryFocus?.unfocus())` on `showModalBottomSheet` for swipe and barrier dismissals.
- [ ] **Step 4: Run** the test file again. Expected: all PASS.
- [ ] **Step 5: Verify and merge.** Analyze, format the two files, `git restore outputs/`. Commit `fix(measurements): close the keyboard when the weight sheet closes`. `git checkout master && git pull --ff-only && git merge --no-ff fix/weight-sheet-keyboard -m "merge: weight sheet closes its keyboard"`. Device check owed by the founder (iPhone: type a weight, Cancel → number pad gone). Complete Todoist `6j7PVMGJgJm9x26P` after the founder confirms on the device.

---

### Task 2: Password reset link signs in but never asks for a new password (Todoist `6j6Mh2C7JvQRWCGv`) — HIGH, founder "go" first

"Reset pass vrže v app in ne spremeniš nič."

Found:
- `sendPasswordReset` uses `_redirectUrl('/reset-password')`, but on phones `_redirectUrl` ignores the path and returns `Env.authCallbackUrl` (`supabase_auth_service.dart:94`). The path only matters on the web.
- gotrue 2.27.1 marks a PKCE recovery and, after exchanging the code, emits `AuthChangeEvent.passwordRecovery` instead of `signedIn` (`gotrue_client.dart:458`).
- Nothing in the app reacts to that event: `authStateChanges()` maps every event to its session, so the user is just signed in. The router keeps `/reset-password` once there (`router.dart:171`) but nothing ever goes there on a phone.

Fix: carry the recovery event up the same path link failures take, and navigate to `AppRoutes.resetPassword`.

**Branch:** `fix/password-reset-link`

**Files:**
- Modify: `lib/features/auth/domain/auth_provider_service.dart` (new member)
- Modify: `lib/features/auth/data/supabase_auth_service.dart`
- Modify: `lib/features/auth/data/unconfigured_auth_service.dart`
- Modify: every other `implements AuthProviderService` (`grep -rn "implements AuthProviderService" lib test`; at least `test/auth/fake_auth_provider_service.dart`)
- Modify: `lib/features/auth/data/auth_repository.dart`
- Modify: `lib/features/auth/application/auth_link_providers.dart`
- Create: `lib/features/auth/presentation/widgets/auth_password_recovery_listener.dart`
- Modify: `lib/app/app.dart:1297` (wrap next to `AuthLinkFailureListener`)
- Test: `test/auth/auth_password_recovery_test.dart` (new; model it on `test/auth/auth_link_failure_test.dart`)

**Interfaces:**
- Produces: `AuthProviderService.passwordRecoveries()` → `Stream<void>`: emits once per recovery link that produced a session. Doc comment: "The emailed password-reset link was used; the user must now choose a new password."
- Produces: `@visibleForTesting static Stream<void> SupabaseAuthService.recoveriesFrom(Stream<AuthState> source)`: passes `AuthState`s whose `event == AuthChangeEvent.passwordRecovery`, drops every error (link failures already travel through `authStateChanges()`), and reports each `AuthState` instance at most once across all listeners (an `Expando<bool>` like `_reportedLinkFailures`). `passwordRecoveries()` = `recoveriesFrom(_client.auth.onAuthStateChange)`.
- Produces: `AuthRepository.passwordRecoveries()` → `Stream<void>`, same delivery rule as `linkFailures()`: a recovery that arrives before anyone listens (the link that launched the app) goes to the first listener. Subscribe in the constructor next to `_sub`; cancel it in `dispose` with `_sub`.
- Produces: `authPasswordRecoveryProvider` (`StreamProvider<void>`) in `auth_link_providers.dart`.
- Produces: `AuthPasswordRecoveryListener({required Widget child})`, a `ConsumerWidget`: `ref.listen(authPasswordRecoveryProvider, …)` → on data, `ref.read(routerProvider).go(AppRoutes.resetPassword)`.

- [ ] **Step 1: Write the failing tests** in `test/auth/auth_password_recovery_test.dart`:
  - `a passwordRecovery event is a recovery`: `recoveriesFrom(Stream.value(AuthState(AuthChangeEvent.passwordRecovery, null)))` emits exactly one event.
  - `sign-in, token refresh and sign-out are not recoveries`: a stream of `signedIn`, `tokenRefreshed`, `signedOut` states emits nothing.
  - `the same recovery is reported once`: one `AuthState` instance pushed twice (or listened to by two subscribers of a broadcast controller that replays it) yields one event in total.
  - `errors on the auth stream are ignored`: a stream with an `AuthException` error followed by a recovery emits one event and no error.
  - `a recovery link without a verifier is a link failure, not a recovery`: `SupabaseAuthService.isLinkFailure(const AuthException('Code verifier could not be found in local storage.'))` is true and `recoveriesFrom` of an error-only stream emits nothing.
  - `a recovery before anyone listened reaches the first listener`: with `FakeAuthProviderService` emitting a recovery before `AuthRepository.passwordRecoveries()` is listened to, the first listener receives it and a second listener does not.
  - `a recovery opens the reset-password screen` (widget test): `ProviderScope` overriding `authRepositoryProvider` with a repository over the fake and `routerProvider` with a two-route `GoRouter` (`/` and `AppRoutes.resetPassword`), `MaterialApp.router` whose `builder` wraps the child in `AuthPasswordRecoveryListener`. Emit a recovery, `pumpAndSettle`, expect the router's current location `AppRoutes.resetPassword`.
- [ ] **Step 2: Run** `~/flutter-3.44/bin/flutter test test/auth/auth_password_recovery_test.dart`. Expected: compile FAIL (members missing).
- [ ] **Step 3: Implement** the members listed under Interfaces, in that order (interface → Supabase → unconfigured and fakes → repository → provider → listener → `app.dart`). `FakeAuthProviderService` gets a `StreamController<void>.broadcast()` and an `emitRecovery()` helper.
- [ ] **Step 4: Run** the new test file, then `~/flutter-3.44/bin/flutter test test/auth test/features/auth`. Expected: all PASS.
- [ ] **Step 5: Verify and merge.** Analyze, format touched files. Commit `fix(auth): open the new-password screen from the reset link`. Merge to `master` with `--no-ff` (`merge: password reset link asks for the new password`).
- [ ] **Step 6: Device check (founder, iPhone):** Forgot password with the founder's own address (a team member address, so the built-in mailer delivers it even before T3) → tap the link on the same phone → "choose a new password" screen → save → sign out → sign in with the new password. Also: open the same link a second time → "Link not accepted". Complete Todoist `6j6Mh2C7JvQRWCGv` after it passes.

---

### Task 3: Verification email doesn't arrive (Todoist `6j6MgxQVqRWJq2Fv`) — HIGH, mostly founder dashboard work

"Ne dela verif email."

Found: the project has no custom SMTP in git, and Supabase's built-in mailer (docs, checked 2026-12-07 via Context7, `supabase.com/docs/guides/auth/testing-auth-flows`) sends **only to the organization's team members** (others fail with `email_address_not_authorized`) and **2 emails per hour project-wide** (`over_email_send_rate_limit`). That explains why the founder's own reset email arrives and real sign-ups don't. Also: Site URL is still `http://localhost:3000` (STATE 12-06).

Claude has no Supabase dashboard access and must not ask for keys in chat. Claude prepares and checks; the founder clicks.

**Branch:** `fix/auth-email-delivery` (only for the small code part)

**Files:**
- Modify: `lib/features/auth/data/supabase_auth_service.dart` (`failureMessage`, :78)
- Test: `test/auth/supabase_auth_service_test.dart`

- [ ] **Step 1: Confirm the cause with the founder.** Ask them to open Supabase → project `ldzgyzigvbwofbswitrv` → Authentication → Logs and look for a sign-up from a non-team address: expected `email_address_not_authorized` or `over_email_send_rate_limit`. Also Authentication → Emails → SMTP Settings: expected "custom SMTP disabled". If the log says something else, switch to superpowers:systematic-debugging and stop this task's plan.
- [ ] **Step 2: Founder decision:** sender address and provider. Recommend Resend (already used for Tremble) with a verified sending domain the founder owns (e.g. `herculex.app` if that is the domain behind `app.herculex.app`), sender `Herculex <no-reply@…>`. Before writing the steps for the founder, read Resend's current SMTP docs (host, port, username) and Supabase's `auth-smtp` guide; don't recite them from memory.
- [ ] **Step 3: Founder applies (Claude gives the click path):** domain verification in Resend (DNS records), API key → Supabase SMTP Settings (enable custom SMTP, sender name "Herculex"), Authentication → Rate Limits → email limit raised from the post-SMTP default of 30/hour to what the founder accepts. Authentication → URL Configuration: Site URL set to the production web origin the founder chooses (not `localhost:3000`); Redirect URLs keep `io.supabase.herculex://login-callback/` and add the web origin.
- [ ] **Step 4: Write the failing test** in `test/auth/supabase_auth_service_test.dart`: `an address the mailer refuses gets a readable message`: `SupabaseAuthService.failureMessage(const AuthException('Email address not authorized', code: 'email_address_not_authorized'))` equals `"We couldn't send an email to this address. Please try again later."`. Run it, expect FAIL.
- [ ] **Step 5: Implement** the `'email_address_not_authorized'` arm in `failureMessage` with exactly that string. Run, expect PASS. Analyze, format, commit `fix(auth): explain when the mailer refuses an address`, merge `--no-ff`.
- [ ] **Step 6: Verify live (founder, phone):** sign up with a fresh non-team test address → email arrives within a minute → link opens the app signed in. Complete Todoist `6j6MgxQVqRWJq2Fv`.

---

### Task 4: Branded auth emails (Todoist `6j6Mh2PWgfHx267v`)

"Emails r ugly." The project sends Supabase's default templates; none are in git.

**Branch:** `feat/auth-email-templates`

**Files:**
- Create: `supabase/templates/confirmation.html`, `recovery.html`, `magic_link.html`, `email_change.html`, `invite.html`, `reauthentication.html`
- Modify: `supabase/config.toml` (one `[auth.email.template.<name>]` block each, `subject` + `content_path = "./supabase/templates/<name>.html"`; this serves local `supabase start` and documents what production should hold)
- Test: `test/auth/email_templates_test.dart`

**Interfaces:** none in Dart.

Design: one shared layout. Light background (most mail clients), centered 480px card, "HERCULEX" text wordmark (no hosted images: nothing is public to link to), one sentence of body copy, one button in brand primary `#0A84FF` with white text, the raw link underneath for clients that block buttons, a one-line footer ("You got this email because someone used this address in Herculex. If that wasn't you, ignore it."). Inline CSS only, table layout, no `<script>`, no external stylesheet. Subjects: "Confirm your Herculex account", "Reset your Herculex password", "Your Herculex sign-in link", "Confirm your new email", "You're invited to Herculex", "Your Herculex verification code".

Variables: every template except `reauthentication` uses `{{ .ConfirmationURL }}` (the PKCE flow needs it; never build the link from `{{ .TokenHash }}` here). `reauthentication` shows `{{ .Token }}`. Check the variable list against Supabase's current "Email Templates" doc before writing.

- [ ] **Step 1: Write the failing test** `test/auth/email_templates_test.dart` (plain `dart:io` reads, path from the repo root):
  - `every auth email template exists`: the six files exist.
  - `link emails carry the confirmation URL`: the five non-reauthentication files contain `{{ .ConfirmationURL }}` at least twice (button and raw link).
  - `the reauthentication email carries the code`: contains `{{ .Token }}`.
  - `templates are self-contained`: none contains `<script`, `<link `, or `src="http` (case-insensitive).
  - `config.toml points at each template`: `supabase/config.toml` contains `content_path = "./supabase/templates/<name>.html"` for each.
- [ ] **Step 2: Run** `~/flutter-3.44/bin/flutter test test/auth/email_templates_test.dart`. Expected: FAIL.
- [ ] **Step 3: Write the six templates and the config blocks.** Show the founder a rendered preview of `confirmation.html` (open it in a browser or publish it as a private artifact) before writing the other five.
- [ ] **Step 4: Run** the test again. Expected: PASS. Commit `feat(auth): branded Herculex auth emails`, merge `--no-ff`.
- [ ] **Step 5: Founder applies:** Supabase → Authentication → Emails → Templates: paste each subject and body. (Do not run `supabase config push`: it would also push the repo's other auth settings to production.) Verify with T3's sign-up and T2's reset: both emails arrive branded and the links still work. Complete Todoist `6j6Mh2PWgfHx267v`.

---

### Task 5: Weight from Apple Health never reaches Herculex's weight (Todoist `6j7PVG3vFcp2R8Pw`)

"Apple Health weight ni posodobljeno."

Found: `runDailySync` reads the newest Health `WEIGHT` of the last 7 days (`health_service.dart:174`) and stores it only as a `health_samples` row with kind `weight_kg` (`:668`). Nothing reads that row into `body_measurements` (`metric = 'bodyweight'`), which is what the bodyweight card, the profile weight (`_syncProfileWithLatestWeight`) and TDEE use. Herculex never writes weight to Health (`_readWriteTypes` is WATER, NUTRITION, WORKOUT), so importing cannot loop.

Rule: for each of the last 7 calendar days, the newest Health weight sample of that day becomes that day's bodyweight, **unless the day already has a bodyweight entry** (a manual entry wins; the first Health import of a day also stays until the user changes it).

**Branch:** `fix/health-weight-import`

**Files:**
- Create: `lib/features/health/domain/health_weight_import.dart` (pure Dart)
- Modify: `lib/features/health/data/health_service.dart` (new reader next to `_readLatestNumeric`, :531; file is already long: if it would pass 600 lines, put the reader in a `part` under `health_service/`)
- Create: `lib/features/health/application/health_weight_sync.dart`
- Modify: `lib/features/health/application/health_auto_sync.dart:48` (call after `runDailySync`)
- Modify: `lib/features/health/presentation/health_integrations_view.dart:928` and `health_platform_detail_view.dart:270` (manual "Sync now")
- Modify: `lib/features/measurements/data/measurements_repository.dart` only if it lacks a "which of these days have a bodyweight" query
- Test: `test/features/health/health_weight_import_test.dart`, `test/features/health/health_weight_sync_test.dart`

**Interfaces:**
- Produces (domain): `class HealthWeightSample { const HealthWeightSample({required this.at, required this.kg}); final DateTime at; final double kg; }`
- Produces (domain): `Map<String, double> healthWeightsToImport({required List<HealthWeightSample> samples, required Set<String> daysWithBodyweight})`. Keys are `dateIso` in the same format `logMeasurement` callers use (find it in `quick_log_weight.dart`; reuse the helper, don't write a new formatter). Latest sample per local day; skips days in `daysWithBodyweight`; skips `kg` outside `20.0..300.0` or non-finite.
- Produces (data): `Future<HealthRead<List<HealthWeightSample>>> HealthService.readWeightSamples({int days = 7})`: same try/catch and `HealthRead` statuses as `_readLatestNumeric`; window `clock.now().addDays(-days)` to now + 15 min.
- Produces (application): `Future<int> syncHealthWeights(Ref ref)`: reads samples, asks the measurements repository which of those days have a bodyweight, calls `logMeasurement(dateIso:, metric: 'bodyweight', value:)` per result, returns how many it wrote. Never throws: a failed read returns 0.

- [ ] **Step 1: Write the failing domain tests** in `health_weight_import_test.dart`:
  - `the newest sample of a day wins`: samples 07:00 80.2 and 21:00 80.9 on the same day → `{day: 80.9}`.
  - `a day with a logged weight keeps it`: that day in `daysWithBodyweight` → empty map.
  - `each day is imported separately`: three days → three entries.
  - `implausible weights are ignored`: 0, 12.0, 450.0, `double.nan` → empty.
  - `a sample just after midnight belongs to the new day`: 00:05 local → the next day's key.
- [ ] **Step 2: Run** it. Expected: FAIL (file missing).
- [ ] **Step 3: Implement** `health_weight_import.dart`. Run: PASS.
- [ ] **Step 4: Write the failing sync test** in `health_weight_sync_test.dart` with an in-memory `AppDatabase` and a fake `HealthAdapter` (reuse the one in `test/health_service_read_state_test.dart`): Health holds 81.0 yesterday and 80.6 today, the DB has a manual 82.0 yesterday → after `syncHealthWeights`, bodyweight yesterday is 82.0, today 80.6, return value 1, and the profile weight is 80.6. A second run writes 0.
- [ ] **Step 5: Implement** `readWeightSamples` and `syncHealthWeights`; wire the three call sites. Run both test files and `test/health_*`: PASS.
- [ ] **Step 6: Verify and merge.** Analyze, format, `check_structure`. Commit `fix(health): bring Health weigh-ins into Herculex's weight`, merge `--no-ff`. Founder device check: a weigh-in saved in Apple Health appears on the bodyweight card after opening Herculex. Complete Todoist `6j7PVG3vFcp2R8Pw`.

---

### Task 6: Workout import counts renamed or shifted workouts twice (Todoist `6j7PVC9FRjp3vhJw`)

"Import workouts ignore duplicates."

Found (`workout_import_repository.dart:229` `_plan`): a workout is "already imported" only when its UUID matches, and the UUID comes from `sourceKey` = source + **title** + start + end (`imported_workout.dart:100`). Rename a workout in Hevy, export again, and it imports a second time; the same happens if the export's times shift by seconds. Overlap is checked only against sessions logged in Herculex, never against earlier imports.

Fix, without changing `sourceKey` (changing it would make every existing import look new): also count a workout as already imported when an existing, not-deleted session imported from the **same source** starts and ends within `importDuplicateTolerance` of it.

**Step 0 of this task:** ask the founder which duplicate they saw (same file twice? renamed workout? Hevy + Apple Health?). If it is Hevy + Apple Health, that belongs to the Health design (Part 2) and this task only does the part below.

**Branch:** `fix/import-duplicates`

**Files:**
- Modify: `lib/features/workout_import/data/workout_import_repository.dart` (`_plan`)
- Test: `test/features/workout_import/workout_import_repository_test.dart`

**Interfaces:**
- Produces: `const importDuplicateTolerance = Duration(seconds: 60);` top-level in `workout_import_repository.dart`.

- [ ] **Step 1: Write the failing tests** in the existing test file, using its helpers:
  - `a workout renamed in a later export is not imported twice`: import workout W; import W with a different title and the same times → preview `newWorkouts == 0`, `alreadyImported == 1`.
  - `a workout whose times moved by under a minute is not imported twice`: start and end +30 s → `alreadyImported == 1`.
  - `a different workout a few minutes later still imports`: start +10 min → `newWorkouts == 1`.
  - `importing again after undo brings the workouts back`: import, undo, import again → `newWorkouts` equals the original count and the sessions exist (not deleted). If this one already passes, keep it as a guard.
- [ ] **Step 2: Run** `~/flutter-3.44/bin/flutter test test/features/workout_import/workout_import_repository_test.dart`. Expected: the first two FAIL.
- [ ] **Step 3: Implement** in `_plan`: build `previousImports` = existing sessions where `importSourceOf(s.notes) == source`; a workout is `alreadyImported` when its UUID matches **or** some previous import has `|startedAt − w.startedAt| ≤ tolerance` and `|endedAt − w.endedAt| ≤ tolerance`.
- [ ] **Step 4: Run** the file and `test/features/workout_import/`. Expected: all PASS.
- [ ] **Step 5: Verify and merge.** Analyze, format. Commit `fix(import): skip workouts already imported under another name`, merge `--no-ff`. Complete Todoist `6j7PVC9FRjp3vhJw`.

---

### Task 7: Diagnose: exercise calories from other apps' workouts don't show (part of Todoist `6j7m6mGJV6WWp2PP`)

"Ko iz neke druge aplikacije narediš workout, gre na MyFitnessPal, na Apple Health, dokler pa na Herculex ne gre. Niti kalorije porabljene." The **workout** half is Part 2 (design). This task covers only "niti kalorije porabljene". Diagnose before fixing: use superpowers:systematic-debugging.

What the code does today: `runDailySync` sums today's `ACTIVE_ENERGY_BURNED` (`health_service.dart:156`) into `health_samples` `active_kcal`; `todayExerciseKcalProvider` (`dashboard_providers.dart:138`) adds it to remaining calories. Sync runs on app open, on resume and every 20 min, throttled to 15 min (`health_auto_sync.dart`), only while the app is open.

Hypotheses to check, in this order, with the founder's phone and a workout from another app:
1. Timing: the workout was saved after Herculex's last sync, and the founder looked within the 15-minute throttle. Check by pulling "Sync now".
2. Permission: Active Energy was never granted for reading (HealthKit never says; Settings → Health → Data Access → Herculex shows it).
3. Expectation: the founder expects the workout's own calories (`totalEnergyBurned` of the workout) shown with the workout, not the day's active energy in the calorie budget.
4. Source: the other app writes the workout but not Active Energy samples (Health app → Active Energy → Show All Data → filter by that app).

- [ ] **Step 1:** Run the checks with the founder, record which hypothesis holds.
- [ ] **Step 2:** If 1 or 2: no code; tell the founder, and if the cause is the throttle, add a Todoist subtask proposing a sync when Health has new data (HealthKit observer), not a shorter throttle. If 3 or 4: it belongs in the Part 2 design; write the finding there.
- [ ] **Step 3:** Add a comment with the finding to Todoist `6j7m6mGJV6WWp2PP`. Do not complete it (Part 2 owns the rest).

---

## Part 2: Design first, no code in this plan

These three are new features. Each needs superpowers:brainstorming with the founder, then its own plan. Do them after T1–T7, in this order.

1. **Workouts from Apple Health / Health Connect become sessions** (Todoist `6j7m6mGJV6WWp2PP`, workout half). This is W1b in `.planning/sessions/2026-12-06-NEXT-PROMPTS.md`; use that prompt as is. Already decided (2026-12-03): import by button, the user confirms. Fold in T7's finding and T6's tolerance rule.
2. **Import workout routines** (Todoist `6j7PV8gv6vC6PqMP`). Open questions: from which app (Hevy CSV holds finished workouts only, not routines; Hevy's API needs Hevy Pro), into what (Herculex templates or programs; Martin's `e237facc` reworked `templates_view.dart` and programs, so align with him first per the collaboration model: he owns his ideas, don't edit his work in flight).
3. **Import workouts from an image** (Todoist `6j7PV9MhxVMPF5JP`). Runs through `gemini-analyze`, so **D1 (deploy that function) must be done first**. Open questions: screenshot of another app vs. a handwritten log; preview and confirm before anything is written (house rule: AI never writes to the database, the user confirms); reuse the Hevy import's exercise mapping and logbook.

## Done when

- T1–T6 merged to `master`, each with its tests, analyze at 0 errors, and the full `flutter test` run no worse than Step 0's baseline.
- T7's finding recorded in Todoist.
- `.planning/STATE.md` gets a "Session update — <date>" entry and `.planning/sessions/<date>-NEXT-PROMPTS.md` lists what is owed (device checks, dashboard steps, Part 2).
