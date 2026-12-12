# Account gate, account data choice, Labs on the dashboard, sleep HR, small fixes

Date: 2026-12-12 · Branch: `fix/account-gate-labs-health` (one commit per item)
Root causes were traced in code on 2026-12-12. Line numbers are as of `c00face4`;
re-check them before you edit.

## What happened on the founder's iPhone (one chain, three symptoms)

The founder signed in with Apple while the phone belonged to a **different, earlier
account**. That set off one chain with three symptoms:

1. `SyncService.claimLocalDatabaseFor` (`lib/data/sync/sync_service.dart:384-404`) sees
   `owner != uid` and **wipes the phone without asking** (`_wipeLocalUserData`: the
   database, photos, and every preference that isn't device-scoped). Result: the
   previous data was gone.
2. The new Apple account then has no profile and no first pull. It sits in
   `restoring` for 8 s (`account_session_coordinator.dart:87`), then becomes `ghost`,
   and `phone_gate.dart:56-62` opens `/app` **instead of onboarding**. Result: no
   questionnaire.
3. The same wipe removed both Apple Health grants (`health_grant_store.dart:11-18`:
   the keys aren't device-scoped, on purpose, so "the next person is asked again")
   and the device-only `NightlyBiometrics` rows. HealthKit never says whether read
   access was granted, so the stored grant is the only signal. After the wipe the
   iPhone treats Health as not connected. Result: no HR on sleep (see item D).

**The data is most likely not lost.** Sign-out pushes the outbox first
(`sign_out_flow.dart:38`), so whatever had synced is still in the **previous
account's** cloud. Signing back in with that account restores it. That sign-in also
wipes the Apple account's (near-empty) phone data, so do it before logging anything
new under Apple. Item B makes this impossible to hit by accident again.

## Order

| # | Item | Risk |
|---|------|------|
| A | Signed out means no access to the app | HIGH (auth) |
| B | Signing in on a phone with someone's data asks: move it, or keep it separate | HIGH (data loss) |
| C | A new account always gets onboarding | HIGH (auth) |
| D | Sleep shows the night's heart rate | MEDIUM |
| E | Labs on the dashboard; Hercul Insights inside Labs and rewritten | MEDIUM |
| F | Decimal comma in profile weight | LOW |
| G | Health gets its own Settings entry | LOW |
| H | Google sign-in on iPhone (configuration) | HIGH (console work, founder) |

A, B and C touch the same gate code. Plan them as one (founder approves the plan
before code), then commit them separately.

---

## A. Signed out means no access to the app

**Cause.** The phone is built local-first.
- `lib/app/router/router.dart:250-273`: the account gate runs only when
  `accountRequiredProvider` (`lib/app/providers.dart:101`) is true, which is web only.
- `lib/app/router/phone_gate.dart:46-49`: `AccountPhase.signedOut` falls through to the
  profile check, so a signed-out phone with a profile opens `/app`.
- After sign-out the person lands on `accountSignIn(signedOut: true)`
  (`sign_out_flow.dart:51`), which offers "Continue without an account"
  (`account_sign_in_view.dart:76`). The welcome page offers it too
  (`onboarding_welcome_page.dart:177`).

**Fix.**
1. In `phoneGateRedirect`, `signedOut` allows only `splash`, `onboarding` (auth stage),
   `accountSignIn`, `signIn` and `resetPassword`. Everything else redirects to
   `AppPaths.accountSignIn(signedOut: true)`. Do this in the phone gate. Don't reuse
   `_webAccountGate`: it also waits for `initialSyncReady`.
2. Remove "Continue without an account" from both pages.
3. Builds without a backend (`Env.hasSupabase == false`: tests, local-only dev) keep
   today's behaviour. No backend means no gate.
4. Sign-out copy (`sign_out_flow.dart:30-35`): drop "Your workouts and meals stay on
   this phone". The data does stay, but it can't be seen until sign-in.
5. App Store 5.1.1(v) (forced login): note it in `RELEASE.md` only. The app is
   personal-first for now.

**Tests.** `test/app/phone_gate_redirect_test.dart`: signed out with a profile goes
to sign-in, and signed out on onboarding stays. Grep `test/` for
`Continue without an account` and `onContinueWithoutAccount`.

---

## B. Signing in on a phone that holds data asks first

**Cause.** `claimLocalDatabaseFor` decides by itself:
- `owner == null`: adopts silently.
- `owner != uid`: wipes silently.

Nobody is asked, and the wipe happens before any UI can run.

**Behaviour wanted.** The phone holds data (a profile, or any syncable row) and the
signing-in account is not its owner. The person picks one of two options:
- **Move my data to this account.** The phone's data becomes the new account's:
  1. Write the owner cursor to the new uid with **no wipe**.
  2. Clear the sync cursors.
  3. Re-enqueue everything with the existing `SyncService.reuploadAllLocalData()`
     (`sync_service.dart:451`).
  4. Keep the health grants and night vitals: same person, same phone.

  The previous account's cloud copy stays where it is. If the new account already has
  cloud data, both sets merge through the normal pull. On a profile conflict the
  phone's profile wins (it is the data the person chose to move).
- **Keep them separate.** Today's behaviour: wipe the phone, then load the new
  account. Copy: "Your previous data stays in your other account. Sign in with it
  again to get it back." After the switch, show a "Reconnect Apple Health" prompt on
  Sleep/Health, because the grants were reset.

**Design.**
1. Split the claim. Add `SyncService.inspectLocalOwnership(uid)`, which returns
   `owned | emptyPhone | needsChoice(previousOwner?)` and writes nothing. Add
   `adoptFor(uid)` (move) and `switchTo(uid)` (wipe) as the two actions.
2. Add an `AccountPhase.choosingData`, emitted by `_bringUp` when the result is
   `needsChoice`. Nothing from the profile is shown in that phase, the same as
   `claiming`. The router parks the person on a new route,
   `AppRoutes.accountDataChoice`.
3. The choice screen has two options with plain copy, plus a "cancel = sign out"
   path. It shows what is on the phone: profile name, and counts of workouts, meals
   and weigh-ins.
4. A phone with no data at all (fresh install) asks nothing.
5. The move path must not push the previous account's still-pending ops under the
   new uid twice. Clear `pending_sync_ops` before re-enqueueing.

**Tests.**
- Coordinator: data plus a different owner emits `choosingData`. The move option keeps
  the rows and re-enqueues them under the new uid. The keep-separate option wipes.
  An empty phone skips the choice.
- Router: `choosingData` blocks `/app`.
- Health grants survive a move and are reset by keep-separate.

---

## C. A new account always gets onboarding

**Cause.** Ghost mode (see the chain above). An account with no profile whose first
pull takes more than 8 s gets `/app`. If the pull fails, it never sees onboarding.

**Fix.**
1. Decide "new account" from the server, not from a timeout. Run one cheap query for
   whether this uid has any synced profile/preference row (or compare `user.createdAt`
   with the first sign-in). If it has none, emit `ready` right away so the router sends
   the person to onboarding. If it has some, keep waiting.
2. Ghost with no profile goes to `/restoring` (Retry, plus "Set up as new" after a
   delay), never `/app`.
3. Log phase transitions with `developer.log` so a device run shows the path.
4. A move (item B) brings a profile with it, so no onboarding is needed there.

**Tests.** A new account goes from `restoring` to `ready` without the pull, then lands
on onboarding. A slow existing account stays on `/restoring`. Ghost never opens `/app`.

---

## D. Sleep shows the night's heart rate

**Is HR transferred?** Yes. Overnight heart rate is read from Apple Health / Health
Connect into `NightlyBiometrics` (`sleepingHrBpm`, `lowestHrBpm`; `tables.dart:1290`;
filled by `health_service/_night_vitals.part.dart`). It is **device-only, never
synced**. Sleep Intelligence and the vitals card use it. The resting-HR slot on the
gauge doesn't show it, for three reasons:

1. **Wrong number.** `sleep_hero_gauge.dart:243` shows `record.restingHr`, which is
   Apple's **daily** `RESTING_HEART_RATE` sample (`sleep_repository.dart:247`). The
   night's own HR is never used there.
2. **Wrong time.** The daily resting HR is read from midnight to now
   (`health_service.dart:237-241`). Apple writes it later in the day, so a morning sync
   finds nothing. An empty read **deletes** the stored value
   (`_applyMetricRead`, `health_service.dart:713-715`). That is why it showed once.
3. **Grants wiped.** The account switch reset the Apple Health grants. On iPhone,
   `hasNightVitalsAccess()` then falls back to a stored `false`
   (`_night_vitals.part.dart:235-238`), and night vitals stop being read until Health
   is reconnected.

**Fix.**
1. The gauge's HR slot shows `lowestHrBpm` ("Lowest HR"), falling back to
   `sleepingHrBpm`, then to Apple's daily RHR. Label it by its source. Read it
   through the night-biometrics store for the same `dateIso`.
2. An `empty` read never deletes a stored `resting_hr`. Only an `available` read
   replaces it.
3. Covered by item B: grants survive a move, and keep-separate prompts a reconnect.
4. Device check: log the raw `RESTING_HEART_RATE` samples (start, end, value) for the
   last 48 h, and the result of `hasNightVitalsAccess()`.

**Tests.** Night vitals present → lowest HR. No vitals → daily RHR. An empty read keeps
the stored value.

---

## E. Labs on the dashboard; Hercul Insights inside Labs, rewritten

**Decided.** Labs is never switched off. Its tile is on the dashboard by default, near
the top, and the tile can be hidden from the customize sheet like any widget. Hercul
Insights is no longer a dashboard widget; it lives inside Labs.

**Cause.**
- `DashboardWidgetType.labs` exists (`dashboard_config.dart:60` → `LabsEntryCard`), but
  it isn't in `DashboardConfig.defaults` (lines 207-231). `decode` appends it hidden at
  the end, so every existing layout has Labs hidden.
- Hercul Insights is its own default-visible widget (line 213).
- The copy is the problem, not the engine. Of 73 rules
  (`assets/data/hercul_rules.json`):
  - 71 open with "Hercul sees…".
  - The median is 30 words, the longest 52.
  - Many give no action. Example: `nutrition-logging-lapsed` says "He is not going to
    draw conclusions from that — and neither should you."

  The card shows 3 of them, so about 90 words that say nothing. Rules also fire on
  thin data (weekly-set rules on a Monday).

**Fix.**
1. Dashboard:
   - Add `labs` to `defaults` (visible, near the top) and drop the `herculInsights`
     widget type. `decode` drops unknown ids.
   - One-time migration (preference flag `dashboard_labs_promoted_v1`): flip a stored
     hidden `labs` to visible once, because nobody chose to hide it. Later hides are
     respected.
2. Labs view: add a Hercul Insights section at the top. The report view becomes a Labs
   sub-route.
3. Rewrite the insights with a hard format, enforced by a test:
   - **Headline = the action**, 8 words or fewer ("Add 30 g protein at dinner").
   - **One detail line = the evidence**, 15 words or fewer, with the number that
     triggered it ("7-day average 118 g, target 150 g").
   - No "Hercul sees", no second-person lectures. The "why" moves to tap-to-expand.
   - A rule with no concrete action is cut. Both tones (`normal`, `honest`) follow the
     same limits.
   - Minimum-data guards: no weekly rule before day 4 of the week, and every signal
     needs N logged days (set per signal).
   - Show at most 3, one per domain (the engine already does this).
4. Process:
   - Build a debug dump of every rule against the founder's real data (signal values,
     matched yes/no).
   - Founder marks each rule keep, fix or kill.
   - Rewrite the JSON copy in the new format.
   - Add `test/features/hercul/rule_copy_format_test.dart`, which fails on length,
     on the "Hercul sees" prefix, or on a missing action field.
   - Schema change in the JSON: `copy.normal` becomes `{headline, detail, why}`.
     Update `HerculRule` parsing and the card/report rendering.

**Tests.** Config: a fresh install shows Labs and no `herculInsights`, and the
migration flips stored-hidden Labs once. Copy-format test over all rules. The Labs view
renders the insights section.

---

## F. Decimal comma in profile weight

**Cause.** `profile_view/_identity.part.dart:621` and `:740` allow only `[0-9.]`. The
Slovenian keyboard types `,`, the formatter drops it, and `92,2` becomes `922`.
`_body.part.dart:297-302` uses a bare `double.tryParse` as well. Onboarding already
does this right (`onboarding_steps.dart:85`, `app.dart:711`).

**Fix.** Add a shared `DecimalInputFormatter` and `parseDecimal()` in `core/utils/`.
Both accept `,` or `.`, allow one separator, and normalise to `.`. Use them in both
profile fields and every `double.tryParse(..Ctrl.text)` in `_body.part.dart`. Then
move the other `[0-9.]` formatters (weight picker, labs dialogs, metric detail) onto
them.

**Tests.** `92,2`, `92.2`, `92,,2`, `,5`. Widget test: typing `92,2` saves 92.2.

---

## G. Health gets its own Settings entry

**Cause.** `data_library_settings_view.dart:73-75` puts `HealthAppsTile` in Data &
Library (subtitle at `settings_view.dart:103`).

**Fix.**
- Add a **Health** tile after Permissions. It opens `AppRoutes.health`, shows only when
  `hasHealthPlatform`, and its subtitle names the connected store.
- Remove the tile from Data & Library, whose subtitle becomes "Sync, import, export,
  libraries".

**Tests.** Health is shown on a phone and hidden on the web. Data & Library no longer
lists it.

---

## H. Google sign-in on iPhone (configuration)

**Cause.** Not code. `GOOGLE_IOS_CLIENT_ID` is never passed (`.vscode/launch.json` has
only the web id), and `ios/Runner/Info.plist` has no reversed-client-id URL scheme.
`supabase_auth_service.dart:235-240` therefore refuses with "isn't set up on iPhone
yet". On Android, a failure means the build's SHA-1 isn't registered (see the code at
line 252).

