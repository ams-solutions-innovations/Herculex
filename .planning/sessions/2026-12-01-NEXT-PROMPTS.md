# Next-session prompts — 2026-12-01

Session record: `.planning/STATE.md` → "Session update — 2026-12-01".

## Execution order

1. ~~P1: merge PR #5~~. Done on 2026-12-01 as `1ed31537`.
2. **P3: show a notice when a confirmation link fails.** Ready now.
3. **P2: Google sign-in on iOS.** BLOCKED until the founder sends the iOS
   OAuth client ID. It can run before or after P3; both touch
   `supabase_auth_service.dart`, so don't run them in parallel.
4. **P4: investigate account switch, transitions, permissions.** Ready now.
   Investigation only (report + fix plans), so it can run alongside P3.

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
