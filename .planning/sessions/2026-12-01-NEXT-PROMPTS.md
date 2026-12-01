# Next-session prompts — 2026-12-01

Session record: `.planning/STATE.md` → "Session update — 2026-12-01".

## Execution order

1. ~~P1: merge PR #5~~. Done on 2026-12-01 as `1ed31537`.
2. **P3: show a notice when a confirmation link fails.** Ready now.
3. **P2: Google sign-in on iOS.** BLOCKED until the founder sends the iOS
   OAuth client ID. It can run before or after P3; both touch
   `supabase_auth_service.dart`, so don't run them in parallel.
4. ~~P4: investigate account switch, transitions, permissions~~. Done on
   2026-12-01. Report: `.planning/sessions/2026-12-01-P4-INVESTIGATION.md`.
   Reproduction tests: branch `investigate/account-switch` (`06644efe`).
5. **P5: account switch isolation (CRITICAL).** Ready now, and first: a
   switch currently copies one person's profile into another's account.
6. **P7: permissions on iPhone and in onboarding.** Ready now. Run after
   P5: both touch onboarding and routing.
7. **P6: opaque page transitions.** Ready now. Independent of P5 and P7
   (design system only), so it can run in parallel with either.

### Founder decisions on P4 (2026-12-01, binding for P5–P7)

1. **Different account signs in → wipe the previous account's local data.**
   Yes.
2. **Production cleanup → delete BOTH accounts** from the 2026-12-01
   device test: the original Gmail account (A) and the new one created that
   evening (B). Both go, A's data included. The executor confirms the two
   addresses with the founder before deleting anything.
3. **Data created before ever signing in** stays with whichever account
   signs in first (today's behaviour). Kept. The founder said "yes, I
   guess", so explain it again in one sentence when P5 reports back.
4. **Onboarding asks for every permission the phone app uses** (not
   notifications only), each with an explanation and a skip. In-context
   requests remain as the fallback. This is the session's reading of "for
   what we ask from the phone". If the founder meant otherwise, they
   correct it before P7.
5. **First sync can't finish after signing in to a different account →
   "ghost mode", not onboarding and not a blocking screen.** Use the
   account's cached data if the phone has any (in practice only when it is
   the same account). Otherwise the person enters the app signed in to an
   empty account: the bundled training programs and catalogue work,
   personal stats (BMI, body fat, TDEE, targets) are absent, and anything
   logged belongs to that account and syncs once connected. When the
   connection returns, the account's data arrives and the stats are worked
   out again. Show it as a friendly offline state ("like Chrome's dinosaur"),
   not an error. Note: email/Apple/Google sign-in itself needs the network,
   so this covers a connection that drops or is too slow between sign-in
   and the first pull.

## Founder actions (not prompts)

- **On the iPhone:** sign up with a fresh address (e.g. a `+test1` alias), then
  tap the confirmation link on the same phone. The app should open and move to
  the intro. If Chrome shows `about:blank` instead, send a screenshot.
- **Google Cloud:** create an OAuth client of type iOS for bundle
  `com.ams.herculex`. This unblocks P2.
- **Supabase → URL Configuration:** the Site URL is still
  `http://localhost:3000`. Mobile doesn't need it. Before the web app ships,
  set the Site URL and add `https://app.herculex.app/**` to Redirect URLs.
- **VS Code:** the Dart extension uses Flutter 3.41.4 (`~/flutter`) for this
  repo and rewrites `pubspec.lock` after checkouts. Don't commit that (see
  CLAUDE.md Gotchas).
- **PR #4** (Martin, `fix/code-review-2026-11-29`): Martin's call to finish and
  merge.

---

## P1 — DONE: PR #5 merged (`1ed31537`, 2026-12-01)

The founder approved the merge after the device test confirmed Apple sign-in.
The fixes from that test landed first in `80cbd488`. Details are in STATE.md
under "Session update — 2026-12-01, afternoon". The email-link device check is
still OWED by the founder (see the founder actions above).

---

## P2 — Turn on Google sign-in for iOS

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new branch from master
Phase/plan: none

GOAL
On the iPhone, "Continue with Google" opens the account picker and signs in
to Supabase, with no crash.