**Fix.**
1. Founder: create an iOS OAuth client in Google Cloud (the project owning web client
   `345691612929-…`), for the prod bundle id.
2. Founder: add that client id to Supabase → Auth → Google → Authorized Client IDs.
3. Add the reversed id to `CFBundleURLTypes`. Add the `GOOGLE_IOS_CLIENT_ID`
   dart-define to `launch.json` and to the CLAUDE.md iOS build command.
4. Founder: register the debug and release SHA-1 on the Android client.
5. Check `google_sign_in` 6.x iOS setup and Supabase `signInWithIdToken` (iOS nonce) in
   Context7 first.
6. Device test: new and existing account, iPhone and Android.

---

## Verification (every commit)

```bash
~/flutter-3.44/bin/dart analyze lib test tool scripts docs   # 0 errors
~/flutter-3.44/bin/flutter test > /tmp/hx-test.txt 2>&1      # then grep failures
dart run tool/check_structure.dart
git restore outputs/                                         # tests rewrite the labs PNGs
```

Device test on the iPhone for A, B, C, D and H. Build from `~/AMSSolutions/Herculex-ios`
(see CLAUDE.md). If devicectl can't reach the phone, install over the air through a
cloudflared link, and ask first.

**Device test for B, the one that matters.** Start with the phone signed in as account
X, with data. Sign out, then sign in as Y.
- Choose "Move": the data is still there, and Y's cloud gets it.
- Repeat with "Keep separate": the phone is empty and goes to onboarding (C). Signing
  back in as X restores X's data.
