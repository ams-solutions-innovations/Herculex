# Next-session prompts — 2026-12-01

Session record: `.planning/STATE.md` → "Session update — 2026-12-01".

## Execution order

1. **P1: merge PR #5** once the founder's device test passes. P2 and P3 change
   files that only exist on that branch, so they wait for it.
2. **P3: surface a failed confirmation link.** Any time after P1.
3. **P2: Google sign-in on iOS.** BLOCKED until the founder sends the iOS OAuth
   client ID. Can run before or after P3.

## Founder actions (not prompts)

- Test PR #5 on the iPhone. The build from `6016a692` is installed.
- Supabase → Auth → Apple: enabled, `com.ams.herculex` in Client IDs.
- Supabase → URL Configuration: `io.supabase.herculex://login-callback/` in
  Redirect URLs.
- Google Cloud: create an OAuth client of type iOS for bundle `com.ams.herculex`
  (unblocks P2).
- PR #4 (Martin, `fix/code-review-2026-11-29`): Martin's call to finish and
  merge.

---

## P1 — Merge PR #5 (iOS sign-in, in-app legal, deep-link hardening)

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: fix/ios-sign-in (PR #5, head 6016a692)
Phase/plan: none

GOAL
PR #5 is merged to master, and both working copies are on the merge commit.

EVIDENCE — how this was found
Session 2026-12-01: the founder's screenshots showed Google crashing the app,
Apple failing with SignInWithAppleAuthorizationException, the email link
failing with "the application couldn't be opened", and raw
"AuthException(message: …)" under "Could not save". The iPhone crash reports
(Runner-2026-12-01-0718*.ips) show GIDSignIn signInWithOptions aborting. PR #5
fixes all of these. A security review found a session-fixation path
(fixed in 1cd5e0f4). Full suite on 1cd5e0f4: 4133 passed / 9 skipped. The
signed build of 6016a692 is installed on the founder's iPhone 15.

LOC — where to look
- PR #5: gh pr view 5
- lib/main.dart:78 — detectSessionInUriPredicate: isTrustedAuthCallback
- lib/features/onboarding/presentation/views/onboarding_view.dart:73 — _resolveInitialStage
- lib/features/onboarding/presentation/views/onboarding_view.dart:236 — EmailConfirmationPending notice

WHY
Sign-in on iPhone is broken on master until this lands. P2 and P3 build on it.

HOW
1. Ask the founder for the device-test result unless they already gave it:
   (a) sign up with a new email → "Confirm your email" notice → tap the link
   on the SAME phone → the app opens and moves to the intro; (b) Continue with
   Apple signs in; (c) Continue with Google shows "isn't set up on iPhone yet",
   no crash; (d) Terms and Privacy Policy open in-app and name AMS Solutions,
   razvoj in inovacije d.o.o.
2. If Apple fails with "(unknown)", first check the Supabase Apple provider
   has com.ams.herculex in Client IDs. The entitlement is in the signed app;
   verified with codesign on 2026-12-01.
3. If anything fails, fix it on fix/ios-sign-in (TDD), rebuild in the Mac
   copy, reinstall (see CLAUDE.md Gotchas), and re-test.
4. Merge: gh pr merge 5 --merge. Then add a line to CLAUDE.md Conventions:
   docs/PRIVACY_POLICY.md and docs/TERMS_OF_SERVICE.md ship inside the app
   (pubspec assets, rendered by features/legal); editing them changes the
   app, and test/features/legal expects their "# … for Herculex" headings.
Traps: the confirmation link must be opened on the device that signed up
(PKCE verifier). Don't loosen isTrustedAuthCallback to accept access_token
links: that reopens the session-fixation hole.

VERIFICATION
- ~/flutter-3.44/bin/flutter analyze → 0 errors
- ~/flutter-3.44/bin/flutter test → all pass (expect ≈4133 / 9 skipped)
- git merge-base --is-ancestor 1cd5e0f4 origin/master → exit 0
- Both copies: same `git rev-parse --short HEAD`, clean `git status --short`

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: HIGH (auth, Info.plist, entitlements). Founder approval: GIVEN
  2026-12-01 for the fix; the merge waits only on the device test.
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```

---

## P2 — Turn on Google sign-in for iOS

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new branch from master (after P1)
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

LOC — where to fix (anchors as of 6016a692; re-grep after P1)
- ios/Runner/Info.plist:41 — CFBundleURLTypes, currently only io.supabase.herculex
- lib/core/utils/env.dart:24 — googleIosClientId from GOOGLE_IOS_CLIENT_ID
- lib/features/auth/data/supabase_auth_service.dart:48 — clientId passed to GoogleSignIn
- lib/features/auth/data/supabase_auth_service.dart:139 — the iOS guard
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
   iOS build command. The guard at :139 keys off it.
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
Branch: new branch from master (after P1)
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
supabase_auth_service.dart:82 and listens at auth_repository.dart:21 with no
onError, so the error goes to the global error handler and the user sees
nothing.

LOC — where to fix (anchors as of 6016a692; re-grep after P1)
- lib/features/auth/data/supabase_auth_service.dart:82 — authStateChanges() maps onAuthStateChange
- lib/features/auth/data/auth_repository.dart:21 — _sub = …listen(…) without onError
- lib/features/onboarding/presentation/views/onboarding_view.dart:236 — where the inbox notice is shown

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
