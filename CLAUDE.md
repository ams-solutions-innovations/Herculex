# Herculex

Flutter app for training, nutrition, fasting and recovery tracking. Phone
(Android/iOS), a Wear OS companion under `android/wear/`, and Android home-screen
widgets. Offline-first on drift/SQLite with optional Supabase sync.

Flutter 3.44 · Dart 3.12 · Riverpod · go_router · drift

## Commands

```bash
flutter analyze                      # ~30-60s. Must be 0 errors.
flutter test                         # ~15min. ~6700 pass / 9 skipped.
dart run tool/check_structure.dart   # layout rules (see docs/ARCHITECTURE.md)
dart format <the files you touched>  # never all of lib/ or test/: see below
tool/codegen.ps1                     # drift build_runner (or -Watch)
```

`flutter analyze` exits 1 on warnings as well as errors, so check the error
count, not just the exit code. Both it and `flutter test` print far more than a
terminal shows — redirect to a file rather than piping to `tail`, and be aware
that **piping loses the real exit code** (you get `tail`'s).

Test output uses `\r` for progress; `tr '\r' '\n'` before grepping.

Dozens of files have pre-existing `dart format` drift. A repo-wide format
drags them into your diff and can push a file past the 600-line limit, so
format only what you changed. `flutter test` also rewrites
`outputs/labs-*.png` and `outputs/labs-qa-report.pdf`: `git restore outputs/`
unless you meant to change the Labs report.

## Layout

`lib/` is feature-first. The rules and the reasoning are in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md); the short version:

```
lib/
  app/           bootstrap, DI (providers.dart), router/
  core/          utilities — error/ notifications/ utils/
  design_system/ tokens/ theme/ components/
  data/          local/ (drift) sync/ (Supabase)
  services/      ai/ platform/
  features/<name>/ data/ domain/ application/ presentation/
```

Inside a feature: `domain/` is plain Dart (no Flutter), `data/` holds
repositories, `application/` holds Riverpod providers and controllers,
`presentation/` holds widgets. Once `presentation/` reaches 8 files it splits
into `views/ sheets/ dialogs/ widgets/`, and the filename suffix decides which.

**`core/` and `design_system/` must never import `features/`.**

## Conventions

- **Imports are always `package:herculex/...`**, never relative. A file move is
  then `git mv` plus one search-and-replace. `part`/`part of` stay relative
  (language rule); so do same-folder barrel exports. Cross-directory `export`
  is **not** covered by the lint — spell those `package:` by hand or they break
  silently on the next move.
- **No hand-written file over 600 lines.** 61 are still over; the checker lists
  them. Split with `part`/`part of` in a subfolder named after the file, which
  keeps the public import path unchanged. Parts cannot have their own imports.
- **Route paths are constants** in `app/router/routes.dart` — `AppRoutes.x`, or
  `AppPaths.x(id)` for parameterised ones. Never a string literal at a call
  site.
- **The UI never touches drift directly.** If you are reaching past a
  `*_repository.dart`, add a method to the repository instead.
- **All time-of-day math goes through `Clock`** (`core/utils/clock.dart`).
  Tests override it; `DateTime.now()` sprinkled in code breaks them.
- **Calendar-day math uses `addDays` / `calendarDaysUntil`**
  (`core/utils/calendar_dates.dart`), never `add(Duration(days: n))` or
  `difference().inDays` between dates: those are 24-hour steps and land a day
  off across DST. The checker enforces the first; see docs/ARCHITECTURE.md.
- Prefer `StreamProvider` over `FutureProvider` for drift reads — live updates
  come free and you never invalidate a cache by hand.
- `@DataClassName` is mandatory on new tables; drift's default pluralisation
  produces `SetEntrie`.
- **`docs/PRIVACY_POLICY.md` and `docs/TERMS_OF_SERVICE.md` ship inside the
  app** (pubspec assets, rendered by `features/legal`). Editing them changes
  the app, and `test/features/legal` expects their `# … for Herculex` headings.

## Schema changes are five chores, not one

Bumping the drift `schemaVersion` without all of these fails ~26 tests, or
silently quarantines cloud sync (worse — it looks fine locally):

