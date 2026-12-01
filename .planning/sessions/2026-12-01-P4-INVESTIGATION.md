# P4 investigation — account switch, screen overlap, permissions

2026-12-01, branch `investigate/account-switch` (from master `e8efbcea`).
Founder's iPhone 15 report on build `82ecfd76`. Investigation only: no
production code changed. All three fixes need founder approval.

| # | Problem | Root cause, in one line | Severity |
|---|---|---|---|
| 1 | New account B opens with A's profile, skips onboarding | A uid change wipes drift but not SharedPreferences. The bridge then **uploads A's synced prefs into B's cloud** | **CRITICAL**: PII crosses accounts (reproduced) |
| 2 | Old screen's text shows through during a swipe | Every route is transparent. The only background is painted once, outside the Navigator | HIGH (looks broken), reproduced |
| 3 | App never asks for camera (or anything) | iOS: permission_handler compiled with **no permissions enabled**. iOS notifications are never requested. No onboarding permission step was ever built | HIGH: the scanners are dead on iPhone (binary-verified) |

---

## Problem 1 — account switch

### (a) What happens when B signs in after A signed out

1. Sign-out (`sign_out_flow.dart`) ends the session. The session listeners
   then stop sync (`providers.dart:63-79`) and detach the preferences bridge
   (`synced_preferences.dart:101-108`). Drift **and** SharedPreferences keep A's data (founder decision,
   2026-12-01). The drift owner cursor still says A.
2. B's session arrives. Two things react to it at the same time:
   - `AccountSignInView._leave` → `context.go(AppRoutes.app)`
     (`lib/features/auth/presentation/account_sign_in_view.dart:42`).
     The router's only phone gate is "a local profile exists"
     (`lib/app/router/router.dart:250-262`). A's `herculex.profile` is still
     in SharedPreferences, so B goes **straight into the app, as A**.
   - `syncServiceProvider` → `SyncService.start(B)`
     (`lib/data/sync/sync_service.dart:247`).
3. `start` → `_claimLocalDatabaseFor(B)` (`sync_service.dart:264`, `:353`).
   The owner is A, not B, so it runs `wipeAllLocalUserData`
   (`sync_service.dart:364`, `lib/data/local/local_data_wipe.dart:28`).
   That clears every drift user table, including the `user_preferences`
   mirror (`local_data_wipe.dart:250`), plus photos, the outbox and cursors.
   **It never touches SharedPreferences.** The comment at `:248-249` says
   "the preferences themselves are cleared separately". That is only true
   for Clear All Data and account deletion
   (`lib/features/auth/data/account_deletion_service.dart:55-66`), not for an
   account switch.
4. `start` pushes (outbox is empty) and pulls B's tables
   (`sync_service.dart:302-303`). A new B has no rows, so the first pull
   completes and `initialPullDone` becomes true.
5. `syncedPreferencesBridgeProvider` reacts to `initialPullDone` with
   `bridge.seedMissing()` (`lib/app/synced_preferences.dart:110-113`).
   `seedMissing` uploads **every registered key that has a local value but
   no row** (`lib/data/sync/preferences/synced_preferences_bridge.dart:79-90`).
   Every row is missing, because step 3 deleted them all. Every local value
   is A's. Each one is written with B's `sync_uuid` and pushed to B's cloud
   account on the next push.

**Reproduced:** `test/sync/account_switch_preferences_test.dart`. It runs the
real `SyncService`, `SyncingSharedPreferences` and `SyncedPreferencesBridge`
with the production key registry (`SyncedPreferenceKeys.isSynced`); only the
network is faked (`FakeSyncBackendService`).

```
account switch: a NEW account B after A signs out
  A's synced profile is not uploaded into B's cloud account [E]
  Expected: empty
    Actual: [
              'herculex.profile = {"name":"Account A","weightKg":95,"heightCm":168}',
              'goals_goal_weight_kg = 85'
            ]
  B's cloud received A's synced preferences

  A's profile does not remain the local profile once B signs in [E]
  Expected: null
    Actual: '{"name":"Account A","weightKg":95,"heightCm":168}'
  B is shown A's profile and skips onboarding
```

The third test (characterisation, passes) covers an **existing** account B
whose cloud already has a profile. B's profile replaces A's locally after
the first pull. But any synced key B never set is still A's value, and it is
still seeded into B's account. Same leak, narrower.

What leaks into B's cloud is every key in `SyncedPreferenceKeys`
(`lib/app/synced_preferences.dart:26-46`): the profile (name, age, height,
weight, sex, body fat, goals), the `goals_*`, `diet_*` (including the diet
plan history), `min_targets_*` and `meal_*` keys, supplements config, the
supplement checklist (`supplements_taken_*`), units, colour theme, and the
rest-timer and hint settings.

