# Technical Debt

Last updated: 2026-12-30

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

## Sage leftovers (Simplified design)

What is left after S9 (2026-12-25). Each was looked at and left for the reason
given.

- **The colour guard accepts any `fixed-colour` reason**, and only
  `SleepRingPainter` has a repaint test. The guard covers all of `lib/` except
  the palettes and `app_theme.dart`; judging reasons by test is not worth it.
- **The slider thumb is white** in both designs (`app_theme.dart`). It sits at
  the end of a coloured track and has a shadow; at zero on a pale track it is
  faint.
- **Button themes name no font**, so button labels use the system font in both
  designs (`app_theme.dart`). Changing it would change Standard.
- **The Supplements "Habit tracking & consistency" heading wraps to three
  lines** beside the range chips, in both designs.
- Standard only, left because Standard must not change: the workout launcher
  overflows a 184 px stack by 3 px; the number cards overflow at text scale
  2.0; the cycle card's title row overflows from text scale 1.15; the workout
  calendar's title is cut at 390 px; the Supplements date header runs off its
  card on a past day.
- **The fasting card ignores the card-shape setting** (its radius is fixed at
  28). The same in Standard; a behaviour choice, not a Sage one.
- **`dashboard_customize_sheet.dart` is 698 lines**, already one of the 63 known
  structure violations.
- **The weekly report's correlation sentence, the step-and-lifting chart and the
  `sleepVsRpeR2` signal keep their own thresholds** and can speak on under two
  weeks of sessions. Changing that changes what the app claims; it needs its own
  task.
- **`sleep_lifting_correlation_chart.dart` title row overflows at text scale
  2.0**, in both designs.
- **Bedtime pattern cards draw "earlier" and "later" as bars of the same
  direction**; only the labels say which. It needs a new chart design.
- **The day-Sage orange is 3.3:1 on a card.** S9 printed the small words it
  found in ink (`context.hxTextOn`) and darkened the fill under white words
  (`context.hxTrainingFill`). The sweep was by search, so a colour passed
  through a variable may still be missed. Other white-on-orange buttons outside
  Gym Buddy and Mini Workouts were not looked for.
- **`AppColors.tertiary` is under 4.5:1 on tinted tiles** (2.8 to 4.3) since S9
  darkened it for cards and the page. Words on a tile should use
  `hx.secondary`.
- **The Mini Workouts card header overflows** by 22 px at 260 px wide (a 320 pt
  phone) and text scale 1.3, and at scale 2.0 by 106, 54 and 21 px at 260, 312
  and 345 px. A long second name can also sit below the visible part of a 184 px
  stack; the card scrolls to it.
- **The Gym Buddy "Lifts comparison" header row may be a few px too wide** on a
  390 pt phone: it has no flexible child.
- **The scanner's `fixed-colour` region wraps the whole `build`** in
  `buddy_join_scanner_view.dart`, so a new literal there would not be caught.
- **The old trend and correlation sentences word links as causes** ("the sleep
  that got you here", "Priority recovery shifts targets positively"). Wording,
  not look; needs the founder's words.

## Auto day/night (S6 D, 2026-12-25)

- **Android home-screen widgets follow Auto only while the app runs.** They are
  sent a fixed light or dark look, so after an evening visit they stay dark
  until the app is next opened, even when the saved mode is System. Following
  the sun there means computing it on the native side; a product call.
- **The clock-driven switch rebuilds and repaints the whole tree**
  (`night_fade.dart`), because widgets that read only the static `AppColors`
  shim do not rebuild on a theme change. It can go when the shim is gone.

## Ink leftovers (2026-12-30)

- **Only Home has been looked at.** Screens that draw their own boxes may show
  white on white or a grey wash in Ink. `HxGlass`, `HxCard` and `hxFlat` add
  the outline; a hand-built `BoxDecoration` does not.
- **The night palette was never on the canvas.** Founder has not judged it.
- **Button labels ignore the design's font in Sage and Standard.** The button
  themes in `app_theme.dart` set a `TextStyle` with no family, so labels fall
  back to the system font. Only Ink names the family (`buttonFamily`).
- **Names still say Sage** where both Simplified designs share the code:
  `_SageNavPill`, `hxSwap`'s `sage` argument, `sage_literal_colours_test.dart`.
- **Older builds read `app_design: ink` as Standard.** The setting follows the
  account, so picking Ink on a new build shows Standard on an old one.

## Frost leftovers (2026-12-30)

- **Only Home, Sleep and Appearance have been looked at.** Boxes that fill
  themselves with `surfaceContainerLowest` are solid, so they can look opaque
  or rimless beside glass cards (`context.hxCardFill` and a `glassBorder` rim
  is the fix).
- **The soft glows and contour lines** inside the canvas cards are not built.
- **The app bar is transparent in Frost.** A screen that extends its body
  behind the bar would show content under the title; not checked.
- **Older builds read `app_design: frost` as Standard**, as with Ink.
