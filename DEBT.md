# Technical Debt

Last updated: 2026-12-21

Known shortcuts, deliberate non-fixes, and cleanup owed. Not blockers — the
app works with these in place — but worth knowing before building on top of
them.

---

## Auth & Security

- **Email verification is deferred to v2.** Supabase Auth currently creates active sessions upon signup without requiring an email confirmation round trip. Email verification workflow is planned for v2.
- **Leaked-password protection (HaveIBeenPwned)** is a Supabase feature gated
  on Pro plans and above. The setting cannot be toggled on the free tier. When
  the project is upgraded to Pro, toggle on in Authentication -> Password Security.
- **External Privacy Policy Web Hosting**: Privacy Policy and Terms of Service documents are finalized in `docs/` for in-app transparency; they must be deployed to the AMS Solutions Studio website (`amssolutions.studio/herculex/privacy`) prior to App Store Connect submission. Note: Tremble project is strictly separate and untouched.

## Sync layer

- **Account switch on a shared device leaves the previous user's local rows
  in place.** The outbox and cursors are cleared on uid change so nothing
  leaks *upward* into the wrong cloud account, but the prior user's rows
  stay in the local Drift database and are visible to whoever signs in next
  on that device. Full per-user isolation (wipe or partition local data on
  switch) is a real change to app startup and the database lifecycle, not
  a quick fix. Documented in `docs/rb02-sync-verification.md` and `docs/DATA_TRUTH_TABLE.md`.
- **The 90-day full-reconcile fallback (`_fullReconcile`) has only run in
  tests, never against the real backend.** Correct by inspection, but
  impractical to test honestly without either waiting out the retention
  window or hand-editing a device's tombstone cursor to fake staleness.
- **Outbox push order can still put an already-pending parent after its
  child**, if that parent gets re-edited while queued (the edit bumps its
  `created_at` past the child's, per the trigger's `ON CONFLICT ... SET
  created_at = excluded.created_at`). Self-heals through the normal retry
  path — the child's FK violation is just a push failure that clears on the
  next cycle — but it's a known soft spot, not a proven-impossible case.

## Housekeeping

- **Two accounts sit in the live project's `auth.users`** from RB-02
  verification: `martin.dumanic@gmail.com` (real account, currently holds a
  throwaway sync-test password — change it before using this account for
  real) and `aleksandar.bojic12@gmail.com` (fully throwaway, safe to delete
  whenever). Neither owns any data — cleanup confirmed 0 rows left behind
  after the verification runs.
- **`.secrets/live_sync.json`** holds both accounts' credentials in plain
  text, gitignored. Fine for a local dev machine; revisit if this ever needs
  to run in CI.
- **`docs/now-bar-native-adapter-contract.md` describes code that no longer
  exists.** It documents a `com.ams.herculex/ongoing_workout_surface`
  MethodChannel and an
  `android/app/src/main/kotlin/com/ams/herculex/nowbar/` package
  (`OngoingWorkoutSurfaceAdapter`, `OngoingWorkoutActionReceiver`,
  `AndroidOngoingWorkoutSurfaceRenderer`, `LiveUpdatesCapability`, ...) in the
  present tense, but that whole package was deleted in `c0cf4f2`. Only the
  Dart-side leftovers survive
  (`lib/features/workouts/domain/ongoing_workout_surface_snapshot.dart` and its
  test), and `.planning/STATE.md` still claims "Phase 8 (Samsung Now Bar)
  confirmed complete". Read the file as a design spec for a future Now Bar
  adapter, never as a description of the current build. Costs real time —
  it was mistaken for live code while planning the Workout Bubble.

## iOS build without the watch app

- Since `58158c00` the Runner target has no "Embed Watch Content" phase and no
  dependency on HerculexWatch, so iPhone builds ship without the watch app
  (`Runner.app/Watch` is missing even though the build prints "Watch companion
  app found"). `docs/apple-watch.md` still says Runner embeds it.

## Sage S4 leftovers (Simplified design)

S4 (2026-12-23) swept sleep, measurements, nutrition, workouts and profile.
Still using Standard colours or hard to read in Sage:

- Literal colours in features S4 did not cover: dashboard 37, health 35,
  buddy 28, fasting 24, programs 20, workout report 18, recovery 3, workout
  scan 2 (scan of 2026-12-23; some are deliberate).
- `AppTheme.fontBody` / `fontDisplay` call sites outside the theme (27 lines)
  keep Manrope / Space Grotesk in Sage.
- `hxInk` on the tinted preset chip in `duration_wheel_sheet.dart` is about
  3.2-3.6:1.
- `domainFasting` text by day (4.44:1) and `domainRecovery` text at night
  (4.24:1) sit just under 4.5.
- `hx_sticky_dismissible.dart` still uses `redAccent` with white.
- `_DurationDialPainter.shouldRepaint` ignores `ring`, `glow`, `knobBorder`.
- The literal guard accepts any `fixed-colour` reason and lists few shared
  `design_system` components; only `SleepRingPainter` has a repaint test.
- Sage `secondary` on the page is 4.02:1 (an S1 palette value).

## Sage S4b leftovers (colour blocks)

Seen while rebuilding the Home cards (2026-12-23). The Standard ones were there
before and were left alone, because Standard must not change:

- Standard: the workout launcher overflows a 184 px stack by 3 px.
- Standard: the number cards overflow at text scale 2.0.
- The fasting card ignores the card-shape setting (its radius is fixed at 28).
- `dashboard_customize_sheet.dart` is 698 lines.

From the final review, Sage only, not fixed:

- The carbs bar is about 2:1 on the food tile.
- "3/3 Done" on the mini workouts card is about 3.7:1 by day.
- `dimTexts` in `test/support/card_harness.dart` measures text against the card,
  not against the chip it sits on.
- The cycle card's title row overflows from text scale 1.15, a few pixels more
  than Standard.

Seen on the founder's phone (2026-12-23), not picked for S5:

- The Calories tile cuts off its target ("1200 / 2200 ...").
- Rows inside Mini Workouts are dark on the tile.
- Labs card text is cut off.

## Sage S5 leftovers (Insights)

- The weekly report's correlation sentence, the step-and-lifting chart and the
  `sleepVsRpeR2` signal keep their own thresholds; they can speak on under two
  weeks of sessions.
- `sleep_lifting_correlation_chart.dart` title row overflows at text scale 2.0,
  in both designs.
- The Home workout calendar's title is cut to "Workout Cale..." at 390 px.
- The cards under "See the numbers" that are not the two correlation cards keep
  their 20 px corners in Sage.
- If the sleep patterns fail to load, every Insights note disappears with them
  (trend badges, "What does this mean?", the lift card), and nothing is logged.
- Bedtime pattern cards draw "earlier" and "later" as bars of the same
  direction; only the labels say which.
- The coach button is close in colour to its tile (1.2 to 1.7:1); the label
  reads, the button's edge is faint.
- The old trend and correlation sentences still word links as causes ("the sleep
  that got you here", "Priority recovery shifts targets positively").