EVIDENCE — how this was found
2026-12-01 crash reports: GIDSignIn signInWithOptions raises an NSException
(abort) when no iOS client id is configured. The only Google client id
anywhere in the repo is the web one (345691612929-fhm73…). PR #5 added a
guard so iOS now shows "Google sign-in isn't set up on iPhone yet" instead
of crashing. BLOCKED until the founder supplies the iOS OAuth client id.

LOC — where to fix (anchors verified on 1ed31537)
- ios/Runner/Info.plist:41 — CFBundleURLTypes, currently only io.supabase.herculex
- lib/core/utils/env.dart:24 — googleIosClientId from GOOGLE_IOS_CLIENT_ID
- lib/features/auth/data/supabase_auth_service.dart:48 — clientId passed to GoogleSignIn
- lib/features/auth/data/supabase_auth_service.dart:166 — the iOS guard
- .vscode/launch.json:12 — dart-defines for the "Herculex (Supabase)" config

WHY
Google is one of the three sign-in options on the first screen; on iPhone it
currently only shows a message.

HOW
1. Add the reversed client id (com.googleusercontent.apps.<id-prefix>) as a
   second CFBundleURLSchemes entry in Info.plist:41. Without it the SDK aborts
   the app for a different reason ("missing URL scheme"), and Dart can't catch
   that.
2. Pass --dart-define=GOOGLE_IOS_CLIENT_ID=<id> in launch.json and in the
   iOS build command. The guard at :166 keys off it.
3. Founder (Supabase → Auth → Google): add the iOS client id to Client IDs
   and enable "Skip nonce check". The iOS SDK embeds a nonce the app can't
   pass to signInWithIdToken.
4. serverClientId stays the web id: Supabase verifies the token against it.
Traps: don't drop the guard. A build without the define must still not crash.

VERIFICATION
- flutter analyze 0 errors; flutter test all pass
- Device: Continue with Google → picker → signed in; the Supabase Auth Users
  list shows the user with provider google
- plutil -lint ios/Runner/Info.plist → OK

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: HIGH (auth, Info.plist). Founder approval: REQUIRED before code
  (and the client id).
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```

---

## P3 — Tell the user when a confirmation link fails

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new branch from master
Phase/plan: none

GOAL
Opening an expired confirmation link, or one from another device, shows a
clear notice ("That link has expired or was opened on another device — sign
in with your email and password") instead of nothing.

EVIDENCE — how this was found
Security review of PR #5 (2026-12-01), checked against supabase_flutter
2.17.1: SupabaseAuth._handleDeeplink catches the AuthException from
getSessionFromUrl and calls auth.notifyException, which puts the error on
onAuthStateChange. Herculex maps that stream at
supabase_auth_service.dart:102 and listens at auth_repository.dart:21 with no
onError, so the error goes to the global error handler and the user sees
nothing.

LOC — where to fix (anchors verified on 1ed31537)
- lib/features/auth/data/supabase_auth_service.dart:102 — authStateChanges() maps onAuthStateChange
- lib/features/auth/data/auth_repository.dart:21 — _sub = …listen(…) without onError
- lib/features/onboarding/presentation/widgets/onboarding_auth_flow.dart:82 — EmailConfirmationPending handler (shows the inbox notice; moved from onboarding_view.dart:253 in 939a3685, re-verified on 5f20f3e2)

WHY
The email is confirmed server-side when the link is tapped, so the user can
sign in, but the app gives no hint and they think sign-up failed.

HOW
Expose link failures as their own stream on AuthRepository (or a provider),
mapped to a domain type in auth/domain, and have onboarding / sign-in show an
info notice. Don't put errors on authSessionProvider: it drives routing, and
an error state there would break it. Test with FakeAuthProviderService
emitting an error (test/auth/fake_auth_provider_service.dart).

VERIFICATION
- New widget test: an emitted link failure shows the notice and keeps the form
- flutter analyze 0 errors; flutter test all pass
- Device: sign up with email A, then with email B (this replaces the stored
  PKCE verifier), then tap A's confirmation link → the app opens and shows the
  notice; A then signs in with email + password

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: HIGH (auth). Founder approval: REQUIRED before code.
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```

---

## P4 — Investigate: account switch keeps the old profile, screen overlap, no permission asks

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: investigate/account-switch (new, from master) for any test commits
Phase/plan: none

