# Herculex Context

Last updated: 2026-12-30

## Simplified · Frost — 2026-12-30

A third Simplified style is on `master` and GitHub (`43544463`): glass cards on
a teal ground, with Sage's layouts and no drawings. The sleep rating faces in
Sage, Ink and Frost are now soft tints. **On the iPhone and watch since 30 Dec,
not checked there yet.**
Only the Lab style is left. Pulling needs a full rebuild (new bundled font).

## Simplified · Ink — 2026-12-30

A second Simplified style is on `master` and GitHub (`0aa602aa`): white paper,
black ink, outlined cards, with Sage's layouts and no drawings. It is on the
founder's iPhone since 30 Dec; only Home has been looked at, in rendered images.
The founder wants the other canvas styles too (see above).
Martin's phone runs a build from before 25 Dec; he needs to pull and reinstall.

## Simplified S7 phone check — 2026-12-25

S7 was installed on the iPhone and the founder's seven findings are fixed and on
`master` (`fb547d2c`); the founder confirmed the check. Suite 6,946 passed, 9
skipped. Next: S8, which is S6 parts D (automatic night) and E.

## Simplified S6 and S7 — 2026-12-24

Both are on `master`. S6 parts A to C (workout and fasting fixes, paste a
workout, motion, drawings) and S7 (every screen reads as Sage, `bc6abf5e`).
S7: full suite 6,914 passed, 9 skipped. **No build of S7 has been on a phone.**
Open: S6 D (automatic night) and E, and the phone checks.

At the time the iOS build carried no Apple Watch app (`58158c00`); it has been
back since `5276b568` (2026-12-28).

## Simplified S4b and S5 — 2026-12-23

Merged to `master` (`ea86f7d7`) and installed on the iPhone 15. **Not pushed to
GitHub**, so it exists only in the internal clone and the SSD repo.

- **S4b (colour blocks):** stronger day and night Sage palette with tinted area
  tiles; every Home card rebuilt in Sage.