**The founder's own test on 2026-12-01 almost certainly did this.** The new
Gmail account now holds the original account's profile in Supabase
`user_preferences`. (Inference from the code path plus the reproduction. The
Supabase rows were not inspected: no prod DB access in this task.)

### (b) What survives the uid-change wipe

The wipe covers drift and photo folders only. **All of SharedPreferences
survives.** Beyond the synced keys above, that includes, still visible to B
on this phone:

- **Health/Article 9:** Labs reports (`herculex_labs_v1_*`,
  `features/labs/data/labs_repository.dart`), the Dream Physique summary and
  nutrition preference (`herculex.dream_physique_*`), the physique consent
  and blur settings.
- **Social:** buddies' profiles, PR feed, invite code, custom lifts
  (`herculex.buddies.*`).
- **Gamification:** the XP ledger and level band (`gamification_*`).
- **Integrations:** calendar ids and Google calendar account
  (`herculex_calendar_*`), the STT locale.
- **Device and UI:** dashboard layout and cards, notification settings,
  widget appearance, `theme_mode`, workout bubble, keep-awake, blocks view.
- **Queues:** pending fasting, supplement, workout and weekly-report actions,
  the Wear set-sync states, the pending AI scan context. These can act on
  ids that no longer exist after the wipe.

None of these are uploaded (they aren't synced keys), but B sees them.

### (c) What should decide onboarding vs straight into the app

The device already records who owns the local data (the `sync_cursors`
owner key). Proposal:

| Sign-in | Local data | Decision |
|---|---|---|
| Same uid as owner | kept | straight in (founder decision: nothing lost) |
| No owner yet (guest/offline data) | adopted by the account | straight in (today's behaviour; see Q3) |
| **Different uid**, account has a cloud profile | **all user data wiped**, then the account's data pulled | wait for the first pull, then straight in as **B** |
| **Different uid**, no cloud profile (new account) | **all user data wiped** | **onboarding** |

The router already redirects to onboarding whenever the profile is null
(`router.dart:261`). Once the switch clears the profile and makes navigation
wait for the claim and first pull, the routing follows on its own. The web
gate's `AppRoutes.restoring` screen already covers "waiting for the first
pull".

### Plan

```
Plan ID: 20261201-account-switch-isolation
Risk Level: CRITICAL (PII crosses accounts; touches sync, auth routing, prod data cleanup)
Founder Approval Required: YES
Branch: fix/account-switch-isolation

1. OBJECTIVE — Signing in as a different account than the one owning the
   phone's data never uploads, shows or keeps the previous account's data:
   a new account gets onboarding, an existing one gets its own profile.

2. SCOPE — sync_service.dart (claim), local_data_wipe.dart and
   account_deletion_service.dart (one shared "wipe the person" routine
   covering SharedPreferences), synced_preferences.dart and
   synced_preferences_bridge.dart (seed guard), providers.dart (ordering),
   account_sign_in_view.dart and router.dart (wait for the claim and first
   pull). Does NOT change: sign-out keeps data (founder decision);
   same-account sign-in; guest-data adoption (pending Q3); the Supabase
   schema.

3. STEPS
   a. Tests first: keep the two failing reproductions. Add a router/widget
      test (A signs out → new B → onboarding; existing B → B's profile,
      never A's). Verify: they fail for the stated reason.
   b. One wipe routine used by switch, Clear All Data and deletion: drift +
      photos + SharedPreferences, except a short allowlist of device-scoped
      keys (the auth session cache `herculex.auth_session`, `theme_mode`,
      widget appearance). Clear LocalProfileRepository's stream. Verify:
      a unit test lists the surviving keys exactly.
   c. Ordering: the claim (and wipe) runs to completion before the bridge
      attaches and before anything can seed. Move it ahead of
      `bridge.attach` and `SyncService.start` in one session coordinator.
      `seedMissing` refuses to seed on the first pull after an owner
      change. Verify: reproduction 1 passes, and stays passing if the
      provider order is swapped.
   d. Navigation: after a sign-in that changed the owner, show the
      restoring screen until the first pull finishes (bounded timeout and
      offline message), then let the router decide by profile presence.
      Verify: reproduction 2 and the new router test pass.
   e. Remediation and device test: list `user_preferences` rows written by
      this bug (at least the founder's 2026-12-01 test account) and delete
      them with founder approval. Then on the iPhone: A → sign out → new
      B → onboarding; sign out → A → A's data intact.

4. RISKS & TRADEOFFS — Wiping the auth cache would sign B straight out (the
   allowlist and a test cover it). A's unsynced changes are lost on a switch;
   the sign-out flow already pushes once and warns. Offline sign-in to an
   existing account cannot pull: it needs a clear "connect to finish
   signing in" state, not onboarding, which would later fight the cloud
   profile. The allowlist must be maintained by whoever adds a device-level
   key (a test enumerating keys helps). Assumption: guest data adoption
   stays (Q3).

5. VERIFICATION — new + existing sync tests (test/sync/,
   test/data/sync/), full `flutter test`, scoped `dart analyze` 0 errors,
   check_structure at baseline, security-reviewer agent, iPhone device test
   above, and a Supabase query showing no `user_preferences` row under B
   that came from A.
```

---

## Problem 2 — the previous screen shows through during a swipe

### Root cause

- The theme makes every Scaffold transparent:
  `scaffoldBackgroundColor: Colors.transparent`
  (`lib/design_system/theme/app_theme.dart:77`). `HxScreenShell` repeats
  it explicitly (`lib/design_system/components/hx_screen_shell.dart:172`;
  about 70 files in `lib/` use the shell).
- The only background, the gradient, is painted **once, outside the
  Navigator**, in `MaterialApp.builder` (`lib/app/app.dart:1202-1204`).
- Pages use `CupertinoPageTransitionsBuilder` on iOS and Android
  (`app_theme.dart:317-322`). While a push, pop or back-swipe runs, both
  routes are painted: the new one slides over the old one, and the old one
  slides by a third. With no background of their own, wherever they
  overlap the old page's text and cards are visible through the new page.
  Once the transition settles, the opaque route stops the old page from
  painting, which is why only the swipe looks wrong.

The founder's 21:50 screenshot is exactly this frame: a back-swipe from
Dream Physique, with the Profile page's "Save Profile", macro cards and
"App Appearance" drawn through it.

**Not a cause:** `OnboardingSlideSwitcher`
(`lib/features/onboarding/presentation/widgets/onboarding_slide_switcher.dart:46-54`).
Its incoming and outgoing pages move in lockstep, edge to edge, and never
overlap.

**Reproduced:** `test/design_system/page_transition_overlap_test.dart`.
Same structure as the app (gradient in `builder`, the real `AppTheme`, a real
`HxScreenShell` pushed with `MaterialPageRoute`). The old page is painted
solid red, and the test samples the composited pixel where both pages
overlap.

```
mid push: the old page does not show through the new one [E]
  Expected: false   Actual: <true>
  old page visible through the incoming page, pixel (255, 0, 0)
mid back-swipe: the old page does not show through the top one [E]
  previous page visible through the swiped page, pixel (255, 0, 0)
settled: the old page is no longer painted (control)   ✓
```

`(255, 0, 0)` means the new page contributes nothing at that point: it is
fully see-through.

### Plan

```
Plan ID: 20261201-opaque-page-transitions
Risk Level: MEDIUM (design-system/theme change touching every pushed screen)
Founder Approval Required: YES (per P4 rules)
Branch: fix/opaque-page-transitions

1. OBJECTIVE — During push, pop and back-swipe, each page fully covers the
   one under it, with the app gradient as its own background.

2. SCOPE — design_system/theme/app_theme.dart (page transitions), a new
   transitions builder in design_system/theme/, app.dart builder (keeps the
   gradient for overlays only if still needed). Not changing: the
   Cupertino motion, HxScreenShell's layout, dialogs and sheets (not page
   routes), the onboarding slide switcher.

3. STEPS
   a. Point the reproduction at the real theme's transitions (no
      hand-rolled route). Verify: both overlap tests still fail.
   b. Add `HxPageTransitionsBuilder`: it delegates to
      CupertinoPageTransitionsBuilder but paints the app gradient under the
      page child (`DecoratedBox` inside the transition, so it moves with
      the page). Register it for iOS and Android. Verify: the overlap tests
      pass and the control still passes.
   c. Audit routes that bypass the theme: go_router `CustomTransitionPage`
      / `pageBuilder`, full-screen camera and scanner views, routes with
      `opaque: false`. Give them the same backing or confirm transparency
      is intended. Verify: grep list in the PR.
   d. Light theme and colour themes: the gradient comes from the active
      palette (the AppColors shim is being retired in UI Phase 9; take it
      from the theme). Verify: pixel test in both brightnesses.
   e. Device: iPhone back-swipe on Profile→Settings→Dream Physique and on
      the Nutrition and Training stacks; Android back gesture. Check
      ≥60 FPS (one extra gradient layer per moving page).

4. RISKS & TRADEOFFS — The gradient now moves with the page instead of
   staying put. That is normal iOS behaviour, and the founder should see it
   on the phone. Screens that relied on seeing what was underneath
   (rare; step c finds them). It coordinates with UI rework Phase 9, which
   owns the AppColors shim.

5. VERIFICATION — page_transition_overlap_test passes; full flutter test;
   scoped analyze 0; check_structure baseline; device swipe check by the
   founder.
```

---

## Problem 3 — the app never asks for permissions

### Root causes (three, independent)

**3A. On iOS, permission_handler is built with every permission switched
off.** permission_handler_apple (9.4.7) compiles each permission out unless
the Podfile defines its `PERMISSION_*=1` macro. They all default to 0
(`PermissionHandlerEnums.h:32-33` for the camera). `ios/Podfile:38-41`
defines none. A compiled-out permission's `request()` returns
`permanentlyDenied` **without ever showing the iOS dialog**
(`UnknownPermissionStrategy.m:19-20`).

- Binary evidence: in the build that is on the phone
  (`~/AMSSolutions/Herculex-ios/build/ios/iphoneos/Runner.app/Runner`,
  `5f20f3e2`), `otool -ov` shows `AudioVideoPermissionStrategy`,
  `EventPermissionStrategy`, `NotificationPermissionStrategy`,
  `SpeechPermissionStrategy` and `PhotoPermissionStrategy` all subclass
  `UnknownPermissionStrategy` with `baseMethods 0x0`.
- What the founder saw: the barcode scanner's "Grant camera permission"
  (`lib/features/nutrition/presentation/views/barcode_scanner_view.dart:67-77`)
  got `permanentlyDenied` and called `openAppSettings()`. The screenshots
  show iOS Settings opened from Herculex ("◀ Herculex") with **no Camera
  row**. iOS adds that row only after an app has really requested access.
  So **the barcode scanner and the buddy QR scanner
  (`buddy_join_scanner_view.dart:53-63`) can never work on iPhone.**
  Android is unaffected (no macros there).

**3B. On iOS, notification permission is never requested.**
`DarwinInitializationSettings` sets all three `request*Permission: false`
(`lib/services/platform/workout_notification_service.dart:181-184`). Only
Android's `requestNotificationsPermission()` is called (`:248-253`), and
nothing else asks on iOS (grep: no `IOSFlutterLocalNotificationsPlugin`
and no `Permission.notification`). The screenshot's Settings page has no
Notifications row either. Rest-timer, fasting, supplement and workout
notifications are silently never shown on iPhone.

**3C. No onboarding permission step exists.** `587701ad` (2026-11-13)
rebuilt onboarding from a Claude Design handoff and deferred "strength,
avatar, look, cycle, health and notification steps"
(`lib/features/onboarding/presentation/views/onboarding_view.dart:22-25`).
That handoff is **not in the repo or in the artifacts list**, so its
permission and health screens can't be built from what's here.

### Inventory

| Permission | Requested where / when | iOS today | If denied | Info.plist | AndroidManifest |
|---|---|---|---|---|---|
| Camera (barcode) | `barcode_scanner_view.dart:67`, on "Grant" | **never prompts**: permanentlyDenied → Settings, no Camera row (3A) | settings CTA | NSCameraUsageDescription ✓ | CAMERA ✓ |
| Camera (buddy QR) | `buddy_join_scanner_view.dart:53` | **never prompts** (3A) | settings CTA | ✓ | ✓ |
| Camera (photos via image_picker: Dream Physique, check-in, progress, food/label AI, body fat AI, exercise AI scan, workout finish photo, custom food) | on tapping Camera | works (image_picker asks iOS itself) | no code handles `camera_access_denied`; outcome unverified | ✓ | ✓ |
| Photo library (image_picker gallery) | on tapping gallery | no permission needed (PHPicker) | — | none (not needed for PHPicker) | — |
| Microphone + speech (Rambler voice) | `speech_to_text_service.dart:77-80`, first use | works (plugin asks itself) | `onError` → message | NSMicrophone ✓, NSSpeechRecognition ✓ | RECORD_AUDIO ✓ |
| Health (HealthKit / Health Connect) | `health_integrations_view.dart:907`, `health_platform_detail_view.dart:729`, on connect | works (health plugin) | read states show unavailable | NSHealthShare/Update ✓ | health.* ✓ |
| Calendar | `device_calendar_backend.dart:41-57`, on enabling sync | works via device_calendar's own request; the permission_handler fallback (`:49-53`) is dead on iOS (3A) | returns false | NSCalendars* ✓ | READ/WRITE_CALENDAR ✓ |
| Notifications | Android: plugin init at app start (`app.dart:159` → `workout_notification_service.dart:248`) | **never requested** (3B) | silently none | (none needed) | POST_NOTIFICATIONS ✓ |
| Exact alarms | Android manifest only | — | — | — | SCHEDULE/USE_EXACT_ALARM ✓ |
| Overlay (workout bubble) | Settings → Permissions, `permissions_settings_view.dart:40` | Android only | bubble off | — | SYSTEM_ALERT_WINDOW ✓ |
| Media controls | Settings → Permissions (notification-listener screen) | Android only | no music controls | — | — |
| Bluetooth | declared only (Wear) | — | — | — | BLUETOOTH* ✓ |

### Plan

```
Plan ID: 20261201-permissions-first-run
Risk Level: HIGH (iOS native build config, notifications, onboarding flow)
Founder Approval Required: YES
Branch: fix/ios-permissions

1. OBJECTIVE — On a fresh iPhone install, the app asks for notifications
   (and anything else the founder picks) during onboarding. Camera, health
   and calendar are asked for in context with a real iOS dialog. A denial
   always shows a way forward.

2. SCOPE — ios/Podfile (post_install macros), workout_notification_service.dart
   (iOS request), onboarding (a new permissions step: views/ + widgets/),
   scanner and image_picker denial handling. NOT changed: Info.plist
   (the usage strings are already there; editing them needs separate
   approval), the Android manifest, the health plugin flow.

3. STEPS
   a. Podfile: add `GCC_PREPROCESSOR_DEFINITIONS` with
      `PERMISSION_CAMERA=1`, `PERMISSION_EVENTS_FULL_ACCESS=1`,
      `PERMISSION_NOTIFICATIONS=1` (plus any others the code calls). Verify:
      `otool -ov Runner | …` shows AudioVideoPermissionStrategy subclassing
      NSObject, and on the phone "Grant camera permission" shows the iOS
      dialog.
   b. iOS notifications: request through
      `IOSFlutterLocalNotificationsPlugin.requestPermissions` (or
      permission_handler once 3a is in) at the moment chosen in Q4, not
      silently at launch. Verify: unit test on a fake plugin; Settings shows
      a Notifications row.
   c. Onboarding permissions step before the summary: one screen that
      explains notifications (and optionally health and camera), with a
      Skip on each, built from the design handoff. Verify: widget tests
      (grant, deny and skip all continue; reduce-motion respected).
   d. Denials: image_picker `camera_access_denied` and `photo_access_denied`
      become a notice with "Open Settings". The scanners keep their
      settings CTA. Verify: widget tests with a throwing picker.
   e. Device test, fresh install on the iPhone 15 and an Android 13+
      phone: onboarding prompts, the barcode scanner opens the camera, the
      buddy QR scanner works, a notification fires.

4. RISKS & TRADEOFFS — Apple review rejects asking for everything up front
   without context, so keep camera just-in-time. Podfile changes need a clean
   `pod install`, which can't be done on the exFAT SSD (build from the APFS
   clone). Asking for notifications in onboarding on Android 13+ would ask
   twice unless the app-start request (`:248`) moves too.

5. VERIFICATION — otool check (scriptable in CI later), full flutter test,
   scoped analyze 0, check_structure baseline, device test 3e by the
   founder.
```

---

## Open questions for the founder

1. **Account switch: wipe on a different account?** The plan removes A's
   local data from the phone when B signs in. It stays safe in A's cloud
   if synced; the sign-out flow already pushes and warns about unsynced
   changes. The alternative, separate per-account local stores, is far
   larger. OK to wipe?
2. **Production cleanup.** The new account you created on 2026-12-01 very
   likely holds your original account's profile and goals in Supabase
   `user_preferences`. Delete that test account, or delete only those rows?
   Either needs your approval; this task made no Supabase changes.
3. **Guest data.** Data created while never signed in is adopted by
   whichever account signs in first. Keep that?
4. **Permissions at onboarding.** Which ones: notifications only (the
   recommendation; camera and health in context), or also health? And
   where is the Claude Design handoff for the deferred steps (strength,
   avatar, look, cycle, health, notifications)?
5. **Offline sign-in into an existing account** after a switch: wait on a
   "connect to finish" screen (recommended), or let the person in empty?

## Reproduction tests (this branch)

- `test/sync/account_switch_preferences_test.dart`: 2 failing (problem 1),
  1 passing characterisation.
- `test/design_system/page_transition_overlap_test.dart`: 2 failing
  (problem 2), 1 passing control.

These are meant to fail until the fixes land, so this branch must not be
merged as is. Each fix branch takes over its tests.