GOAL
A written root-cause report for the three problems below, each backed by
file:line evidence and, where feasible, a failing test that reproduces it,
plus a 5-step fix plan per problem for founder approval. No production code
changes.

EVIDENCE — founder's report from the iPhone 15, 2026-12-01 (build 82ecfd76)
1. Account switch. Signed out of account A (full profile and data), created
   account B on the sign-in page, and went straight into the app with A's
   profile, with no intro and no onboarding. Not new in PR #6: the old
   Settings sign-in sheet kept the local profile too.
2. Transitions. "When swiping between screens, the previous screen's text
   shows through and the overlap is ugly."
3. Permissions. The app never asked for camera permission (or others).

LOC — starting points (verified on 5f20f3e2; re-grep before relying on them)
Problem 1:
- lib/features/auth/presentation/account_sign_in_view.dart:42 — any sign-in
  from the signed-out page does context.go(AppRoutes.app)
- lib/app/router/router.dart:261 — the only gate is "a local profile exists"
- lib/features/profile/data/local_profile_repository.dart:10 — profile in
  SharedPreferences under 'herculex.profile'
- lib/app/synced_preferences.dart:27 (and :91) — that key is a SYNCED pref
- lib/data/sync/sync_service.dart:353 — _claimLocalDatabaseFor; on a uid
  change wipes only drift + photos (wipeAllLocalUserData,
  lib/data/local/local_data_wipe.dart:28), not SharedPreferences
- lib/features/auth/data/account_deletion_service.dart:48 —
  clearAllLocalDataOnly (does clear the profile)
Problem 2:
- lib/design_system/components/hx_screen_shell.dart:172 — Scaffold
  backgroundColor: Colors.transparent on every pushed screen
- lib/design_system/theme/app_theme.dart:317 — CupertinoPageTransitionsBuilder
- lib/features/onboarding/presentation/widgets/onboarding_slide_switcher.dart:46
Problem 3:
- lib/features/onboarding/presentation/views/onboarding_view.dart:22 — the
  design's permission steps "are not part of this build yet"
- barcode_scanner_view.dart, buddy_join_scanner_view.dart, features/health/,
  device_calendar_backend.dart; ios/Runner/Info.plist (read only)

WHY
1 is a privacy problem (GDPR) if A's synced profile reaches B's cloud
account, and a new account never gets onboarding. 2 makes the app look
broken. 3 is what the founder expects from a first run.

HOW
Problem 1: establish (a) the order on sign-in with a different uid (claim/
wipe, pull, push of synced prefs) and prove with a test using
test/sync/fake_sync_backend_service.dart whether A's prefs reach B's
backend; (b) which SharedPreferences/local state survive the uid-change
wipe; (c) what should decide onboarding vs straight into the app. Founder
decision 2026-12-01: on sign-out the data stays on the phone. Only a
DIFFERENT account is open.
Problem 2: reproduce first (screen recordings in ~/Downloads; ffmpeg for
frames). Identify the screens and the transition, with frames as evidence.
Problem 3: list every runtime permission: where/when requested, what happens
on denial, Info.plist + AndroidManifest declarations. Find the onboarding
permission design (docs/, .planning/) and say what is missing to build it.
Traps: clear ._* files before flutter test; scoped dart analyze; don't
commit a VS Code pubspec.lock rewrite; keep `git commit` alone in its
command.

VERIFICATION
- Every root cause has file:line; runtime claims have a test, log or frame.
- Reproduction tests fail for the stated reason; the rest of the suite is
  untouched.
- Fix plans follow the 5-step template in ~/.claude/CLAUDE.md.

RULES
- Investigation only: no production code, no merge, no Supabase or
  Info.plist edits. Stop after the report and plans.
- Risk: HIGH; CRITICAL for problem 1 if PII crosses accounts. Founder
  approval REQUIRED before any fix.
- On failure use superpowers:systematic-debugging.