- **S5 (phone-check fixes and Insights):** night drawings readable, Sleep on
  tiles and plates, a new Insights page (wins, Patterns, trend cards, "What does
  this mean?"). Sage claims nothing on under 2 weeks of data, and links need
  about 6 weeks without a long gap.

Verified on `master`: full suite 6,708 passed, 9 skipped. Founder's phone check
is pending. Next: S6 (motion and night), only when the founder asks.

At the time the iOS build carried no Apple Watch app (`58158c00`); it has been
back since `5276b568` (2026-12-28).

Details and limits: the "as built" sections of
[the Sage plan](docs/simplified-sage-plan-2026-12-20.md) and DEBT.md
"Sage S4b leftovers" / "Sage S5 leftovers".

## Current snapshot — 2026-12-23

Waves 1 v2 (`aa5fdd77`), 2 (`ed99eec9`), 2C (`0f886f45`) and 3.0 (`163694ec`)
are merged to `master` and pushed:
- **Wave 1 v2**: watch outbox main-thread fix, save logged workout as template,
  template editor Add Exercise pills & supersets, calmer report effort rating,
  fasting meal-during-fast correction, sticky workout history month headers,
  collapsible profile body stats, summary chip wrapping.
- **Wave 2**: draggable glass-lens navbar, real bottom-edge sheet/tab scroll,
  nutrition Overview scale & honest percentages, sleep alcohol tag/coach line,
  sleep week strip & month heat-map calendar, barcode fallback to Open Food
  Facts / USDA + Create this food, editable weigh-in day/time.
- **Wave 2C**: Settings → Workouts preferences, review Apple Health summaries
  replaced by Hevy import, multi-photo (up to 3) food AI analysis.
- **Wave 3.0**: workouts from screenshots.

### 2026-12-23 polish & catalog batch (committed on `master`)

- **Exercise catalog & artwork**: expanded `exercises.json`, `movements.json`,
  and `exercise_programming_metadata.json` (`+2,491 / -81`), added 11 `.webp`
  exercise images and manifest entries, and fixed
  `tool/generate_exercise_artwork.ps1` (skip shipped `.webp`) and
  `tool/import_exercise_artwork.py` (manifest path under `presentation/widgets`).
- **Workouts & calisthenics**: added `exercise_style_chooser_sheet.dart`,
  split `calisthenics_progression/paths.part.dart` and
  `templates_repository/session_export.part.dart`, updated equipment variants
  and picker sheets, workout target resolution/preparation/repository, exercise
  progress/history months/detail chrome/overview tab, active exercise card,
  `workouts_view.dart`, dynamic workout views, and tests
  (`equipment_pills_and_catalog_test.dart` and expanded suites).
- **Nutrition**: updated `recipe_builder_view.dart`, `log_entry_sheet.dart`,
  `nutrition_repository.dart`, plus `log_entry_recipe_menu_test.dart` and
  `recipe_builder_flow_test.dart`.
- **Onboarding, profile & chrome**: updates to onboarding welcome/email/summary
  pages, `profile_view/_body.part.dart`, `hx_nav_bar.dart`,
  `data_library_settings_view.dart`, and `buddy_choreography_sender.dart`.

Test/build verification was not run in this sync-only session.

## Simplified S2, S3, S4 — 2026-12-21 to 2026-12-23

- **S2 (drawing kit):** the Sage illustration set and drawing widgets.
- **S3 (Home makeover):** the Sage dashboard: today card with one plain
  sentence, four tiles, shorter default layout for a new Sage user. Saved
  layouts are not touched.
- **S4 (loved screens):** Sage colours on sleep, measurements, nutrition,
  workouts and profile; sleep stage colours from the palette; no blur on the
  dial sheets and workout banner. Standard is unchanged.

Details and limits: the "as built" sections of
[the Sage plan](docs/simplified-sage-plan-2026-12-20.md). What is left:
DEBT.md "Sage S4 leftovers".

## Simplified S1 (Sage foundation) — 2026-12-21

Settings → Appearance → Design offers Standard and Simplified · Sage. Sage
reskins the whole app (day and night palettes behind `HxColors.of`, Outfit and
Inter, flat paper cards instead of glass, a dark nav pill naming the current
page, "Home" for Dashboard) with no layout change. Standard is unchanged.
`app_design` is a synced key; `theme_mode` stays per device. Plan:
[S1 plan](docs/superpowers/plans/2026-12-20-simplified-s1-foundation.md);
S1 "as built" notes are in [the Sage plan](docs/simplified-sage-plan-2026-12-20.md).
Screens with hard-coded colours that clash with cream are listed in DEBT.md
under "Sage S4 leftovers". S2 (drawing kit) and S3 (Home makeover) followed and are
merged; see the "as built" notes there.

## Wave 1 feedback batch — 2026-12-20

Items 1.1–1.7 of the [feedback plan](docs/superpowers/plans/2026-12-20-todoist-feedback-batch.md)
are merged to master and pushed (`ae197a09`). Item 1.8 was already in
`0877e451`. They add fasting time corrections, editable sleep answers, a
dated Today shortcut, sleep transitions and the ring intro. The ring replays
on tab re-entry, on every night switch (swipe, Today, history) and on the
18:00 Tonight slide, but not when a sliver remounts the same card
(`_introPlayedFor` in `sleep_tracking_view.dart`). They also center
weigh-in photo actions and restyle the workout finish and discard dialogs.

Verified on Flutter 3.44.9 from an APFS clone: sleep suite 835 passed;
scoped analysis 0 errors, 2 warnings, 168 infos, none in changed files. The
full suite last passed (5,912, 9 skipped) before the ring replay fix.
The master iOS release build passed the define check and is installed on
the iPhone 15. On-device interaction is unverified; the numbered list is in
the Todoist task "Check on the phone: Wave 1 (1.1–1.7)".

## What Herculex is

A local-first Flutter workout + nutrition tracker (MyFitnessPal + Hevy +
cycle/recovery intelligence), with an optional Supabase cloud sync layer.
Phone (Flutter/Dart) + a native Wear OS companion app.

## Current State: App Store Compliance & Anti-Spam Hardening

All original release blockers (RB-01 through RB-05) are closed and verified. Current engineering focus is App Store submission readiness, GDPR compliance, and abuse prevention:

1. **Authentication Security & Character Minimization**:
   - `lib/core/auth_validator.dart`: `AuthValidator` enforces strict input whitelisting (RFC 5322 regex for email, 2–30 chars for usernames with alphanumeric regex, 8–72 chars for passwords to prevent hashing CPU DoS).
   - `AuthRateLimiter`: Sliding-window client lockout (30s+ cooldown after 5 consecutive failures) and `_authBusy` in-flight debounce to prevent brute-forcing, spamming, and double-tap race conditions.
   - Cloud defense: Supabase rate limits + Cloudflare DDoS/bot shield + Turnstile support + Postgres Row Level Security (RLS).
   - Email verification is deferred to v2 per product roadmap.

2. **Legal, Privacy & GDPR Article 9 Architecture**:
   - `docs/DATA_TRUTH_TABLE.md`: Exhaustive audit of all 36+ SQLite/Drift tables, local-only vs. remote sync boundaries, retention windows, and GDPR classification.
   - `docs/PRIVACY_POLICY.md`: Full GDPR/App Store Guideline 5.1.1 compliant privacy policy.
   - `docs/TERMS_OF_SERVICE.md`: Terms of Service including health, fitness, and medical liability disclaimers.
   - `docs/GDPR_ARTICLE_9_COMPLIANCE.md`: Compliance memo detailing why Herculex is protected under GDPR Article 9 (pseudonymization by design, local-only boundaries for raw motion traces and media, strict RLS).
   - **Strict Project Separation**: Herculex privacy and legal documentation is standalone; Tremble is completely untouched. Privacy policy will be hosted under `amssolutions.studio/herculex/privacy`.

3. **Cloud Sync (RB-02) & Gemini Edge Function (RB-01)**:
   - `SyncService` (`lib/data/sync/sync_service.dart`) handles push/pull/tombstones/quarantine/retry across all tables.
   - Gemini food analysis runs securely via Supabase Edge Function `supabase/functions/gemini-analyze` (no client-side API keys).

## Working agreement for this project

- **"Now" bar vs. backlog**: The app is submission-ready. Treat something as a blocker only if it stops current functionality or violates App Store guidelines. Longer-term/deferred items belong in `TASKS.md`'s Later section or `DEBT.md`.
- **Transparency**: Every privacy and data governance explanation must be completely clear, explicit, and accurate.
- **Headless Testing Limits**: Physical device testing is required for background push notifications, platform health permissions (HealthKit / Health Connect), and live watch sync.

## Where things are tracked

| File | Purpose |
| --- | --- |
| `CONTEXT.md` (this file) | Current project state, updated per session |
| `BLOCKERS.md` | What's actually stopping current functionality, right now |
| `TASKS.md` | Backlog, split Now / Later |
| `DEBT.md` | Known shortcuts, stale docs, cleanup owed |
| `LESSONS.md` | Durable lessons — testing gotchas, architecture traps |
| `HANDOFF.md` | Long-range feature roadmap (Phases 4–11) |
| `RELEASE.md` | Store-submission checklist and environment setup |
| `docs/DATA_TRUTH_TABLE.md` | Definitive database sync and retention catalog |
| `docs/PRIVACY_POLICY.md` | In-app and web-hosted Privacy Policy |
| `docs/TERMS_OF_SERVICE.md` | In-app and web-hosted Terms of Service |
| `docs/GDPR_ARTICLE_9_COMPLIANCE.md` | GDPR Article 9 legal/technical compliance memo |
| `docs/rb02-sync-verification.md` | Full RB-02 verification record |