1. `schemaVersion` in `lib/data/local/database.dart`, plus an `onUpgrade`
   `if (from < N)` branch.
2. `dart run drift_dev schema dump lib/data/local/database.dart drift_schemas/`
3. `dart run drift_dev schema generate drift_schemas/ test/generated_migrations/`
4. Retarget the tests: `test/migration_test.dart` (every `migrateAndValidate`
   call, plus a new replay from the newest fixture) and `test/schema_v2*.dart`
   (`newVersion:`, `DatabaseAtVNN`, and one hardcoded `PRAGMA user_version`).
5. **A matching `supabase/migrations/NNNN_*.sql`** if the table is synced.
   `SyncService` does `SELECT *` and forwards every non-FK column, so a column
   that exists locally but not in Postgres makes PostgREST answer PGRST204 and
   the outbox quarantines the row after 8 attempts.

Guard `addColumn` steps against `pragma_table_info` rather than running them
unconditionally: the hand-written fixtures sit on both sides of any given step
— some are too narrow to have the table at all, others build it from current
definitions and already have the columns.

Migrations are written by the executor and applied by `npx supabase db push --remote`
(CLI 3.x targets a local Docker database unless you pass `--remote`; same for
`migration list`). All through `20261208120000_meal_and_weigh_in_times_v58` are applied (2026-12-11);
check `supabase migration list` before assuming anything else is outstanding.

## Gotchas

- **Mac: two Flutter SDKs.** `flutter` on PATH (`~/flutter`) is Tremble's
  (3.47.9 on 2026-12-30), so don't use or upgrade it here. Herculex uses
  `~/flutter-3.44/bin/flutter`. On 3.41 the code fails to compile; never
  "fix" that by downgrading 3.44 APIs. VS Code's Dart extension also uses
  3.41.4 here and re-runs `pub get` after a checkout, which downgrades
  `meta` and `test_api` in `pubspec.lock`. Never commit that: run
  `git restore pubspec.lock && ~/flutter-3.44/bin/flutter pub get`. On the Mac,
  whole-project `analyze` crashes the analysis server (SIGKILL), so use
  `~/flutter-3.44/bin/dart analyze lib test tool scripts docs`.
- **iOS builds can't run from the exFAT SSD.** macOS writes `._*` files there
  and the build tries to bundle them. Build from the APFS clone
  `~/AMSSolutions/Herculex-ios` (origin = GitHub), passing the three
  `--dart-define`s from `.vscode/launch.json` ("Herculex (Supabase)"):
  without them the app has no backend and every sign-in fails with "This
  build has no backend configured". Pass them as separate arguments (e.g.
  via `xargs`). zsh does not word-split `$ARGS`, so all three end up as
  one value. To check a build, `strings …/App.framework/App | grep -c
  'supabase.co --dart-define'` must print 0. Install with
  `xcrun devicectl device install app --device <id> build/ios/iphoneos/Runner.app`.
  `flutter install` over Wi-Fi has hung for hours. The same `._*` files in
  `.git` cause harmless `non-monotonic index` errors: `find .git -iname '._*' -delete`.
- **The iOS build embeds the Apple Watch app** (detached by `58158c00`, back
  since `5276b568`). "Watch companion app found" in the build log proves
  nothing: check that `Runner.app/Watch` exists before assuming the watch was
  updated.
- **Gradle:** direct `gradlew` calls need Android Studio's bundled JBR, not the
  system JDK 26. `flutter build` handles this itself.
- **Edge Functions** are tested from `supabase/functions` with
  `deno test --no-lock --allow-read --allow-env --ignore='**/._*'` (the SSD's
  `._*` files break it otherwise). They are deployed by hand, merging to git
  changes nothing in production, and production has held code git didn't:
  download the live source and compare before deploying.
- **iOS permissions need a Podfile flag.** permission_handler compiles every
  iOS permission out unless `ios/Podfile` post_install lists its
  `PERMISSION_*=1` macro. Without it, `Permission.x.request()` silently
  returns permanentlyDenied and iOS never shows the dialog. A new
  `Permission.x` call means a new macro there.