Report at the end: root causes, evidence, reproduction tests and output,
plans, open questions for the founder.
```

---

## P5 — Account switch: never carry one person's data into another account (CRITICAL)

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: fix/account-switch-isolation (new, from master)
Phase/plan: none. Plan ID 20261201-account-switch-isolation

GOAL
Signing in as a different account than the one that owns the phone's data
never uploads, shows or keeps the previous account's data. A new account
gets onboarding. An existing account gets its own profile. If the first
sync can't finish, the person lands in "ghost mode" (below), never in the
previous account's data.

EVIDENCE — how this was found
Founder, iPhone 15, 2026-12-01: signed out of A, created B, and landed in the
app with A's profile and no onboarding. P4 traced and reproduced it; read
.planning/sessions/2026-12-01-P4-INVESTIGATION.md ("Problem 1") first.
Short version:
- SyncService._claimLocalDatabaseFor wipes drift on a uid change but not
  SharedPreferences.
- After B's first pull, SyncedPreferencesBridge.seedMissing uploads A's
  synced prefs (profile, goals, diet, supplements…) into B's cloud.
- AccountSignInView goes to the app at once, and the router only checks
  "a local profile exists".
Reproduction tests, failing on purpose: branch investigate/account-switch
(06644efe), test/sync/account_switch_preferences_test.dart. Bring them over
with `git checkout origin/investigate/account-switch -- <path>`.

LOC (verified on 5f20f3e2; re-grep)
- lib/data/sync/sync_service.dart:247 start, :264 claim, :353-369 _claimLocalDatabaseFor
- lib/data/local/local_data_wipe.dart:28 wipeAllLocalUserData (drift + photos only)
- lib/features/auth/data/account_deletion_service.dart:55-66 _wipeLocalStores (does clear prefs)
- lib/app/synced_preferences.dart:101-115 attach/detach + seedMissing on initialPullDone
- lib/data/sync/preferences/synced_preferences_bridge.dart:79-90 seedMissing
- lib/features/auth/presentation/account_sign_in_view.dart:36-44 _leave → go(app)
- lib/app/router/router.dart:250-262 profile gate; AppRoutes.restoring exists (web gate)
- lib/app/providers.dart:63-79 syncServiceProvider starts on session

FOUNDER DECISIONS (2026-12-01, see "Founder decisions on P4" above)
1. A different account signs in → wipe the previous account's local data,
   SharedPreferences included. Keep a short allowlist of device-scoped keys:
   the auth session cache 'herculex.auth_session' (wiping it signs B
   straight out), theme_mode, widget appearance. Test the exact survivor
   list.
2. Delete BOTH Supabase accounts from the 2026-12-01 test (the original Gmail
   A and the new Gmail B). Confirm both addresses with the founder first. A
   holds the founder's real data and that is accepted. Do it via Supabase →
   Authentication → Users (deletion cascades the synced tables), or have
   the founder do it. Before deleting, with founder OK, run one read-only
   query showing B's user_preferences rows that came from A. That is the
   evidence for the report.
3. Data made before ever signing in (no owner yet) stays adopted by the
   first account. Unchanged.
5. Ghost mode, if the first pull after an owner change can't finish (offline,
   dropped or very slow connection; bounded wait, e.g. ~8 s):
   - Enter the app signed in, with no profile from anyone.
   - The bundled training programs and catalogue work. Personal stats
     (BMI, body fat, TDEE, targets) show a friendly "connect to load your
     account" state, like Chrome's offline dinosaur, not an error.
   - Anything logged belongs to this account and syncs once connected.
   - When the pull completes: a cloud profile → it loads and stats are
     worked out again; no cloud profile (new account) → onboarding,
     keeping what was logged.
   - Cached data for the account is used when the phone has it (same
     owner), which is today's normal path.

HOW (5-step plan; full version in the P4 report)
a. Tests first: the two reproductions, plus a router/widget test: A signs
   out → new B → onboarding; existing B → B's profile; switch with failing
   pulls → ghost mode with no A data anywhere.
b. One "wipe the person" routine shared by switch, Clear All Data and
   deletion: drift + photos + SharedPreferences minus the allowlist, and
   clear LocalProfileRepository's stream.
c. Ordering: the claim and wipe finish before the bridge attaches or can
   seed, and before the sign-in page navigates. Put them in one session
   coordinator (features/auth/application), not in widget code. Ghost-mode
   writes are B's own, so seedMissing may seed them; only pre-claim values
   must never seed.
d. Navigation: after an owner-changing sign-in, show the restoring screen
   until the first pull or the timeout, then route by profile, or to ghost
   mode on timeout. Every in-app screen that reads the profile must
   tolerate null (grep profileProvider / currentProfile).
e. Remediation + device test (decision 2). After deleting the accounts,
   use Clear All Data on the iPhone, then: sign up A → onboard → sign out →
   sign up B → onboarding (not A's profile) → sign out → sign in A → A's
   data. Try airplane mode right after a sign-in for ghost mode.
Traps: clear ._* files before flutter test; scoped dart analyze (whole-
project analyze crashes on the Mac); don't commit a VS Code pubspec.lock
rewrite; keep `git commit` alone in its command; iOS dart-defines as
separate args.

VERIFICATION
- The two reproductions pass; full flutter test passes; scoped analyze 0
  errors; check_structure at baseline (63)
- security-reviewer agent on the diff (sync, auth, PII)
- The founder's device test (step e) passes; both test accounts are gone
  from Supabase Auth

RULES
- Risk CRITICAL. Founder approval REQUIRED before code, and again before
  any Supabase deletion or prod query. Do ONLY this task. Stop after it is
  merged to master.
- Sign-out keeps the data (founder decision 2026-12-01); don't reopen it.
- On failure use superpowers:systematic-debugging.

Report at the end: files changed, test output, accounts deleted (with the
founder's confirmation), commit SHA, deviations. In one sentence, re-explain
decision 3 to the founder.
```

---

## P6 — Pages cover each other during push, pop and back-swipe

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: fix/opaque-page-transitions (new, from master)
Phase/plan: none. Plan ID 20261201-opaque-page-transitions

GOAL
During a push, pop or back-swipe, each page fully covers the one under it,
with the app gradient as its own background. Nothing from the previous
screen shows through.

EVIDENCE
Founder, iPhone 15, 2026-12-01: "when swiping between screens, the previous
screen's text shows through". Screenshot: a back-swipe from Dream Physique
with Profile's cards drawn through it. P4 report, "Problem 2":
- every route is transparent (theme scaffoldBackgroundColor and
  HxScreenShell);
- the only background is painted once in MaterialApp.builder, outside the
  Navigator;
- during a Cupertino transition both routes are painted.
Reproduction (failing on purpose): branch investigate/account-switch,
test/design_system/page_transition_overlap_test.dart. The overlap pixel
reads (255,0,0), which is the old page.

LOC
- lib/design_system/theme/app_theme.dart:77 scaffoldBackgroundColor transparent; :317-322 CupertinoPageTransitionsBuilder
- lib/design_system/components/hx_screen_shell.dart:172 Scaffold transparent
- lib/app/app.dart:1202-1204 gradient in MaterialApp.builder

HOW
a. Bring the reproduction over and point it at the real theme's
   transitions; it must still fail.
b. Add an HxPageTransitionsBuilder in design_system/theme. It delegates to
   CupertinoPageTransitionsBuilder and paints the gradient under the page
   inside the transition, so the background moves with the page. Register
   it for iOS and Android.
c. Audit routes that bypass the theme (go_router pageBuilder /
   CustomTransitionPage, opaque: false, camera and scanner views). Give
   them the same backing, or say why transparency is intended.
d. Take the gradient from the active theme and palette, not the AppColors
   shim (UI rework Phase 9 is deleting it). Pixel test in light and dark.
e. Device: iPhone back-swipe Profile → Settings → Dream Physique and the
   Nutrition/Training stacks; Android back gesture; ≥60 FPS.

VERIFICATION
- overlap tests pass (control still passes); full flutter test; scoped
  analyze 0; check_structure 63; founder's device swipe check

RULES
- Risk MEDIUM. Founder approval REQUIRED before code. Coordinate with
  docs/ui-rework/ROADMAP.md Phase 9 (AppColors shim). Do ONLY this task.
  Stop after it is merged to master.
- On failure use superpowers:systematic-debugging.