- **Screens in front of a system prompt.** On iPhone: one button, "Continue",
  that always opens the prompt. No "Allow", "Grant", "Not now" or Skip (Apple
  rejected AMS's other app for those). A refusal never blocks and never opens
  Settings by itself. `test/permission_wording_guard_test.dart` fails on the
  banned wording.
- **HealthKit never says whether read access was granted** (`hasPermissions`
  answers null). `HealthGrantStore` remembers the user's grant instead; don't
  "fix" a null back into false.
- **Health permission belongs to the phone, not the account.** Health Connect
  keeps answering "granted" after an account switch. Anything that writes
  Health data into a synced table must also check `HealthService.hasOwnGrant`.
- **Supabase project ref is `ldzgyzigvbwofbswitrv`.** `jioesomepkauponjrena` is
  a different product and was wrongly configured repo-wide until 2026-08-15.
- Line endings: the repo stores LF, git checks out CRLF. `git diff` reports
  whitespace-only churn after any stash/checkout — use
  `git diff --ignore-all-space` to see whether a change is real.
- `FilledButton.tonal` takes `filledButtonTheme` like `FilledButton`: the two
  look the same here. To restyle one button, look for a local `Theme` override.
- A widget test that renders Sage must pass prefs `{'app_design': 'sage'}`
  (`test/support/card_harness.dart` sets them): `AppDesignNotifier` otherwise
  resets the `AppColors` shim to Standard.
- `git mv` in a tight loop occasionally loses a race on `.git/index.lock`.
  Check that every move landed.
- **Four designs.** `HxDesign` is Standard, Sage, Ink or Frost. Code that means
  "not Standard" asks `design.isSimplified`; components read `context.hxLook`.
  A design change needs the whole suite, since tests loop over every design.
- **Frost cards are see-through** without `useGlass`: a plain card's fill is
  `context.hxCardFill`. `surfaceContainer` and `surfaceContainerLowest` stay
  solid.
- **Sage cards are flat.** A card that paints its own gradient or tinted
  outline goes through `context.hxFlat(...)`, or it looks like glass in Sage.
  Warning-coloured text and numbers use `context.hxWarningText`.
- **Status bar:** Flutter reads a transparent `AppBar` as black and draws white
  icons. The theme's `systemOverlayStyle` and `ThemedSystemBars` handle it;
  don't call `SystemChrome.setSystemUIOverlayStyle` from a screen.

## Active tracks

Three roadmaps are live and own parts of the tree. Coordinate before editing:

- `.planning/ROADMAP.md` — GSD project roadmap, milestone **v2.0, Phases 15–29**.
  Phases 15–21 are complete; 22–29 are pending. Phase 11 (Gym Buddy) shipped
  with v1.0 and now lives in `.planning/milestones/v1.0-ROADMAP.md` — it is not
  the current focus. Phase 10 (assisted rep tracking) was removed from the
  roadmap entirely on 2026-09-01 — `lib/features/reps/` no longer exists, and
  no feature is exempt from the layout rules below any more.

  **Execution order is not numeric** — see the roadmap's own note. Phases 26–29
  (Herculex AI: knowledge base, AI program generation, adaptive TDEE, weekly
  report) were appended on 2026-09-27 to preserve numbering, but run
  `26 → 28 → 27 → 22 → 23 → 29 → 24 → 25`. Design detail lives in
  [docs/herculex-ai-plan-2026-09-27.md](docs/herculex-ai-plan-2026-09-27.md).
  House rule for all AI work, unchanged since `06-AI-SPEC.md`: deterministic
  primary, AI bounded, AI never writes to the database, user confirms.
- `docs/web/ROADMAP.md` — web track (branch `feature/web`): this app built
  with `flutter build web` for `app.herculex.app`. Platform differences go
  through `PlatformCapabilities` (`core/platform/platform_capabilities.dart`),
  never `Platform.isX` or a bare `kIsWeb`. The marketing site is a separate
  Astro repo (`../Herculex Web`).
- `docs/ui-rework/ROADMAP.md` — UI/UX rework. Phase 9 (in progress) owns
  deleting the `AppColors` shim (`design_system/theme/colors.dart`, ~119
  importers) and the app-wide literal-colour sweep. Phase 7 owns splitting
  `active_exercise_card.dart`, unblocked now that rep tracking is gone.