Report at the end: files changed, test output, commit SHA, deviations.
```

---

## P7 — The iPhone really asks for permissions, and onboarding asks for them

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: fix/ios-permissions (new, from master, after P5 is merged)
Phase/plan: none. Plan ID 20261201-permissions-first-run

GOAL
On a fresh iPhone install, onboarding asks for every permission the phone
app uses, each explained and skippable, and each shows the real iOS dialog.
The barcode and buddy QR scanners open the camera. Notifications arrive.
A denial always offers a way to Settings.

EVIDENCE
Founder, iPhone 15, 2026-12-01: "the app never asked for camera (or
others)". "Grant camera permission" opened iOS Settings, which had no Camera
or Notifications row. P4 report, "Problem 3":
- 3A. ios/Podfile defines no permission_handler PERMISSION_* macros, so on
  iOS every Permission.x.request() returns permanentlyDenied without a
  dialog. otool on the installed build: AudioVideo/Event/Notification/
  Speech/Photo strategies all subclass UnknownPermissionStrategy with no
  methods.
- 3B. iOS notification permission is never requested
  (DarwinInitializationSettings request*: false; only Android asks).
- 3C. Onboarding has no permission step (deferred in 587701ad, 2026-11-13).
The P4 report has the full inventory table (where requested, denial
behaviour, Info.plist/Manifest).

FOUNDER DECISION 4 (2026-12-01)
Onboarding asks for every permission the phone app uses (not notifications
only): notifications, camera, microphone and speech (voice food logging),
Health (Apple Health / Health Connect) and calendar. On Android it also
covers the overlay (workout bubble) where it applies. One screen or step per
permission group, each saying what it is for in plain words, with "Allow"
and "Not now". In-context requests stay as the fallback for anything
skipped. The design handoff for the deferred steps is not in the repo:
build from the existing onboarding components (OnboardingScaffold,
onboarding_controls) and hx tokens, and show the founder screenshots before
merging.

LOC
- ios/Podfile:38-41 post_install (add GCC_PREPROCESSOR_DEFINITIONS)
- lib/services/platform/workout_notification_service.dart:181-184, :248-253
- lib/features/onboarding/presentation/views/onboarding_view.dart:22-25 (_Step enum)
- lib/features/nutrition/presentation/views/barcode_scanner_view.dart:67-77
- lib/features/buddy/presentation/buddy_join_scanner_view.dart:53-63
- lib/features/workouts/data/device_calendar_backend.dart:41-57
- lib/features/health/data/health_service.dart:103 requestPermissions
- lib/features/nutrition/data/speech_to_text_service.dart:77
- ios/Runner/Info.plist: usage strings already exist (read only)

HOW
a. Podfile macros: PERMISSION_CAMERA=1, PERMISSION_MICROPHONE=1,
   PERMISSION_SPEECH_RECOGNIZER=1, PERMISSION_EVENTS=1 (calendarWriteOnly),
   PERMISSION_EVENTS_FULL_ACCESS=1, PERMISSION_NOTIFICATIONS=1, plus any
   other the code calls (names verified against permission_handler_apple
   9.4.7 PermissionHandlerEnums.h). pod install
   in the APFS clone. Check: `otool -ov …/Runner.app/Runner` shows
   AudioVideoPermissionStrategy subclassing NSObject, not
   UnknownPermissionStrategy.
b. One permissions service in core/ or services/platform behind an
   interface (fakeable): status and request per group, with iOS
   notifications through permission_handler or
   IOSFlutterLocalNotificationsPlugin.requestPermissions. Remove the silent
   Android request at app start so Android 13+ isn't asked twice.
c. Onboarding permission step(s) before the summary (decision 4). Respect
   reduce-motion. Every path continues: allow, deny, not now.
d. Denials: image_picker camera_access_denied / photo_access_denied → a
   notice with "Open Settings"; the scanners keep their settings CTA.
e. Device test on a fresh install (iPhone 15 + an Android 13+ phone): every
   prompt appears in onboarding; iOS Settings → Herculex shows Camera,
   Microphone, Speech, Calendars, Notifications rows; the barcode scanner
   scans; a rest-timer notification arrives.

VERIFICATION
- widget tests for the step (grant/deny/skip) and the service (fake);
  full flutter test; scoped analyze 0; check_structure 63; the otool check;
  founder's device test

RULES
- Risk HIGH (iOS native config, notifications, onboarding). Founder approval
  REQUIRED before code. No Info.plist edits without separate approval
  (the strings already exist). Do ONLY this task. Stop after it is merged
  to master.
- Apple review: each prompt needs its purpose shown before the system
  dialog; never block onboarding on a "no".
- On failure use superpowers:systematic-debugging.

Report at the end: files changed, test output, otool output, device
screenshots, commit SHA, deviations.
```
