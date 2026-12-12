# Sleep Intelligence — Implementation Plan

> **Handoff, 2026-12-12:** Merged to master and pushed: Task 18 (Herculex AI sleep coach, merge `823267ca`; `gemini-analyze` deployed, version 34), Phase 1, its review fixes, Tasks 20–21 (migration v58 applied to production), the Phase 2 engine (Tasks 6–14), Phase 3 (Tasks 15–17) and Tasks 22–24 (weigh-in day/time, photos, fasted/fed context; merge `afedde59`; full suite 5123 passed, 9 skipped, 0 failed before the date picker). The iPhone has Phase 3 installed, not yet Tasks 22–24. **Next, in this order (D21):** Task 18 (`feature/sleep-coach-ai`, then deploy `gemini-analyze`) → Task 19 → final install. Decisions D22–D41 describe the engine, UI and weigh-in rules.
>
> Rulings and deferred minors: `~/AMSSolutions/Herculex-work/.superpowers/sdd/2026-12-08-sleep-intelligence/progress.md` (git-ignored, keep it).

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The sleep page becomes a personal sleep coach. It knows each user's normal per device, says what changed last night and how sure it is, links nights to the day before (training type and timing, food, alcohol, caffeine, fasting, steps, cycle, evening tags), warns before bed with concrete switches, and can test a suggestion over 10 nights.

**Architecture:** Six phases, one branch each, merged to master in this order: **1 → 1B → 2 → 3 → 4 → 5**. Phase 1 (data) imports overnight vitals from Apple Health / Health Connect into a new device-only table, plus a persisted sleep goal and evening tags. Phase 1B (timeline) adds an app-wide 12 h / 24 h clock setting, an optional eating time on food entries, a time and two optional photos (scale, body) on weigh-ins, and reads fasts, meals and weigh-ins together; its tasks are numbered 20–24 so that earlier references stay valid. Phase 2 (engine) is pure Dart in `lib/features/sleep/domain/intelligence/`: robust personal baselines, rhythm, debt, HRV trend, strain, day exposures, personal patterns, tonight's outlook, insight copy. Phase 3 (UI) rebuilds the sleep page around that engine and adds an evening notification. Phase 4 adds a bounded Herculex AI coach. Phase 5 adds 10-night trials. Calculations are deterministic and tested; AI only rephrases them.

**Tech Stack:** Flutter 3.44 (`~/flutter-3.44/bin/flutter`), Dart 3.12, Riverpod 2, drift (schema 56 → 57 in Phase 1, → 58 in Phase 1B), Supabase migration for the two new synced columns, `image_picker` (already a dependency), `health` 13.3.1 through `HealthAdapter`, `flutter_local_notifications`, `fl_chart`, Supabase Edge Function `gemini-analyze` (Deno).

**Spec:** [docs/superpowers/specs/2026-12-08-sleep-intelligence-design.md](../specs/2026-12-08-sleep-intelligence-design.md). It holds the evidence table, the data matrix and the exact definitions (§4) this plan implements. Read §0, §4 and §5 before Task 6, and §8 before Task 20.

**Execution:** subagent-driven (founder, 2026-12-08): superpowers:subagent-driven-development, one fresh implementer and one fresh reviewer per task, then a whole-branch review at each phase close.

## Global Constraints

- **Personal-first build (founder, 2026-12-08).** No compliance gating, no consent screens beyond the OS prompt, AI and notifications allowed. Spec §6 lists what changes before a public release: do not build it now.
- **Never fabricate.** Every number shown comes from the engine. Every constant lives in `SleepIntelligenceParams` with a one-line rationale and the word "heuristic" unless the spec names a source.
- Flutter: `~/flutter-3.44/bin/flutter` (the `flutter` on PATH is 3.41 for Tremble). Analyze: `~/flutter-3.44/bin/dart analyze lib test tool scripts docs` (whole-project analyze crashes on the Mac), 0 errors.
- `flutter analyze`/`flutter test` output: redirect to a file, `tr '\r' '\n'` before grepping; piping loses the exit code.
- `dart format` only files you touched. `git restore outputs/` after every `flutter test`.
- `dart run tool/check_structure.dart` must not report new violations. No hand-written file over 600 lines (`health_service.dart` is already over: new HealthService code goes in a new `part` file).
- Imports `package:herculex/...`; routes `AppRoutes.*` (`AppRoutes.sleep` exists); UI never touches drift; domain files import no Flutter.
- Time through `Clock` (`clockProvider`); calendar-day math through `addDays` / `calendarDaysUntil`. No new `DateTime.now()`.
- Health data stays on the device except the Phase 4 AI payload (aggregates only). `nightly_biometrics` is not synced; sleep tag keys must not match `SyncedPreferenceKeys`.
- Files already over 600 lines that Phase 1B touches (`log_entry_sheet.dart` 1740, `app.dart` 1314, `metric_detail_view.dart` 1029) may only gain a call site; new code goes in new files.
- Weigh-in photos stay on the device: `progress_photos` is not synced, `LocalPhotoStore.savePickedPhoto` strips EXIF/GPS, and pose `scale` never reaches an AI call.
- Health permission: never add types to `HealthService._syncTypes` (Health Connect would answer "not granted" for existing users and silently stop every sync). Night vitals have their own set.
- Permission explainer on iPhone: one button, "Continue". No Allow/Grant/Not now/Skip (`test/permission_wording_guard_test.dart`).
- New UI uses theme/design-system tokens, not `AppColors` (UI rework Phase 9 is deleting that shim).
- Conventional commits; end each commit message with a `Co-Authored-By:` line naming the model that did the work (D18).
- Risk: Task 3 touches `AndroidManifest.xml` and `Info.plist` (HIGH per global CLAUDE.md). Founder approval recorded in the Decisions log below before merging Phase 1.

## Decisions log

| # | Decision | Status |
|---|---|---|
| D1 | Personal-first; compliance pass later (spec §0, §6) | Founder, 2026-12-08 |
| D2 | Add night vitals permission set + 2 manifest permissions + iOS purpose string (Task 3) | **Approved by founder, 2026-12-08** |
| D3 | AI coach sends aggregates to Gemini without a consent screen (Task 18) | Covered by D1 |
| D4 | Evening notification shows health content on the lock screen (Task 17) | Covered by D1; opt-in toggle, default off |
| D5 | Execution method | Subagent-driven, founder 2026-12-08 |
| D6 | Eating time, weigh-in time, two weigh-in photos, 12 h / 24 h setting (Phase 1B, spec §8) | Founder request, 2026-12-08 |
| D7 | Eating time is a new nullable `eaten_at`; `loggedAt` goes back to meaning "when it was logged". The old optional time row (off by default) overwrote `loggedAt`, so old rows stay untimed rather than guessed | Ours, 2026-12-08 |
| D8 | Weigh-in photos stay on the device as progress photos (pose `scale`, or the chosen body pose); never synced, never sent to AI | Ours, 2026-12-08 |
| D9 | **Unattended run, full authorization** (founder, 2026-12-08, away from home): merge every phase, push master to origin, `supabase db push`, deploy `gemini-analyze`, set Supabase secrets. No founder questions: decide, record the decision in this log, carry on. See "Unattended run" below | Founder, 2026-12-08 |
| D10 | Build and test in the APFS worktree `~/AMSSolutions/Herculex-work` (exFAT breaks `flutter test`); merge and push from the repo on the SSD. Each task runs the tests it touches; the full suite runs once at each phase close | Ours, 2026-12-08 |
| D11 | Clock times in text built outside the widget tree (outlook suggestions, insights, notification) follow the 12 h / 24 h setting: pure `clockText(DateTime, {required bool use24h})` in `lib/core/utils/clock_text.dart` (Task 20); Tasks 13, 14 and 17 take `use24h` | Ours, 2026-12-08 |
| D12 | Strain research source reads "Wearable illness studies; prospective validation": spec §5 bans "infection" in sleep strings. Task 15's scan skips `sleep_claim_guard.dart`, which lists the banned words | Ours, 2026-12-08 |
| D13 | `PatternOutcome.bedtime.unit` is `'min'` and copy says "later"/"earlier": the planned `'min later'` rendered "later later" | Ours, 2026-12-08 |
| D14 | `circular_time.dart` also has `midpointMinuteOfDay(start, end)`: Task 6's day-sleep test needs it and Task 7 uses it | Ours, 2026-12-08 |
| D15 | Copying a food entry or meal to another day does not carry `eatenAt`; only the sheet's "Add to multiple days" sets it, through `eatenAtFor` | Ours, 2026-12-08 |
| D16 | The evening notification is rescheduled from the application layer after `runDailySync` returns, not inside `HealthService` (data layer cannot read app providers) | Ours, 2026-12-08 |
| D17 | Every overnight signal records its own source (`respSource`, `spo2Source`, `tempSource` beside `source` for heart rate and `hrvSource`), so no baseline ever mixes two devices (spec §4, Review Focus 1). Ties between sources go to the string that sorts first | Ours, 2026-12-08 |
| D18 | Commit trailers name the model that did the work, not a fixed one | Ours, 2026-12-08 |
| D19 | There is no "delete night" action in the app (`deleteSleepForDate` has no UI caller). None is added: Task 5's tag cleanup lives in `deleteSleepForDate` beside the vitals cleanup. A hand-edited night keeps its stored vitals row; `joinNights` ignores vitals on manual nights | Ours, 2026-12-08 |
| D20 | Add `READ_HEALTH_DATA_HISTORY` (Android only, third manifest permission beyond D2), requested after the vitals prompt. Without it Health Connect answers with nothing older than 30 days before the first grant, so the planned 120-night back-fill cannot work. Declining it only shortens the back-fill | Ours under D9, 2026-12-08: founder can remove it |
| D21 | Sleep analysis moves ahead of the weigh-in work: Tasks 20–21 (which it needs) → 6–14 → 15–17 → 22–24 → 18 → 19. Apply the v58 migration as soon as Task 21 merges, before any install | Founder asked for trends and patterns first, 2026-12-09 |
| D22 | `PatternOutcome` gains a fifth constructor field `madFloor` (heuristic per outcome, e.g. 15 min total sleep, 3 ms HRV), so a very steady history cannot turn a small wobble into a huge effect in MADs | Ours, 2026-12-11 |
| D23 | Strain rules: two metrics in one system count as `single`, two systems as `strain`; `persistent` needs tonight to be a strain night too; `possibleContributors` is empty when steady | Ours, 2026-12-11 |
| D24 | A manual night counts for duration only (`NightFeatures.valueOf` returns total sleep and nothing else); the bedtime outcome is the circular offset from the window's circular mean bedtime | Ours, 2026-12-11 |
| D25 | Exposure rules: late session = session end after bedtime − 4 h; hard session is judged per session; heavy lower body sums squat/hinge/lunge sets across the day; rest day is the complement of training day; the `lateWorkout` tag adds late and hard session | Ours, 2026-12-11 |
| D26 | `personalPatternsProvider` runs its permutation tests with `compute` (inline on web), not `Isolate.run`: the app also builds for web | Ours, 2026-12-11 |
| D27 | Day inputs: a night's day is `nightIso − 1`. Food and sessions that sit in the 18 h before bedtime also count for that night when they are filed on the next diary day (a 00:30 snack); food eaten after bedtime does not. A session never closed ends at its last completed set, else at its start. Late caffeine = timed entries from bedtime − 9 h to bedtime plus untimed dinner/snack entries; `lastMealAt` comes only from entries with an eating time | Ours, 2026-12-11 |
| D28 | Providers: `nightFeaturesProvider` joins two drift streams; `dayInputsProvider` → `personalNormsProvider` → `dayExposuresProvider`. Tag writes reach them through a counter provider that emits nothing until the first write: watching a stream that emits during a build left a lazily read future waiting forever | Ours, 2026-12-11 |
| D29 | Tonight's outlook: `isEmpty` ignores the suggested bedtime (the sleep-debt section already shows it); a research note is held back while the user has any pattern, in either direction, for the exposures it covers | Ours, 2026-12-11 |
| D30 | The weekend shift is an absolute size, so its copy says "shifted by about {h} h compared with weekdays", not "later" | Ours, 2026-12-11 |
| D31 | A pattern insight gets advice and a trial exposure only when its direction is the worse one; a better-direction pattern is reported without advice | Ours, 2026-12-11 |
| D32 | `sleepIntelligenceProvider` builds the outlook when the page is read at or after 15:00 for today's night; nothing re-reads it as the clock passes 15:00, so the page invalidates it on resume | Ours, 2026-12-11 |
| D33 | The personal score never exceeds the share of the need slept (`min(sum, durationFraction × 100)`); the tier-only cap was dropped. Descriptions claim no rhythm or "usual" night, since a hand-entered night hands every other part to duration | Review, 2026-12-12 |
| D34 | `sleepScoreProvider` is null while its context loads and falls back to the population formula on error; `todaySleepScoreProvider` lives in `sleep_intelligence_providers.dart`; the context reads nights directly so the dashboard does not wait for the pattern search | Ours, 2026-12-12 |
| D35 | Deep and REM baselines come from the newest 28 earlier non-manual nights, at least 14 needed, unwell and travel nights excluded | Ours, 2026-12-12 |
| D36 | The evening alert fires once at usual bedtime − 2 h (21:00 unknown); when that time has passed it moves to tomorrow with the generic text. Rescheduled after sync, resume and a setting change; reschedules number themselves so the last wins, and the switch is read again after the report. A report without an outlook is read again after 15:00 | Review, 2026-12-12 |
| D37 | The correlation copy avoids "detected" (the copy guard bans it): "A strong/moderate link between …" | Ours, 2026-12-12 |
| D38 | The vitals access sheet has one button, "Continue"; a refusal never blocks and the prompt stays available. The prompt refreshes on resume | Ours, 2026-12-12 |
| D39 | The weigh-in sheet picks a day as well as a time ("Weighed on" / "Weighed at"): the plan had a time only (today or yesterday), which could not file a forgotten day. A future day cannot be picked; today's later time becomes today's now minute, or last night's when only the time is changed | Founder request, 2026-12-12 |
| D40 | A scale photo (pose `scale`) is excluded from the gallery, the AI body-fat scan and the physique legacy migration (which runs every launch and would otherwise have moved it into the physique goal and deleted the original) | Ours, 2026-12-12 |
| D41 | The scale photo button lives in `weigh_in_extras.dart` and its provider in `weigh_in_providers.dart`: a new top-level file in `measurements/presentation` would hit the 8-file split threshold | Ours, 2026-12-12 |
| D42 | The live `gemini-analyze` (downloaded 2026-12-12) is OLDER than git: model `gemini-3.7-flash` (repo `gemini-3.8-flash`), no `gemini_transport.ts` or `labs_guard.ts`, the old single-image physique check-in validation, CRLF line endings. Every live-only snippet traces to commit `3ac04ba5`, which git replaced, so there is no live-only code to fold in. The deploy ships `3ac04ba5`, `369dd675`, the labs kind, the transport and `sleep_coach` together | Ours, 2026-12-12 |
| D43 | The sleep coach prompt and system instruction live in `sleep_coach_guard.ts` beside the whitelist and the reply check (as `labs_guard.ts` does), not in `prompts.ts`; the plan listed `prompts.ts` | Ours, 2026-12-12 |
| D44 | The narrow AI interfaces (`PhysiqueCheckInBackend`, `WeeklyReportBackend`, the new `SleepCoachBackend`) moved to `lib/services/ai/ai_backends.dart`, re-exported by `gemini_backend_service.dart`, which would otherwise pass 600 lines; `sleepCoachBackendProvider` lives in `sleep_coach_service.dart` | Ours, 2026-12-12 |
| D45 | Unlike the weekly report, the sleep coach does not always allow the integers 0 to 60: every number in the reply must be one the payload holds (`22:30` counts through the bedtime string). A reply that works out a new number is refused and the app asks the user to try again. Payload ids are the enum names in snake case, because the server only takes `[a-z0-9_]` ids; HRV goes out in ms (stored as ln-ms), total sleep in hours | Ours, 2026-12-12 |
| D46 | Review fixes for the sleep coach (2026-12-12). The reply check reads numbers only from numeric payload values (never from ids such as `spo2`, never half of `22:30`); every clock time in a reply must be one the payload holds, and the prompt says to write times as given. Refused outright: a decimal comma, fraction glyphs, non-ASCII digits and spelled-out quantities (two, half, a couple). Curly apostrophes match in the banned list (Dart and TS), and a Deno test compares the two lists. A reply the guard refuses is written once more inside the same quota unit (a refusal does not spend a second unit). A missing `next_time` means none. The card shows a stored reply only while the page's numbers still match the ones it was written from, keeps a reply that arrives after the page closed, and shows the spinner only on the night that asked. Skipped: allow-lists for ids (a personal app; the output guards still apply) | Ours, 2026-12-12 |
| D47 | A trial is offered only for what a person can choose to skip (`DayExposure.canAvoid`): late sessions, alcohol, late caffeine, big, high-carb and high-fat dinners, salty days, low-calorie days, overnight fasts and late meals. Not offered: training load (training and rest days, hard sessions, heavy leg days, high volume), very active days, luteal phase, stress, travel, feeling off. The plan put the button on any worse pattern, which would have told a lifter to skip legs for their sleep. The button is also on the outlook card, under what to expect | Ours, 2026-12-12 |
| D48 | Trial rules the plan left open. It starts with the next night, or the one after when today already had the exposure. A night is kept when it has a record, its day is logged and the day holds no exposure (a day with nothing logged is not read as clean). It is abandoned as soon as fewer than half of its nights can still be kept, not only at the end; done after its last night. Its result stays on the page 14 days, and a done or abandoned trial is replaced when a new one starts. The trial insight appears on today's report only, abandoned at priority 70. Stored as `sleep_trial_v1` in preferences, which is not in `SyncedPreferenceKeys`, so it never syncs | Ours, 2026-12-12 |
| D49 | A change is quoted only with at least 7 recorded nights before and 3 during; otherwise the result says there were not enough recorded nights to compare. "Better" and "worse" follow what the outcome is better at (a lower sleeping heart rate is better); bedtime says later or earlier; a difference that rounds to nothing says "about the same". The result carries a line that ten nights are a small sample and other things may have changed | Ours, 2026-12-12 |

## Unattended run (D9)

- **Never stop to ask.** Where the plan is silent or the code contradicts it, pick the option that keeps data safe and matches the spec, record it in the Decisions log (D10, D11, …) and continue.
- **Supabase access check, at the start:** `npx supabase projects list`. The founder logged in and linked `ldzgyzigvbwofbswitrv` on 2026-12-08, and `migration list --remote` was clean (v55 applied that day). **CLI 3.5.0 targets a local Docker database by default: every `db push` / `migration list` needs `--remote`**, or it fails with `DbConnectError 127.0.0.1:54322`. Delete `supabase/**/._*` first (the exFAT drive makes them; the CLI skips them noisily).
  - With access: run the `db push` and the function deploy where the plan says to, per `docs/supabase-migrations.md` (`npx supabase db push --remote --dry-run`, then `npx supabase db push --remote --yes`, then `npx supabase migration list --remote` to confirm). Add the applied row to that file's table.
  - Without access: still finish, merge and push every phase, and keep the migration file in the repo. Do not install a Phase 1B or later build on a signed-in phone. Put the exact founder steps in the final report.
- **After each phase merge:** `git push origin master`.
- **Phones:** install only if `xcrun devicectl list devices` or `adb devices` shows the phone. Never leave a public download tunnel running unattended; if the phone is away, the final report says how to install.
- **Final report** to the founder:
  1. what shipped per phase, with merge commits;
  2. the test numbers against the baseline;
  3. decisions taken (D10+);
  4. a numbered "Your steps" list ("Go to …, do …, reply done") for anything that needs the founder: phone installs, device checks, any Supabase step that failed. Always include: on each phone, Settings → Data & Library → Cloud sync → "Sync Now / Retry". That releases rows quarantined while a column was missing remotely (v55 was unapplied until 2026-12-08).

## Notes carried from Phase 1

- **Task 15:** a goal above 9 h reaches debt copy that reads wrong ("CNS DEFICIT" on an 8.5 h night with an 11 h goal): word it as short of your goal. The readiness card shows "FULL CAPACITY (100%)" with no night recorded: show nothing instead.
- **Task 16:** call `requestNightVitalsAccess` only from a user tap (each granted call restarts the 120-night back-fill) and offer a way to ask again. Pass `freeDayAverageHours` into `SleepHeroGauge`. Show the late-caffeine tag with the clock setting ("Caffeine after 14:00" on 24 h).
- **Task 21:** `drift_dev schema dump` can hang after writing the JSON: check the file, then kill it.
- **Check on an Android phone:** the vitals prompt on a phone without skin temperature, and whether the 14-day heart-rate reads finish within their 30 s timeout.

## Review Focus

1. **A user switches devices** (Apple Watch → ring writing to Health): baselines, HRV trend and patterns must not mix sources. Tests in Tasks 7, 10, 11.
2. **Gaps** (watch charging, forgotten nights): debt decays without penalising, SRI skips unobserved days, HRV trend needs 5 of 7. Tests in Tasks 8, 10.
3. **Day sleep / shift work** (main sleep 08:00–15:00, or ending after 18:00 and filed under the next day): midpoints are circular and stay correct. Tests in Tasks 6, 8.
4. **Manual nights** (hand-entered, no times or vitals): count for duration and debt, are skipped by SRI and vitals, never crash. Tests in Tasks 7, 8.
5. **Platform unit quirks**: iOS blood oxygen as a 0–1 fraction, Android skin temperature as a delta only. Tests in Task 1.

Phase 1B adds its own five:

6. **A whole day's food logged at 23:00.** Untimed entries are never read as eaten when they were logged: no late meal, no "fed" weigh-in, no food-free window from them. Tests in Tasks 21, 24 and the Task 12 day-inputs test.
7. **A snack after midnight on yesterday's diary.** Picking 00:30 on the diary for 8 December stores 9 December 00:30, so it lands before that night's bedtime, not 24 h earlier. Tests in Task 21.
8. **Weighing at 23:50, logging at 00:10.** A weigh-in time later than now means yesterday; the row is filed under yesterday's date. Tests in Task 22.
9. **Scale photos leaking.** A picture of a scale must never reach the body-fat AI, dream physique or the front/side/back gallery. Tests in Task 23.
10. **Weights without a time** (profile edits, older rows, other writers of `logMeasurement`). `measured_at` stays null, nothing crashes, and the context label simply shows no time. A Health import uses the sample's own time. Tests in Tasks 22, 24.

---

## Phase 1 — Data (branch `feature/sleep-intel-data`)

### Task 1: Night vitals aggregation (pure)

**Files:**
- Create: `lib/features/health/domain/night_biometrics.dart`
- Test: `test/features/health/night_biometrics_test.dart`

**Interfaces:**
- Produces:
  - `enum BiometricKind { heartRate, hrvSdnn, hrvRmssd, respiratoryRate, bloodOxygen, wristTemperature, skinTemperature }`
  - `typedef BiometricSample = ({DateTime from, DateTime to, BiometricKind kind, double value, String source});`
  - `enum HrvMethod { sdnn, rmssd }`, `enum TempKind { absolute, delta }`
  - `class NightBiometrics` (const, value equality) with fields: `String dateIso; String? source; String? hrvSource; String? respSource; String? spo2Source; String? tempSource; double? sleepingHrBpm; double? lowestHrBpm; int hrSamples; double? hrvMs; HrvMethod? hrvMethod; int hrvSamples; double? respRateRpm; int respSamples; double? spo2Pct; double? spo2MinPct; int spo2Low90Count; int spo2Samples; double? tempC; TempKind? tempKind; int tempSamples;` and `bool get isEmpty`.
  - `NightBiometrics nightBiometricsFrom({required String dateIso, required DateTime bedtime, required DateTime wakeTime, required Iterable<BiometricSample> samples})`

Rules: heart rate counts samples with `from` in `[bedtime, wakeTime)`; every other kind counts samples overlapping `[bedtime − 30 min, wakeTime + 30 min)`. Per kind, keep only samples from the source with the most samples of that kind. `source` = the heart-rate source, `hrvSource` = the HRV source, `respSource` / `spo2Source` / `tempSource` = the source kept for that kind (null when the kind has no samples). Ties go to the source that sorts first (D17). `lowestHrBpm` = lowest mean over any 30-minute window `[t, t+30 min)` starting at a sample and holding ≥3 samples. SpO₂ values ≤ 1.0 are ×100. Temperature ≥ 25 °C is `absolute`, else `delta`. HRV method from kind (`hrvSdnn` → sdnn).

- [x] **Step 1: Write the failing tests**

```dart
test('heart rate uses only samples between bedtime and wake time', () {
  // bed 23:00, wake 07:00; samples 22:50=90, 23:30=50, 02:00=52, 05:00=54, 07:05=95
  expect(n.sleepingHrBpm, 52.0);
  expect(n.hrSamples, 3);
});
test('lowest heart rate is the lowest 30-minute rolling mean', () {
  // every 5 min from 00:00: six samples of 60, then six of 48
  expect(n.lowestHrBpm, 48.0);
});
test('hrv keeps its method and the source with most samples', () {
  // hrvSdnn: 'watch' 40 and 50, 'ring' 80
  expect(n.hrvMs, 45.0);
  expect(n.hrvMethod, HrvMethod.sdnn);
  expect(n.hrvSource, 'watch');
  expect(n.hrvSamples, 2);
});
test('hrv within 30 minutes after waking counts, later does not', () {
  // wake 07:00; hrvRmssd at 07:20 = 60, at 07:45 = 20
  expect(n.hrvMs, 60.0);
});
test('blood oxygen given as a fraction becomes a percentage', () {
  // 0.95, 0.97, 0.89
  expect(n.spo2Pct, closeTo(93.67, 0.01));
  expect(n.spo2MinPct, 89.0);
  expect(n.spo2Low90Count, 1);
});
test('skin temperature below 25 degrees is a delta', () {
  expect(fromTemp(-0.3).tempKind, TempKind.delta);
  expect(fromTemp(34.1).tempKind, TempKind.absolute);
});
test('a night without samples is empty', () {
  expect(nightBiometricsFrom(dateIso: d, bedtime: b, wakeTime: w, samples: const []).isEmpty, isTrue);
});
```

- [x] **Step 2: Run to verify they fail** — `~/flutter-3.44/bin/flutter test test/features/health/night_biometrics_test.dart` → FAIL (file missing).
- [x] **Step 3: Implement** `night_biometrics.dart` per the rules above.
- [x] **Step 4: Run to verify they pass** — same command → `All tests passed!`
- [x] **Step 5: Commit** — `feat(health): aggregate overnight vitals per night`

### Task 2: `nightly_biometrics` table and store

**Files:**
- Modify: `lib/data/local/tables.dart` (after `SleepSegments`), `lib/data/local/database.dart` (register table, `schemaVersion` 57, `if (from < 57 && to >= 57)` create-if-missing exactly like the v56 `sleep_segments` step), `lib/data/local/local_data_wipe.dart` (`'nightly_biometrics'` in `fullyClearedTables`, which also puts it in the data export), `lib/features/sleep/data/sleep_repository.dart` (`deleteSleepForDate` also deletes the night's row)
- Create: `lib/features/sleep/data/night_biometrics_store.dart`
- Regenerate: `drift_schemas/` dump, `test/generated_migrations/`, `database.g.dart`
- Test: `test/features/sleep/night_biometrics_store_test.dart`; retarget `test/migration_test.dart` and `test/schema_v2*.dart` (CLAUDE.md "Schema changes are five chores"; chore 5, the Supabase migration, does not apply: the table is not synced, so do not add `SyncColumns`)

**Interfaces:**
- Consumes: `NightBiometrics` (Task 1)
- Produces:
  - Table `NightlyBiometrics` with `@DataClassName('NightlyBiometricData')`: `id` autoincrement, `dateIso` text unique, `source`/`hrvSource`/`respSource`/`spo2Source`/`tempSource` text nullable, `sleepingHrBpm`/`lowestHrBpm` real nullable, `hrSamples` int default 0, `hrvMs` real nullable, `hrvMethod` text nullable (`sdnn|rmssd`), `hrvSamples`, `respRateRpm`, `respSamples`, `spo2Pct`, `spo2MinPct`, `spo2Low90Count`, `spo2Samples`, `tempC`, `tempKind` text nullable (`absolute|delta`), `tempSamples`, `readAt` dateTime.
  - `class NightBiometricsStore { NightBiometricsStore(AppDatabase db); Future<void> save(NightBiometrics night, {required DateTime readAt}); Future<DateTime?> readAtFor(String dateIso); Stream<List<NightBiometrics>> watchSince(String fromIso); Future<void> deleteFor(String dateIso); }`. `watchSince` is ascending by `dateIso`.

- [x] **Step 1: Write the failing tests**

```dart
test('save replaces the row for the same night', () async {
  await store.save(night('2026-12-01', hr: 52), readAt: t1);
  await store.save(night('2026-12-01', hr: 54), readAt: t2);
  final rows = await store.watchSince('2026-11-01').first;
  expect(rows.single.sleepingHrBpm, 54);
});
test('watchSince returns nights on or after the date in ascending order', ...);
test('deleteSleepForDate removes that night\'s vitals', ...);
test('local wipe clears nightly_biometrics', ...); // via fullyClearedTables
```
Migration: in `test/migration_test.dart` add a replay from the v56 fixture to v57 that asserts `nightly_biometrics` exists.

- [x] **Step 2: Run to verify they fail.**
- [x] **Step 3: Implement** the table, step 57, codegen (`~/flutter-3.44/bin/dart run build_runner build --delete-conflicting-outputs`; `tool/codegen.ps1` is the Windows wrapper), schema dump + generate (CLAUDE.md commands), store, wipe entry, delete hook.
- [x] **Step 4: Verify** — `~/flutter-3.44/bin/flutter test test/features/sleep test/migration_test.dart test/schema_v21_test.dart test/schema_v24_test.dart test/schema_v25_test.dart test/schema_v27_test.dart test/schema_v28_test.dart test/schema_v29_test.dart` → `All tests passed!`; also run any test that lists every drift table (grep `test/` for `fullyClearedTables`).
- [x] **Step 5: Commit** — `feat(sleep): store overnight vitals per night (schema 57)`

### Task 3: Import night vitals from Apple Health / Health Connect

**Files:**
- Create: `lib/features/health/data/health_service/_night_vitals.part.dart` (add the `part` line to `health_service.dart`)
- Modify: `lib/features/health/data/health_service.dart` (call the daily import at the end of `runDailySync`), `lib/features/health/data/health_grant_store.dart` (optional `key` constructor parameter, default `'health_access_granted_v1'`), `android/app/src/main/AndroidManifest.xml` (add `READ_RESPIRATORY_RATE`, `READ_SKIN_TEMPERATURE`; HRV and SpO₂ reads are already declared), `ios/Runner/Info.plist` (`NSHealthShareUsageDescription`: "Sync steps, active calories, sleep, heart rate, heart rate variability, breathing rate, blood oxygen and wrist temperature to show how your nights compare with your usual and give training and nutrition advice."), `test/support/fake_health_adapter.dart` (serve `Map<HealthDataType, List<HealthDataPoint>> points` for any type)
- Test: `test/features/health/night_vitals_import_test.dart`

**Interfaces:**
- Consumes: `nightBiometricsFrom` (Task 1), `NightBiometricsStore` (Task 2)
- Produces (extension `HealthNightVitals on HealthService`):
  - `List<HealthDataType> nightVitalTypes(TargetPlatform platform)` (top-level): iOS `[HEART_RATE, HEART_RATE_VARIABILITY_SDNN, RESPIRATORY_RATE, BLOOD_OXYGEN, SLEEP_WRIST_TEMPERATURE]`; Android `[HEART_RATE, HEART_RATE_VARIABILITY_RMSSD, RESPIRATORY_RATE, BLOOD_OXYGEN, SKIN_TEMPERATURE]`. Platform from `defaultTargetPlatform`, as `health_service.dart` already does.
  - `Future<bool> requestNightVitalsAccess()`: READ only, these types only; remembers a yes in `HealthGrantStore(prefs, key: 'health_night_vitals_granted_v1')`.
  - `Future<bool> hasNightVitalsAccess()`: definite OS answer wins, else the remembered grant (HealthKit answers null for reads).
  - `Future<int> importNightVitals({int nights = 3})`: for each stored night in the last `nights` days that has `sleep_bedtime_epoch_ms` and `sleep_waketime_epoch_ms` and is not hand-entered, reads the types in 14-day chunks, maps points to `BiometricSample` (source `'${p.sourceId}|${p.sourceName}'`, as in `_sleepSample`), aggregates, and saves non-empty nights. Points that repeat across chunks (same type, source, start, end and value) are dropped before aggregating: the aggregator does not de-duplicate. Returns nights written. Skips a night whose stored `readAt` is later than `wakeTime + 6 h`, except the 3 most recent nights.
  - First run after access is granted: `importNightVitals(nights: 120)`, marked done in prefs key `health_night_vitals_backfilled_v1`.
  - `runDailySync`: when `hasNightVitalsAccess()`, `await importNightVitals()` inside `on Exception` (a failed vitals read never changes the `DailyHealthRead` result).

- [x] **Step 1: Write the failing tests**

```dart
test('iOS asks for SDNN and wrist temperature, Android for RMSSD and skin temperature', ...);
test('vitals are read only for nights with bedtime and wake time', ...);
test('a hand-entered night gets no vitals', ...);
test('requesting night vitals leaves the sync permission check unchanged', () async {
  // checkHasPermissions() still asks hasPermissions with exactly _syncTypes
});
test('a failing vitals read leaves the daily sync result intact', ...);
test('the first grant back-fills 120 nights once', ...);
```

- [x] **Step 2: Run to verify they fail.**
- [x] **Step 3: Implement** the part file, grant key, sync hook, manifest and plist lines.
- [x] **Step 4: Verify** — `~/flutter-3.44/bin/flutter test test/features/health test/health_service_read_state_test.dart test/health_integration_test.dart test/permission_wording_guard_test.dart` → `All tests passed!`
- [x] **Step 5: Commit** — `feat(health): import overnight HRV, breathing rate, SpO2 and wrist temperature`

### Task 4: Persisted sleep goal

**Files:**
- Modify: `lib/features/sleep/application/sleep_providers.dart` (replace the `StateProvider` with `NotifierProvider<SleepGoalController, double>` under the **same name** `sleepTargetHoursProvider`, so the existing readers stay unchanged), `lib/app/synced_preferences.dart` (`'sleep_goal_hours_v1'` in `SyncedPreferenceKeys.exact`), `lib/features/sleep/presentation/widgets/sleep_hero_gauge.dart` (tapping the target opens the sheet)
- Create: `lib/features/sleep/presentation/sheets/sleep_goal_sheet.dart`
- Test: `test/features/sleep/sleep_goal_test.dart`

**Interfaces:**
- Produces: `class SleepGoalController extends Notifier<double> { Future<void> set(double hours); }`, key `sleep_goal_hours_v1`, default 8.0, clamped to 5.0–11.0, step 0.25. `SleepGoalSheet.show(BuildContext context, {double? freeDayAverageHours})` (Task 16 passes the hint; the line is hidden when null).

- [x] **Step 1: Failing tests** — `'sleep goal defaults to 8 hours'`, `'sleep goal survives a new provider container'`, `'sleep goal clamps to 5–11 hours'` (`set(12)` → 11.0), `'sleep goal syncs across devices'` (`SyncedPreferenceKeys.isSynced('sleep_goal_hours_v1')` is true), widget: `'tapping the target opens the goal sheet'`.
- [x] **Step 2: Run → FAIL.** **Step 3: Implement.** **Step 4: Run** `test/features/sleep` → pass.
- [x] **Step 5: Commit** — `feat(sleep): let the sleep goal be set and remembered`

### Task 5: Evening tags

**Files:**
- Create: `lib/features/sleep/domain/sleep_tag.dart`, `lib/features/sleep/data/sleep_tags_repository.dart`
- Modify: `sleep_providers.dart` (providers), `lib/features/sleep/data/sleep_repository.dart` (`deleteSleepForDate` also calls `deleteFor` through an optional `SleepTagsRepository` the provider passes in; no new delete UI, D19)
- Test: `test/features/sleep/sleep_tags_test.dart`

**Interfaces:**
- Produces:
  - `enum SleepTag` with stable `id` and `label`: `lateCaffeine('late_caffeine', 'Caffeine after 2 pm')`, `lateMeal('late_meal', 'Ate within 3 h of bed')`, `alcohol('alcohol', 'Alcohol')`, `lateWorkout('late_workout', 'Hard exercise late')`, `stress('stress', 'Stressful day')`, `travel('travel', 'Travel or time-zone change')`, `unwell('unwell', 'Felt off')`.
  - `class SleepTagsRepository { SleepTagsRepository(SharedPreferences prefs); static const keyPrefix = 'sleep_tags_v1_'; Set<SleepTag> tagsFor(String dateIso); Future<void> setTags(String dateIso, Set<SleepTag> tags); Map<String, Set<SleepTag>> allSince(String fromIso); Future<void> deleteFor(String dateIso); Stream<void> get changes; }`. A night's tags describe the evening before it, keyed by the night's `dateIso`. Stored comma-joined; unknown ids ignored; an empty set removes the key.
  - `sleepTagsRepositoryProvider`, `sleepTagsForNightProvider` (`StreamProvider.family<Set<SleepTag>, String>`), `allSleepTagsProvider` (`StreamProvider<Map<String, Set<SleepTag>>>`, last 180 days).

- [x] **Step 1: Failing tests** — `'tags round-trip for a night'`, `'unknown tag ids are ignored'`, `'an empty set removes the key'`, `'sleep tags never sync'` (`SyncedPreferenceKeys.isSynced('sleep_tags_v1_2026-12-08')` is false), `'deleting a night removes its tags'`.
- [x] **Steps 2–4** as above. **Step 5: Commit** — `feat(sleep): evening tags per night`
- [ ] **Phase 1 close:** full verification (see "Phase verification" at the end), merge `feature/sleep-intel-data` to master (D2 approved), push.

---

## Phase 1B — Timeline: clock format, meal times, weigh-ins (branch `feature/timeline-times`, from master after Phase 1)

Spec §8 has the rules and the founder's example: a fast from 19:00 to 15:00 the next day, a weigh-in at 14:00 and the first meal at 18:00 must read as one coherent story. Schema 57 → 58 on two **synced** tables, so the Supabase migration is part of the task (chore 5). `supabase db push` touches the production database. It is authorized (D9) and runs at Phase 1B close when the CLI has access. Do not install a Phase 1B build on a signed-in phone until it has run, or PostgREST answers PGRST204 and the outbox quarantines every food and weight row after 8 attempts.

### Task 20: 12-hour or 24-hour clock across the app

**Files:**
- Create: `lib/core/utils/clock_format.dart`, `lib/features/settings/application/clock_format_provider.dart`, `lib/features/settings/presentation/widgets/clock_format_scope.dart`
- Modify: `lib/app/app.dart` (wrap the `MaterialApp.router` `builder` child in `ClockFormatScope`; nothing else in that 1314-line file), `lib/app/synced_preferences.dart` (`ClockFormatNotifier.prefsKey` in `exact`), `lib/features/settings/presentation/preferences_settings_view.dart` ("Time format" row: segmented System / 12-hour / 24-hour), and every hard-coded time-of-day pattern in `lib/` (`grep -rn "HH:mm\|h:mm\|\.jm()\|\.Hm()" lib --include='*.dart'`, 18 files on 2026-12-08). Presentation code uses `formatClockTime(context, t)`; a date-and-time pattern such as `'yyyy-MM-dd HH:mm'` becomes the date part plus `formatClockTime`. `lib/features/analytics/domain/muscle_volume_details.dart:548` has no context: it takes `{required bool use24h}` from its caller (`MediaQuery.alwaysUse24HourFormatOf(context)`).
- Test: `test/core/utils/clock_format_test.dart`, `test/features/settings/clock_format_test.dart`

**Interfaces:**
- Produces:
  - `enum ClockFormat { system('system'), twelveHour('12h'), twentyFourHour('24h'); final String id; static ClockFormat fromId(String? id); }` (unknown or null → `system`)
  - `bool use24hFor(ClockFormat format, {required bool platformUses24h})`
  - `String clockText(DateTime t, {required bool use24h})` in `lib/core/utils/clock_text.dart` (pure Dart, no Flutter, D11): `18:05` or `6:05 PM`; test it with the others
  - `String formatClockTime(BuildContext context, DateTime t)`: `MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(t), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))`
  - `class ClockFormatNotifier extends Notifier<ClockFormat> { static const prefsKey = 'clock_format_v1'; Future<void> set(ClockFormat format); }`, `clockFormatProvider`
  - `class ClockFormatScope extends ConsumerWidget { const ClockFormatScope({required Widget child}); }`: re-provides `MediaQuery` with `alwaysUse24HourFormat: use24hFor(pref, platformUses24h: MediaQuery.alwaysUse24HourFormatOf(context))`. Every `TimeOfDay.format(context)` and `showTimePicker` below it follows the setting with no further change.

- [x] **Step 1: Failing tests** — `'system follows the platform'`, `'12-hour shows 18:05 as 6:05 PM'`, `'24-hour shows 6:05 PM as 18:05'`, `'an unknown stored id falls back to system'`, `'clock format survives a new provider container'`, `'clock format syncs across devices'` (`SyncedPreferenceKeys.isSynced('clock_format_v1')` is true), widget: `'ClockFormatScope makes TimeOfDay.format use 24 hours'` (platform 12 h, setting 24 h, `TimeOfDay(hour: 18, minute: 5).format(context)` renders `18:05`).
- [x] **Step 2: Run → FAIL.** **Step 3: Implement**, then the sweep. **Step 4:** `~/flutter-3.44/bin/flutter test test/core test/features/settings test/features/analytics test/features/fasting test/features/dashboard test/features/workouts` → pass; `grep -rn "HH:mm\|h:mm\|\.jm()\|\.Hm()" lib --include='*.dart'` → only `clock_format.dart`, `clock_text.dart` and the `use24h` branch.
- [x] **Step 5: Commit** — `feat(settings): 12-hour or 24-hour clock across the app`

### Task 21: Optional eating time on food entries (schema 58)

**Files:**
- Create: `lib/features/nutrition/domain/meal_time.dart`, `lib/features/nutrition/presentation/sheets/eaten_at_picker_sheet.dart`, `supabase/migrations/20261208120000_meal_and_weigh_in_times_v58.sql`
- Modify:
  - `lib/data/local/tables.dart`: `FoodEntries.eatenAt` (`dateTime().nullable()`, comment "when it was eaten, if the user said; null = unknown, never guess from loggedAt") and `BodyMeasurements.measuredAt` (`dateTime().nullable()`, used by Task 22). One schema step covers both columns.
  - `lib/data/local/database.dart`: `schemaVersion` 58, `if (from < 58)` adds both columns, each guarded by `pragma_table_info`.
  - `lib/features/nutrition/data/nutrition_repository.dart`:
    - the three insert methods (lines ~570, ~690, ~756) take `DateTime? eatenAt`;
    - `updateEntry` takes `DateTime? eatenAt, bool clearEatenAt = false`;
    - the diary query (line ~557) orders by `coalesce(eaten_at, logged_at)`;
    - add the two methods below.
  - `lib/features/nutrition/presentation/sheets/log_entry_sheet.dart`: `TimeOfDay? _time` → `DateTime? _eatenAt`. The row is always shown (non-ingredient), labelled "Eaten at", value "Not set" or `formatClockTime`, with " (after midnight)" when its date is after the diary date. Tapping it opens `EatenAtPickerSheet`. `_loggedAtOn` goes: `loggedAt` is left to the repository's clock default. "Add to multiple days" copies get `eatenAtFor` on each day. Every other copy of an entry or meal to another day leaves `eatenAt` empty (D15). The file is already 1740 lines, so the picker UI lives in the new sheet file and this file only shrinks or stays even.
  - Remove `LogTimestampNotifier` / `logTimestampEnabledProvider` (`nutrient_settings_provider.dart`) and their toggle in `lib/features/nutrition/presentation/views/meal_slots_view.dart`.
  - `lib/features/hercul/application/hercul_providers.dart:630` and `nutrition_repository.dart:1566` read `e.eatenAt ?? e.loggedAt`, so their behaviour on old rows is unchanged.
- Regenerate: `database.g.dart`, `drift_schemas/` dump, `test/generated_migrations/`
- Test: `test/features/nutrition/meal_time_test.dart`, `test/features/nutrition/eaten_at_repository_test.dart`, `test/features/nutrition/eaten_at_sheet_test.dart`, `test/meal_and_weigh_in_times_supabase_migration_test.dart` (copy the `weekly_reports_supabase_migration_test.dart` pattern); retarget `test/migration_test.dart` and `test/schema_v2*.dart`.

**Interfaces:**
- Produces:
  - `const int kLateNightRolloverHour = 4;` and `DateTime eatenAtFor({required DateTime diaryDate, required int hour, required int minute})`: a time before 04:00 lands on the next calendar day (`addDays(1)`); otherwise it lands on the diary date.
  - `NutritionRepository.timedEntriesBetween(DateTime from, DateTime to)` → `Future<List<FoodEntryData>>`: non-deleted entries with `eatenAt` in `[from, to)`, ascending by `eatenAt`.
  - `NutritionRepository.datesWithUntimedEntries(Set<String> dateIsos)` → `Future<Set<String>>`.
  - `EatenAtPickerSheet.show(BuildContext context, {required DateTime diaryDate, required DateTime now, DateTime? current})` → `Future<({DateTime? eatenAt})?>`: null = cancelled; `(eatenAt: null)` = "Clear time". When the diary date is today it offers quick choices "Just now", "30 min ago", "1 h ago", "2 h ago", "3 h ago"; on every date it offers "Pick time…" (`showTimePicker`, then `eatenAtFor`).
  - Migration SQL, exactly: `alter table public.food_entries add column if not exists eaten_at timestamptz;` and `alter table public.body_measurements add column if not exists measured_at timestamptz;`

- [x] **Step 1: Failing tests**

```dart
test('a time before 04:00 lands on the next calendar day', () {
  expect(eatenAtFor(diaryDate: DateTime(2026, 12, 8), hour: 0, minute: 30), DateTime(2026, 12, 9, 0, 30));
});
test('04:00 and later stay on the diary day', ...);
test('eating time round-trips and loggedAt stays the logging time', ...); // clock 21:00, eatenAt 18:30 → loggedAt 21:00
test('clearEatenAt removes the time', ...);
test('the diary orders by eating time when it is set', ...);
test('timedEntriesBetween returns only timed, non-deleted entries in range', ...);
test('datesWithUntimedEntries finds days with untimed food', ...);
testWidgets('the food sheet always offers Eaten at, set to Not set', ...);
testWidgets('Just now sets the eating time to the clock', ...);
testWidgets('picking 00:30 on yesterday\'s diary stores today 00:30', ...);
test('the v58 migration adds eaten_at and measured_at', ...); // SQL text test
```
Migration: in `test/migration_test.dart` add a replay from the newest fixture to v58 that asserts both columns exist.

- [x] **Step 2: Run → FAIL.** **Step 3: Implement**, codegen (`~/flutter-3.44/bin/dart run build_runner build --delete-conflicting-outputs`), schema dump and generate (CLAUDE.md).
- [x] **Step 4: Verify** — `~/flutter-3.44/bin/flutter test test/features/nutrition test/features/hercul test/sync test/migration_test.dart test/meal_and_weigh_in_times_supabase_migration_test.dart` plus the `test/schema_v2*.dart` files → pass. `test/sync/supabase_sync_parity_test.dart` must pass: it compares drift columns with the migrations.
- [x] **Step 5: Commit** — `feat(nutrition): optional eating time on food entries (schema 58)`

### Task 22: Weigh-in time

**Files:**
- Create: `lib/features/measurements/domain/weigh_in.dart`, `lib/features/measurements/presentation/weigh_in_extras.dart` (keeps `weight_picker_sheet.dart`, 588 lines, under 600)
- Modify:
  - `MeasurementsRepository.logMeasurement`: adds `DateTime? measuredAt`, written on insert and on the same-day update; null writes null, because a new value without a time is a new, untimed weigh-in.
  - `lib/features/measurements/application/log_bodyweight.dart`.
  - `lib/features/measurements/presentation/weight_picker_sheet.dart`: returns `WeighInInput?`; shows `WeighInExtras` under the dial.
  - `quick_log_weight.dart` and `metric_detail_view.dart:526` (the two callers).
  - `lib/features/health/application/health_weight_sync.dart`: `healthWeightsToImport` returns `Map<String, ({double kg, DateTime at})>`, and the import passes `measuredAt: at`.
- Test: `test/features/measurements/weigh_in_test.dart`; update `test/features/measurements/log_bodyweight_test.dart`, `test/weight_picker_sheet_test.dart` and the health weight sync test (grep `healthWeightsToImport` in `test/`).

**Interfaces:**
- Produces:
  - `class WeighInInput { const WeighInInput({required double kg, required DateTime measuredAt, String? scalePhotoPath, String? bodyPhotoPath, String bodyPose = 'front'}); }` (pure Dart; photo paths are image-picker temp files used by Task 23)
  - `DateTime resolveWeighInTime({required DateTime now, required int hour, required int minute})`: today at that time, or yesterday (`addDays(-1)`) when that is later than `now`.
  - `Future<WeighInSaveResult> logBodyweight(WidgetRef ref, WeighInInput input)`: `dateIso` from `input.measuredAt`, Health mirror `writeWeightToHealth(kg:, at: input.measuredAt)`. `class WeighInSaveResult { final int photosFailed; }` (0 until Task 23).
  - `WeighInExtras`: a "Weighed at" row (default the clock's now, `formatClockTime`, tap → `showTimePicker` → `resolveWeighInTime`) and, from Task 23, the photo slots.

- [x] **Step 1: Failing tests** — `'a weigh-in time later than now means yesterday'` (now 00:10, picked 23:50 → yesterday 23:50, row `dateIso` yesterday), `'a weigh-in stores its time and mirrors it to Health at that time'`, `'re-logging the same day replaces the value and the time'`, `'a weight without a time stores null and does not crash'` (profile path), `'a Health weight keeps the sample time'`.
- [x] **Steps 2–4** (`test/features/measurements test/features/health test/weight_picker_sheet_test.dart`). **Step 5: Commit** — `feat(measurements): weigh-ins carry the time they were taken`

### Task 23: Two optional weigh-in photos (scale, body)

**Files:**
- Modify:
  - `weigh_in_extras.dart`: two slots, "Scale" and "Body", the latter with a segmented Front / Side / Back, default Front. Each slot: camera or gallery choice, then `pickOrExplain(notices, () => ImagePicker().pickImage(source:, maxWidth: 1024, maxHeight: 1024, imageQuality: 85))` as in `measurements_view.dart`, a thumbnail and a remove button.
  - `log_bodyweight.dart`: after the measurement, each given photo goes through `LocalPhotoStore.savePickedPhoto(File(path), folder: LocalPhotoStore.progressPhotosFolder)` and `addPhoto(dateIso:, pose:, filePath:, notes: 'weigh-in')`. A failed photo increments `photosFailed` and never undoes the weigh-in; the caller shows `AppNotice` "Weight saved; a photo could not be saved."
  - `MeasurementsRepository`, as in the interfaces below.
  - `metric_detail_view.dart`: a bodyweight row with a scale photo shows a small photo icon that opens it full screen. Add one widget call there, not a block of code.
- Test: `test/features/measurements/weigh_in_photos_test.dart`

**Interfaces:**
- Produces, on `MeasurementsRepository`:
  - `static const scalePose = 'scale'`.
  - `getRecentPhotos` and `watchPhotos(pose: null)` exclude `scalePose`. These feed `body_fat_ai_dialog.dart`, `dream_physique_view.dart` and the gallery.
  - `Future<void> replaceScalePhoto({required String dateIso, required String filePath})`: one scale photo per day; the previous row and file are deleted.
  - `Stream<Map<String, String>> watchScalePhotoPaths()`: `dateIso` → `filePath`.
  - `deleteMeasurement(id)` on a `bodyweight` row also deletes that day's scale photo (row and file). Body photos stay in the gallery.

- [x] **Step 1: Failing tests** — `'a weigh-in with both photos stores a scale photo and a front photo for that day'`, `'recent photos for AI never include scale photos'`, `'the gallery without a pose leaves out scale photos'`, `'a second scale photo the same day replaces the first'`, `'deleting a weigh-in deletes its scale photo and keeps the body photo'`, `'a failing photo save keeps the weigh-in and reports it'`. Use real temp files under a test `documentsDirectory` (`LocalPhotoStore.savePickedPhoto` takes one).
- [x] **Steps 2–4** (`test/features/measurements test/features/profile`). **Step 5: Commit** — `feat(measurements): optional scale and body photos on a weigh-in`

### Task 24: Fasts, meals and weigh-ins read together

**Files:**
- Create: `lib/features/measurements/domain/weigh_in_context.dart`, `lib/features/fasting/domain/food_free_window.dart`, `lib/features/measurements/application/weigh_in_providers.dart`, `lib/features/measurements/presentation/weigh_in_context_label.dart` (7 top-level files in that folder; 8 would force the views/sheets split)
- Modify: `lib/features/fasting/application/fasting_providers.dart` (`foodFreeWindowProvider`), `lib/features/fasting/presentation/widgets/fasting_history.dart` (session detail rows), `metric_detail_view.dart` (one `WeighInContextLabel` per bodyweight row)
- Test: `test/features/measurements/weigh_in_context_test.dart`, `test/features/fasting/food_free_window_test.dart`

**Interfaces:**
- Consumes: `timedEntriesBetween`, `datesWithUntimedEntries` (Task 21); `measuredAt` (Task 22); `FastingRepository.history()` plus `activeSession()`
- Produces:
  - `typedef FastSpan = ({DateTime start, DateTime? end});` (in `food_free_window.dart`)
  - `const double kFastedWeighInMinHours = 8;` (heuristic: an overnight fast)
  - `enum WeighInState { fasted, fed, unknown }`
  - `class WeighInContext { WeighInState state; Duration? intoFast; Duration? sinceLastMeal; }`
  - `WeighInContext assessWeighIn({required DateTime measuredAt, required List<DateTime> timedMeals, required bool hasUntimedFoodNearby, required List<FastSpan> fasts, required DateTime now})`, rules in order:
    1. inside a fast (`start ≤ measuredAt < (end ?? now)`) → fasted, `intoFast`;
    2. last timed meal in the 24 h before is < 8 h before → fed, `sinceLastMeal`;
    3. last timed meal ≥ 8 h before and `hasUntimedFoodNearby` false → fasted, `sinceLastMeal`;
    4. otherwise unknown.

    `hasUntimedFoodNearby` = untimed entries on the weigh-in's day or the day before.
  - `class FoodFreeWindow { DateTime? lastMealBefore; DateTime? firstMealAfter; Duration? withoutFood; bool isLowerBound; int mealsDuringFast; Duration loggedFast; }`
  - `FoodFreeWindow computeFoodFreeWindow({required FastSpan fast, required List<DateTime> timedMeals, required DateTime now})`:
    - `lastMealBefore` = latest meal in `[start − 24 h, start]`;
    - `firstMealAfter` = earliest meal after `start`, within 72 h;
    - `withoutFood = firstMealAfter − (lastMealBefore ?? start)`, with `isLowerBound` when `lastMealBefore` is null, and null when there is no meal after;
    - `mealsDuringFast` = meals in `(start, end ?? now)`;
    - `loggedFast = (end ?? now) − start`.

    Untimed entries never count.
  - `weighInContextProvider`: `FutureProvider.autoDispose.family<WeighInContext, DateTime>`.
  - `foodFreeWindowProvider`: `FutureProvider.autoDispose.family<FoodFreeWindow, FastSpan>`.
  - Label copy:
    - fasted inside a fast → "14:00 · Fasted · 19 h into your fast";
    - fasted by meal gap → "07:12 · Fasted · 11 h since food";
    - fed → "18:40 · 2 h after food";
    - unknown → the time only;
    - no `measuredAt` → nothing.
  - Fast detail rows: "Last meal before", "First meal after", "Without food" ("23 h 15 min", or "At least 23 h" when `isLowerBound`), "Eaten during the fast" (only when > 0). Footnote: "Only meals with an eating time count."

- [x] **Step 1: Failing tests**

```dart
// Founder's example (spec §8): fast 7 Dec 19:00 → 8 Dec 15:00, last meal 7 Dec 18:45, weigh-in 8 Dec 14:00, first meal 8 Dec 18:00.
test('the founder example reads as one story', () {
  final ctx = assessWeighIn(measuredAt: d8(14, 0), timedMeals: [d7(18, 45), d8(18, 0)], hasUntimedFoodNearby: false, fasts: [(start: d7(19, 0), end: d8(15, 0))], now: d8(20, 0));
  expect(ctx.state, WeighInState.fasted); expect(ctx.intoFast, const Duration(hours: 19));
  final w = computeFoodFreeWindow(fast: (start: d7(19, 0), end: d8(15, 0)), timedMeals: [d7(18, 45), d8(18, 0)], now: d8(20, 0));
  expect(w.withoutFood, const Duration(hours: 23, minutes: 15)); expect(w.loggedFast, const Duration(hours: 20)); expect(w.isLowerBound, isFalse);
});
test('a weigh-in 3 h after a timed meal is fed', ...);
test('11 h after the last timed meal with no untimed food is fasted', ...);
test('untimed food that day or the day before makes it unknown', ...);   // Review Focus 6
test('no timed meal in 24 h and no fast is unknown', ...);
test('no meal before the fast gives a lower bound from the fast start', ...);
test('a meal inside the fast counts as eaten during the fast', ...);
test('an active fast with no meal after has no food-free length yet', ...);
testWidgets('a bodyweight row without a time shows no context', ...);    // Review Focus 10
```

- [x] **Steps 2–4** (`test/features/measurements test/features/fasting`). **Step 5: Commit** — `feat(measurements): read weigh-ins against fasts and meal times`
- [ ] **Phase 1B close:** full verification. Merge `feature/timeline-times` to master, push.
  - With Supabase access: `npx supabase migration list --remote`, `npx supabase db push --remote --dry-run` (expect only `20261208120000_meal_and_weigh_in_times_v58.sql`), `npx supabase db push --remote --yes`, `migration list --remote` again, and record the result here and in `docs/supabase-migrations.md`.
  - Without access: a founder step in the final report.

---

## Phase 2 — Engine (branch `feature/sleep-intel-engine`)

Everything in this phase is pure Dart under `lib/features/sleep/domain/intelligence/`, tested under `test/features/sleep/intelligence/`. Create `test/features/sleep/intelligence/fixtures.dart` in Task 7 with `List<NightFeatures> syntheticNights({required int count, required String endIso, int seed = 7, double hrMean = 52, double hrSd = 2, double hrvMs = 60, double sleepMin = 450, String source = 'watch', HrvMethod method = HrvMethod.sdnn})` (deterministic `Random(seed)`, normal noise via Box–Muller), and reuse it everywhere.

### Task 6: Parameters, robust statistics, circular time

**Files:**
- Create: `intelligence/intelligence_params.dart`, `intelligence/robust_stats.dart`, `intelligence/circular_time.dart`
- Test: `robust_stats_test.dart`, `circular_time_test.dart`

**Interfaces:**
- Produces:
  - `abstract final class SleepIntelligenceParams` with exactly: `baselineNights = 28`, `minBaselineNights = 14`, `deviationZ = 1.5`, `madFloors = {SleepMetric.totalSleep: 15.0, awake: 5.0, sleepingHr: 1.0, lowestHr: 1.0, hrv: 0.04, respRate: 0.3, spo2: 0.5, temperature: 0.1}` (declare `SleepMetric` here: `enum SleepMetric { totalSleep, awake, sleepingHr, lowestHr, hrv, respRate, spo2, temperature }`, hrv measured in ln-ms), `hrvRollingNights = 7`, `hrvMinRollingNights = 5`, `hrvBaselineNights = 60`, `hrvMinBaselineNights = 21`, `hrvBandSd = 0.5`, `cvNarrowRatio = 0.75`, `cvUnstableRatio = 1.5`, `strainMinSystems = 2`, `persistenceWindow = 3`, `persistenceMinNights = 2`, `debtDecay = 0.85`, `debtWindowNights = 14`, `sriWindowDays = 14`, `sriMinPairs = 5`, `rhythmMinNights = 5`, `jetlagWindowNights = 28`, `jetlagMinFree = 2`, `jetlagMinWork = 3`, `lateSessionHours = 4.0`, `hardSessionRpe = 8`, `hardSetRpeX10 = 80`, `hardSetsForHardSession = 6`, `heavyLowerBodySets = 6`, `alcoholGrams = 14.0`, `lateCaffeineMg = 50.0`, `heavyDinnerMinKcal = 700.0`, `highCarbDinnerMinG = 80.0`, `highFatDinnerMinG = 35.0`, `highSodiumMinMg = 3000.0`, `minNormDays = 14`, `patternLookbackNights = 120`, `patternMinWith = 4`, `patternMinWithout = 8`, `patternMinEffectMads = 0.5`, `patternPermutations = 999`, `patternSeed = 20261208`, `patternFdrQ = 0.10`, `patternMinConsistency = 0.6`, `patternConsistentWith = 8`, `patternConsistentShare = 0.7`, `trialNights = 10`, `outlookFromHour = 15`, `outlookLatencyMin = 15`, `outlookMaxDebtRepayHours = 1.0`, `caffeineCutoffHoursBeforeBed = 9`, `lateMealHours = 3.0` (Chung 2020, weak evidence), `lateMealLookbackHours = 18`. Each with a one-line `///` saying heuristic or the source from spec §2.
  - `double median(List<double> v)`, `double mad(List<double> v)` (unscaled), `double percentile(List<double> v, double p)` (linear interpolation, p in [0, 1]); all throw `ArgumentError` on empty input.
  - `class RobustBaseline { const RobustBaseline({required double median, required double mad, required int n}); factory RobustBaseline.of(List<double> values); double z(double x, {required double madFloor}); ({double low, double high}) usualRange({required double madFloor}); }` (formulas in spec §4).
  - `int minuteOfDay(DateTime t)`, `double circularMeanMinutes(List<int> m)` (result in [0, 1440)), `double circularSdMinutes(List<int> m)`, `int circularDiffMinutes(int a, int b)` (signed, [−720, 720)), `int midpointMinuteOfDay(DateTime start, DateTime end)` (D14).

- [x] **Step 1: Failing tests**

```dart
expect(median([3, 1, 2]), 2);  expect(median([1, 2, 3, 4]), 2.5);
expect(mad([1, 2, 3, 4, 100]), 1.0);
expect(RobustBaseline.of([50, 51, 52, 53, 54]).z(56, madFloor: 1.0), closeTo(2.698, 0.001));
expect(RobustBaseline.of([50, 50, 50]).z(51, madFloor: 1.0), closeTo(0.6745, 1e-4)); // floor used
expect(circularMeanMinutes([1430, 10]), anyOf(closeTo(0, 0.5), closeTo(1440, 0.5)));
expect(circularDiffMinutes(10, 1430), 20);
expect(circularSdMinutes([600, 600, 600]), closeTo(0, 1e-6));
expect(circularSdMinutes([1380, 60]), closeTo(60, 3));
test('a day sleep from 08:00 to 15:00 has its midpoint at 11:30', ...); // Review Focus 3
```

- [x] **Steps 2–4.** **Step 5: Commit** — `feat(sleep): robust statistics and circular time for sleep intelligence`

### Task 7: Night features and deviations from your normal

**Files:**
- Modify: `lib/features/sleep/domain/sleep_record.dart` (add `final bool isManual` default false, in `==`/`hashCode`/`copyWith`), `lib/features/sleep/data/sleep_repository.dart` (`_buildRecordFromSamples` sets `isManual` when a `SleepKinds.manual` sample exists)
- Create: `intelligence/night_features.dart`, `intelligence/metric_deviation.dart`, `test/features/sleep/intelligence/fixtures.dart`
- Test: `metric_deviation_test.dart`

**Interfaces:**
- Consumes: `SleepRecord`, `NightBiometrics`, `RobustBaseline`, `SleepIntelligenceParams`
- Produces:
  - `class NightFeatures` with `String dateIso; bool isManual; double totalSleepMin; DateTime? bedtime; DateTime? wakeTime; double? awakeMin; double? deepMin; double? remMin; double? lightMin; NightBiometrics? vitals;` and getters `double? get lnHrv`, `int? get midpointMinute`, `double? valueOf(SleepMetric m)`.
  - `List<NightFeatures> joinNights(List<SleepRecord> records, Map<String, NightBiometrics> vitals)` ascending by `dateIso`; manual nights get no vitals.
  - `enum DeviationStatus { calibrating, missing, normal, high, low }`
  - `class MetricDeviation { SleepMetric metric; double? value; RobustBaseline? baseline; double? z; DeviationStatus status; int nightsUntilReady; ({double low, double high})? usualRange; }`
  - `List<MetricDeviation> deviationsFor(NightFeatures night, List<NightFeatures> earlier, {Set<String> excludeDates = const {}})`: the history per metric is the newest 28 earlier nights with a value, and for vitals only nights with the same source for that signal (heart rate: `source`; HRV: `hrvSource` and `hrvMethod`; breathing: `respSource`; SpO₂: `spo2Source`; temperature: `tempSource` and `tempKind`) (D17). `excludeDates` = nights tagged `unwell` or `travel` (the caller passes them).

- [x] **Step 1: Failing tests** — `'needs 14 earlier nights before judging a metric'` (13 → calibrating, `nightsUntilReady == 1`), `'sleeping heart rate well above usual is high'`, `'a new device starts its own baseline'` (28 nights 'watchA', tonight 'ringB' → sleepingHr calibrating, totalSleep still judged), `'sdnn and rmssd never share a baseline'`, `'a missing value is missing, not normal'`, `'a manual night is judged on duration only'` (Review Focus 4), `'unwell nights are left out of the baseline'`.
- [x] **Steps 2–4.** **Step 5: Commit** — `feat(sleep): compare each night with the user's own normal`

### Task 8: Rhythm and sleep debt

**Files:**
- Create: `intelligence/sleep_rhythm.dart`, `intelligence/sleep_debt.dart`
- Test: `sleep_rhythm_test.dart`, `sleep_debt_test.dart`

**Interfaces:**
- Produces:
  - `class SleepRhythm { double? sri; int sriPairs; double? bedtimeSdMin; double? wakeSdMin; int? usualBedtimeMinute; int? usualMidpointMinute; double? weekendShiftMin; int freeNights; int workNights; }`
  - `SleepRhythm computeRhythm(List<NightFeatures> nights, {required String asOfIso})`. SRI and weekend shift exactly as spec §4; bedtime/wake SD = circular SD over the last 14 nights with times (≥5). Nights without times are skipped.
  - `class SleepDebtResult { double debtHours; double debtHoursWeekAgo; List<({String dateIso, double debtHours})> series; int missingNights; double? freeDayAverageHours; }`
  - `SleepDebtResult computeSleepDebt(List<NightFeatures> nights, {required double needHours, required String asOfIso})`, recursion in spec §4. `freeDayAverageHours` = mean total sleep of Sat/Sun nights in the last 28 (≥2). `debtHoursWeekAgo` = the same recursion as of seven nights earlier, over its own 14-night window.

- [x] **Step 1: Failing tests**

```dart
test('identical 23:00-07:00 nights give SRI 100', ...);
test('SRI needs five observed day pairs', ...); // 4 → null
test('SRI survives a daylight-saving change', ...); // nights across 2026-03-29, same wall times → 100
test('alternating 23:00 and 03:00 bedtimes lower SRI below 80', ...);
test('weekend shift is the midpoint difference between weekend and weekday nights', ...); // weekdays 23-07, weekends 01-10 → 150 min
test('a night at need adds no debt', ...);
test('seven nights one hour short build 4.53 hours of debt', () {
  expect(r.debtHours, closeTo(4.53, 0.01));
});
test('one long night does not erase a week of debt', ...); // +10 h night with need 8 → debt > 1.5
test('a missing night only decays the debt', ...); // missingNights == 1
test('a manual night without times still counts for debt', ...);
```

- [x] **Steps 2–4.** **Step 5: Commit** — `feat(sleep): sleep regularity, weekend shift and decaying sleep debt`

### Task 9: Day exposures (what happened before each night)

**Files:**
- Create: `intelligence/day_exposure.dart`
- Test: `day_exposure_test.dart`

**Interfaces:**
- Consumes: `SleepTag` (Task 5), params
- Produces:
  - `enum ExposureGroup { training, food, body, tag }`
  - `enum DayExposure` with `label`, `group` and `phrase` (used in "nights after …"): `trainingDay('Training day', training, 'training')`, `restDay('Rest day', training, 'rest days')`, `lateSession('Late session', training, 'sessions that ended within 4 h of bed')`, `hardSession('Hard session', training, 'hard sessions')`, `heavyLowerBody('Heavy leg day', training, 'heavy squat, hinge or lunge work')`, `highVolume('High volume', training, 'high-volume sessions')`, `alcohol('Alcohol', food, 'alcohol')`, `lateCaffeine('Late caffeine', food, 'caffeine late in the day')`, `heavyDinner('Big dinner', food, 'big dinners')`, `highCarbDinner('High-carb dinner', food, 'high-carb dinners')`, `highFatDinner('High-fat dinner', food, 'high-fat dinners')`, `highSodium('Salty day', food, 'high-sodium days')`, `lowCalorieDay('Low-calorie day', food, 'low-calorie days')`, `fastingOvernight('Fasting overnight', food, 'overnight fasts')`, `highSteps('Very active day', body, 'very active days')`, `lutealPhase('Luteal phase', body, 'luteal-phase nights')`, `lateMeal('Late meal', food, 'late meals')`, `stress('Stressful day', tag, 'stressful days')`, `travel('Travel', tag, 'travel days')`, `unwell('Felt off', tag, 'days you felt off')`.
  - `class SessionSummary { DateTime start; DateTime end; int? sessionRpe; double tonnageKg; int hardSets; int lowerBodyCompoundSets; }`
  - `class FoodDaySummary { double kcal; double dinnerKcal; double dinnerCarbsG; double dinnerFatG; double sodiumMg; double alcoholG; double lateCaffeineMg; DateTime? lastMealAt; }` (dinner = `dinner` + `snack` slots. Late caffeine = caffeine of entries with an eating time at or after `bedtime − caffeineCutoffHoursBeforeBed`, plus caffeine of **untimed** entries in the dinner and snack slots. `lastMealAt` = the latest eating time in `(bedtime − lateMealLookbackHours, bedtime]`, null when no entry has one: Task 21, spec §8)
  - `class DayInputs { String nightIso; DateTime? bedtime; List<SessionSummary> sessions; FoodDaySummary? food; bool fastingOvernight; double? steps; String? cyclePhase; Set<SleepTag> tags; }`. `bedtime` = that night's bedtime, or the usual bedtime when the night has not happened yet.
  - `class PersonalNorms { double? dinnerKcalP75, dinnerCarbsP75, dinnerFatP75, sodiumP75, kcalP25, tonnageP75, stepsP75; }`; `PersonalNorms personalNorms(List<DayInputs> history)` (each needs `minNormDays` days with that input).
  - `Set<DayExposure> exposuresFor(DayInputs day, PersonalNorms norms)` with the rules: lateSession = a session ending < 4 h before `bedtime`; hardSession = `sessionRpe ≥ 8` or `hardSets ≥ 6`; heavyLowerBody = `lowerBodyCompoundSets ≥ 6`; highVolume = tonnage ≥ P75; alcohol = `alcoholG ≥ 14`; lateCaffeine = `lateCaffeineMg ≥ 50`; lateMeal = `lastMealAt` within `lateMealHours` before `bedtime` (or the tag); heavyDinner / highCarbDinner / highFatDinner / highSodium = ≥ P75 **and** ≥ the absolute minimum; lowCalorieDay = `0 < kcal ≤ P25`; highSteps = steps ≥ P75; lutealPhase = `cyclePhase == 'luteal'`; tags map one-to-one, plus tag `alcohol` → alcohol, `lateCaffeine` → lateCaffeine, `lateWorkout` → lateSession + hardSession; restDay = no session and not tagged `lateWorkout`.

- [x] **Step 1: Failing tests** — one per rule, including `'a session ending 3 h before bed is late, 5 h is not'`, `'threshold exposures stay off until 14 days of history'`, `'a big dinner must clear both the personal P75 and 700 kcal'`, `'the late workout tag counts as late and hard'`, `'a timed meal 2 h before bed is a late meal, 4 h is not'`, `'untimed food is never a late meal'` (Review Focus 6).
- [x] **Steps 2–4.** **Step 5: Commit** — `feat(sleep): classify the day before each night`

### Task 10: HRV trend and overnight strain

**Files:**
- Create: `intelligence/hrv_trend.dart`, `intelligence/strain_assessment.dart`
- Test: `hrv_trend_test.dart`, `strain_assessment_test.dart`

**Interfaces:**
- Consumes: `NightFeatures`, `MetricDeviation`, `DayExposure`
- Produces:
  - `enum HrvTrendStatus { insufficient, withinRange, aboveRange, belowRange, belowRangeNarrowing, belowRangeUnstable }`
  - `class HrvTrend { HrvTrendStatus status; double? rollingMs; double? bandLowMs; double? bandHighMs; double? cv7; double? baselineCv; HrvMethod? method; List<({String dateIso, double? rollingMs})> series; }` (ms = exp of ln values; `series` covers the last 30 nights for the chart)
  - `HrvTrend computeHrvTrend(List<NightFeatures> nights, {required String asOfIso})`, spec §4.
  - `enum StrainLevel { steady, single, strain, persistent }`, `enum StrainSystem { cardiac, respiratory, thermal }`
  - `class StrainAssessment { StrainLevel level; Set<StrainSystem> systems; int strainNightsInWindow; List<MetricDeviation> drivers; Set<DayExposure> possibleContributors; }`
  - `StrainAssessment assessStrain({required List<MetricDeviation> tonight, required List<List<MetricDeviation>> previousNights, required Set<DayExposure> dayBefore})`. `previousNights` = the 2 nights before, newest first. `possibleContributors` = `dayBefore` ∩ {alcohol, lateSession, hardSession, heavyLowerBody, highVolume, heavyDinner, highSodium, lateCaffeine, lateMeal, lutealPhase, stress, travel, unwell}.

- [x] **Step 1: Failing tests** — HRV: `'needs 5 of the last 7 nights'`, `'needs 21 baseline nights'`, `'a week above the band is aboveRange'`, `'below the band with a narrower spread is belowRangeNarrowing'`, `'below the band with a wider spread is belowRangeUnstable'`, `'a change of HRV source restarts the trend'` (Review Focus 1). Strain: `'one high metric is single'`, `'higher heart rate and higher temperature is strain'`, `'two strain nights of three is persistent'`, `'calibrating metrics never count'`, `'alcohol the evening before is a possible contributor'`.
- [x] **Steps 2–4.** **Step 5: Commit** — `feat(sleep): HRV trend and multi-signal overnight strain`

### Task 11: Personal patterns

**Files:**
- Create: `intelligence/pattern_stats.dart`, `intelligence/personal_patterns.dart`
- Test: `pattern_stats_test.dart`, `personal_patterns_test.dart`

**Interfaces:**
- Consumes: `NightFeatures`, `DayExposure`, `median`, `mad`, `circularMeanMinutes`, `circularDiffMinutes`
- Produces:
  - `double permutationPValue(List<double> a, List<double> b, {required int permutations, required int seed})`: two-sided on |median(a) − median(b)|, `(hits + 1) / (permutations + 1)`, `Random(seed)` shuffles.
  - `List<bool> benjaminiHochberg(List<double> p, {required double q})`: true = discovery, same order as input.
  - `enum PatternOutcome` with `label`, `unit`, `higherIsBetter`, `isEstimate`: `totalSleep('total sleep', 'min', true, false)`, `awake('time awake', 'min', false, false)`, `deep('deep sleep', 'min', true, true)`, `rem('REM sleep', 'min', true, true)`, `sleepingHr('sleeping heart rate', 'bpm', false, false)`, `hrv('HRV', 'ms', true, false)`, `bedtime('bedtime', 'min', false, false)` (D13).
  - `enum PatternStrength { emerging, consistent }`
  - `class PersonalPattern { DayExposure exposure; PatternOutcome outcome; int nWith; int nWithout; double medianWith; double medianWithout; double delta; double effectMads; double consistency; int nOnEffectSide; double pValue; PatternStrength strength; bool get isWorse; }`
  - `List<PersonalPattern> findPersonalPatterns({required List<NightFeatures> nights, required Map<String, Set<DayExposure>> exposuresByNight, required String asOfIso})`, spec §4, sorted by `|effectMads|` descending. Vitals outcomes use only nights from the dominant source in the window; `bedtime` outcome = `circularDiffMinutes(bedtime, circular mean bedtime of the window)`; HRV compared in ms.

- [x] **Step 1: Failing tests**

```dart
test('permutation p is small for clearly separated groups', ...); // < 0.01
test('permutation p is large for identical distributions', ...);   // > 0.5
test('benjamini-hochberg keeps the right discoveries', () {
  expect(benjaminiHochberg([0.001, 0.02, 0.04, 0.3], q: 0.1), [true, true, true, false]);
});
test('alcohol nights show a higher sleeping heart rate', () {
  // 90 nights, hr noise sd 2; 12 alcohol nights +6 bpm
  final p = patterns.firstWhere((p) => p.exposure == DayExposure.alcohol && p.outcome == PatternOutcome.sleepingHr);
  expect(p.delta, closeTo(6, 1.5)); expect(p.isWorse, isTrue);
});
test('late heavy leg days show shorter deep sleep, marked as an estimate', ...);
test('pure noise yields no patterns', ...); // 120 nights, 5 exposures flagged at random, no effects → isEmpty
test('needs 4 exposed and 8 unexposed nights', ...);
test('vitals from a second device are left out', ...);
test('results are identical across runs', ...); // same input twice → same list
```

- [x] **Steps 2–4.** **Step 5: Commit** — `feat(sleep): find the user's own sleep patterns`

### Task 12: Day inputs from the app's own logs + engine providers

**Files:**
- Create: `lib/features/nutrition/domain/alcohol_estimate.dart` (move `_estimateEntryAlcoholGrams` out of `hercul_providers.dart` unchanged in behaviour; hercul calls the new function), `lib/features/sleep/data/day_inputs_repository.dart`, `lib/features/sleep/application/sleep_intelligence_providers.dart`
- Test: `test/features/nutrition/alcohol_estimate_test.dart`, `test/features/sleep/day_inputs_repository_test.dart`, `test/features/sleep/sleep_intelligence_providers_test.dart`

**Interfaces:**
- Consumes: `NutritionRepository.watchEntriesForDate` + `macrosForEntry` (`DailyTotals`, caffeine at `micros['caffeine']` in mg), `NutritionRepository.timedEntriesBetween` (Task 21: eating times; matched by time, not by diary date, so a snack after midnight counts for the night it preceded), `TrainingSnapshot.sets` (`ResolvedSet.session`, `.exercise.movementPattern`, `.set.rpeX10`, `.effectiveKg`), `FastingRepository.history`, steps via a new `Future<Map<String, double>> SleepRepository.stepsByDate(String fromIso)` (`health_samples` kind `steps`), `CycleRepository.predictPhaseFor`, `SleepTagsRepository.allSince`, `NightBiometricsStore.watchSince`
- Produces:
  - `double estimateAlcoholGrams({required String? microsJson, required String? name, required double kcal, required double proteinG, required double carbsG, required double fatG})`
  - `class DayInputsRepository { Future<List<DayInputs>> forNights(List<String> nightIsos, {required Map<String, DateTime?> bedtimes}); }`. Lower-body compound = `movementPattern` in `{squat, hinge, lunge}`; hard set = `rpeX10 ≥ 80`; a night's day is `nightIso − 1`.
  - Providers: `nightFeaturesProvider` (`StreamProvider<List<NightFeatures>>`, 180 nights), `dayExposuresProvider` (`FutureProvider<Map<String, Set<DayExposure>>>`, keyed by night, norms from the same 180 days), `personalPatternsProvider` (`FutureProvider<List<PersonalPattern>>`, computed with `Isolate.run`).

- [x] **Step 1: Failing tests** — `'alcohol estimate keeps today\'s behaviour'` (pin before moving: explicit `alcohol` micro of 20 g → 20; "Lager" by name with its kcal → the current function's value; "Ginger tea" → 0, since `gin` only matches as a whole word), `'dinner and snack slots make the dinner totals'`, `'untimed caffeine in the dinner slot is late caffeine'`, `'coffee eaten at 16:00 before a 23:00 bedtime is late caffeine, at 13:00 it is not'`, `'a snack at 00:30 filed on the next diary day still counts for the night before'`, `'food logged at 23:00 without an eating time never sets lastMealAt'`, `'a squat session ending at 21:30 before a 23:00 bedtime is late and heavy lower body'`, `'a fast running past bedtime is an overnight fast'`, `'tags reach the exposures'`, provider: `'patterns refresh when a night is written'`.
- [x] **Steps 2–4** (also run `test/features/hercul`). **Step 5: Commit** — `feat(sleep): build day inputs from training, food, fasting, steps, cycle and tags`

### Task 13: Tonight's outlook

**Files:**
- Create: `intelligence/research_notes.dart`, `intelligence/outlook_suggestions.dart`, `intelligence/tonight_outlook.dart`
- Test: `tonight_outlook_test.dart`

**Interfaces:**
- Consumes: `PersonalPattern`, `SleepDebtResult`, `DayExposure`, usual wake from `wakeByWeekday` (`wake_pattern.dart`)
- Produces:
  - `class ResearchNote { String id; Set<DayExposure> exposures; String text; String source; }` and `const researchNotes` with exactly these texts:
    - `alcohol`: "In studies, alcohol before bed reduced REM sleep even at low doses, and each extra drink came with about 2.5 bpm higher sleeping heart rate and lower HRV." — "Gardiner et al. 2025 meta-analysis; 2026 real-world wearable study"
    - `lateCaffeine`: "Across 24 studies, caffeine cut total sleep by about 45 minutes. A regular coffee needed about 9 hours before bed to leave sleep untouched; a strong pre-workout about 13 hours." — "Gardiner et al. 2023, Sleep Medicine Reviews"
    - `lateSession`, `hardSession`, `heavyLowerBody`: "In almost 15,000 people, hard sessions that ended less than 4 hours before sleep went with later sleep, a higher sleeping heart rate and lower HRV. Sessions that ended 4 or more hours before bed showed no link." — "2025 wearable cohort, 4 million nights"
    - `heavyDinner`, `highCarbDinner`, `highFatDinner`, `lateMeal`: "Eating within 3 hours of bed went with more night-time awakenings in one survey (28% vs 19%). The evidence is weaker than for caffeine or alcohol." — "Chung et al. 2020; 2024 scoping review"
    - `lutealPhase`: "Temperature, resting heart rate and breathing rate usually run higher and HRV lower in the luteal phase, so these nights are compared with that in mind." — "Cycle studies with wearables, >42,000 cycles"
    - id `debt`: "After a week of short sleep, one long night doesn't fully restore you; in lab studies recovery took several nights." — "Van Dongen et al. 2003; Kitamura et al. 2016"
    - id `regularity`: "In UK Biobank, people with more regular sleep timing had lower mortality, independent of how long they slept." — "Windred et al. 2024, 60,977 people"
    - id `strain`: "A higher sleeping heart rate together with lower HRV, faster breathing or warmer skin shows up with heavy training, alcohol, stress, late meals and the start of an illness alike." — "Wearable illness studies; prospective validation" (D12)
  - `class OutlookSuggestion { String id; DayExposure? addresses; String tonight; String nextTime; }` and `List<OutlookSuggestion> suggestionsFor(Set<DayExposure> today, {required DateTime? usualBedtime, required bool use24h})` (times through `clockText`, D11) with exactly:
    - lateSession/hardSession/heavyLowerBody/highVolume (one suggestion): tonight "Give yourself a longer wind-down: dim lights, a warm shower and 20 calm minutes before bed." next "Finish hard or heavy leg sessions at least 4 hours before bed."
    - alcohol: tonight "Switch to water now and leave 3 hours between your last drink and bed." next "Keep drinks earlier in the evening, and skip them before hard training days."
    - lateCaffeine: tonight "No more caffeine today." next "Set your caffeine cut-off at {HH:MM}." ({usual bedtime − 9 h}; "about 9 hours before bed" when unknown)
    - heavyDinner/highCarbDinner/highFatDinner/lateMeal (one): tonight "Keep the rest of the evening light and leave 2–3 hours before lying down." next "Move the biggest meal earlier in the day."
    - highSodium: tonight "Have a glass of water now rather than a lot right before bed." next "Spread salty food across the day."
    - lowCalorieDay: tonight "If you're hungry at bedtime, a small protein snack beats lying awake hungry." next "Keep some of the day's food for the evening."
    - stress: tonight "Write tomorrow's list down and take 20 screen-free minutes before bed." next "Plan a wind-down slot on busy days."
    - travel: tonight "Keep the room dark and cool." next "Get outdoor light early tomorrow morning."
    - unwell: tonight "Prioritise sleep tonight." next "Keep tomorrow's training easy."
  - `class TonightOutlook { Set<DayExposure> exposuresToday; List<PersonalPattern> expected; List<ResearchNote> research; DateTime? suggestedBedtime; double debtHours; List<OutlookSuggestion> suggestions; bool get isEmpty; }`
  - `TonightOutlook buildTonightOutlook({required Set<DayExposure> exposuresToday, required List<PersonalPattern> patterns, required SleepDebtResult debt, required double needHours, required DateTime? usualWakeTomorrow, required DateTime? usualBedtime, required bool use24h})`: `expected` = worse-direction patterns for today's exposures, top 3 by `|effectMads|`; `research` = notes for today's exposures without a personal pattern; bedtime per spec §4 (null when the usual wake is unknown).

- [x] **Step 1: Failing tests** — `'expected effects come from today\'s exposures only'`, `'better-direction patterns are not warnings'`, `'research notes stand in until a personal pattern exists'`, `'suggested bedtime covers need plus at most one hour of debt'` (wake 07:00, need 8 h, debt 3 h → 21:45), `'caffeine cut-off is nine hours before the usual bedtime'`, `'a quiet day gives an empty outlook'`.
- [x] **Steps 2–4.** **Step 5: Commit** — `feat(sleep): tonight's outlook with suggestions`

### Task 14: Insights, copy and the claim guard

**Files:**
- Create: `intelligence/sleep_claim_guard.dart`, `intelligence/sleep_insight.dart`, `intelligence/sleep_insight_composer.dart`, `intelligence/sleep_intelligence_report.dart`
- Modify: `sleep_intelligence_providers.dart` (add `sleepIntelligenceProvider`)
- Test: `sleep_claim_guard_test.dart`, `sleep_insight_composer_test.dart`

**Interfaces:**
- Consumes: everything in Tasks 6–13; `CausalLanguageGuard` (`lib/features/weekly_report/domain/causal_language_guard.dart`)
- Produces:
  - `abstract final class SleepClaimGuard { static const List<String> patterns; static String? firstViolation(Iterable<String> texts); }`. Patterns (case-insensitive, word boundaries): `you have`, `you(?:'re| are) (?:sick|ill|getting sick)`, `diagnos\w*`, `detected`, `proves?`, `guarantee\w*`, `apnea`, `covid`, `infection`, `disorder`, `disease`, `overtraining syndrome`, `burnout`, `\d+\s?% (?:chance|probability|risk)`.
  - `enum InsightKind { strain, lastNight, debt, hrvTrend, pattern, rhythm, calibrating }`, `enum InsightCertainty { measured, pattern, possibility }`
  - `class SleepInsight { String id; InsightKind kind; InsightCertainty certainty; int priority; String title; String body; List<String> evidence; String? suggestion; ResearchNote? research; DayExposure? trialExposure; }`
  - `List<SleepInsight> composeInsights({required NightFeatures? night, required List<MetricDeviation> deviations, required StrainAssessment strain, required HrvTrend hrv, required SleepRhythm rhythm, required SleepDebtResult debt, required List<PersonalPattern> patterns, required Set<DayExposure> dayBefore, required double needHours, required bool use24h})`, sorted by priority descending. `use24h` comes from the clock-format setting, with the platform value for "System" (D11).
  - `class SleepIntelligenceReport { NightFeatures? night; List<MetricDeviation> deviations; StrainAssessment strain; HrvTrend hrv; SleepRhythm rhythm; SleepDebtResult debt; List<PersonalPattern> patterns; Set<DayExposure> dayBefore; List<SleepInsight> insights; TonightOutlook? outlook; }`
  - `sleepIntelligenceProvider` = `FutureProvider.family<SleepIntelligenceReport, String>` keyed by night `dateIso`. `outlook` only for today's date at or after `outlookFromHour`, from today's exposures so far.

Copy (exact templates; `{}` filled by the composer, numbers rounded: minutes and bpm to integers, hours to 1 decimal):
- strain (priority 90; persistent 100; certainty possibility): title "Your body worked harder overnight"; body "{System list} moved away from your usual together last night." + persistent: " This is night {n} of the last 3." + contributors: " Yesterday: {labels}." + persistent without contributors: " If you also feel run down, it may be the start of a cold; an easy day costs little."; suggestion "Keep today's training easy and protect tonight's sleep."; research `strain`.
- lastNight per high/low metric (70, measured): title "{Metric} ran {high/low}"; body "{value} {unit} vs your usual {low}–{high}."
- debt ≥ 2 h (80; 60 below 2 h but > 0.5 h; measured): title "About {debt} h of sleep debt"; body "Built over the last {14} nights{, up from {weekAgo} h a week ago}."; suggestion "A few nights of 30–45 extra minutes clear it faster than one long lie-in."; research `debt`.
- hrvTrend below* (65, pattern): belowRangeNarrowing body "Your 7-night HRV average is below your normal range and unusually steady. In athletes this often goes with accumulated fatigue."; belowRangeUnstable body "Your 7-night HRV average is below your normal range and swinging more than usual, which often follows late nights, alcohol, travel or getting ill."; belowRange body "Your 7-night HRV average is below your normal range."; suggestion "Consider a lighter few days."; aboveRange (40) body "Your 7-night HRV average is above your normal range, often a sign training is landing well."
- pattern (60; 75 when its exposure is in `dayBefore`; certainty pattern): title "{Exposure label} and your {outcome label}"; body "On your {nWith} nights after {phrase}, your {outcome label} was {|delta|} {unit} {higher/lower, or later/earlier for bedtime} than on your other nights ({nOnEffectSide} of {nWith})." + estimate outcomes: " Stage numbers are estimates."; suggestion = the matching `nextTime` text; `trialExposure` = the exposure when worse.
- rhythm (50, measured): bedtime SD ≥ 45 min: "Your bedtime moved by about ±{sd} min over the last two weeks." suggestion "Keep bedtime within 30 minutes, weekends included."; weekend shift ≥ 60 min: "Your weekend sleep runs {h} h later than on weekdays."; research `regularity`.
- calibrating (10): "Learning your normal: {n} more nights before heart rate, HRV and breathing are judged."

- [x] **Step 1: Failing tests** — `'the guard catches each banned phrase'` (one string per pattern), `'every template passes the claim guard'` (render each kind with fixture data), `'pattern sentences pass the causal language guard'`, `'strain lists yesterday\'s alcohol'`, `'insights are sorted by priority'`, `'a calibrating user gets the calibrating insight and no vitals insights'`, `'a pattern about yesterday outranks other patterns'`.
- [x] **Steps 2–4.** **Step 5: Commit** — `feat(sleep): compose sleep insights with honest wording`
- [x] **Phase 2 close:** full verification, merge `feature/sleep-intel-engine` to master.

---

## Phase 3 — UI and corrections (branch `feature/sleep-intel-ui`)

### Task 15: Personal score and corrected copy

**Files:**
- Modify: `lib/features/sleep/domain/sleep_score_engine.dart`, `lib/features/sleep/domain/sleep_weightlifting_impact.dart`, `lib/features/sleep/presentation/widgets/sleep_weightlifting_impact_card.dart`, `lib/features/sleep/presentation/widgets/sleep_hero_gauge.dart`
- Test: `test/features/sleep/sleep_score_engine_test.dart`, `test/features/sleep/sleep_copy_guard_test.dart`

**Interfaces:**
- Produces:
  - `class SleepScoreContext { double needHours; List<MetricDeviation> deviations; int? usualBedtimeMinute; }`
  - `class ScoreContribution { String label; double points; double max; }`
  - `SleepRecoveryScore` gains `List<ScoreContribution> contributions`.
  - `SleepScoreEngine.calculate(SleepRecord record, {SleepScoreContext? context})`. With context: duration vs need 45; awake time vs usual 15 (z ≤ 0 full, z ≥ 2 zero, linear); bedtime within ±30 min of usual 15 (linear to 0 at 120 min); vitals 15 (mean of sleeping-HR and HRV points, each full at z in the good direction ≤ 0, zero at 2.0 the wrong way); stages vs own baseline 10. A part without data moves its points to duration. Without context: today's formula, new titles.
  - Titles: optimal "Great night", prime "Good night", fair "OK night", deficit "Short on recovery", critical "Rough night". Descriptions without CNS, injury, hormone or clinical wording. The gauge shows "Herculex estimate" and the top 3 contributions as chips.
  - `SleepWeightliftingImpact`: user-facing strings drop injury risk, growth hormone, cortisol and clinical wording; percentage values are labelled "estimate".

- [x] **Step 1: Failing tests** — `'a night at need with usual vitals scores at least 90'`, `'missing vitals move their points to duration'`, `'contributions add up to the score'`, `'without context the old scoring still runs'`, `'no sleep string mentions injury, hormones or clinical claims'` (scan `lib/features/sleep/**/*.dart` string literals for `injury`, `growth hormone`, `cortisol`, `clinical`, `deprivation` and `SleepClaimGuard.patterns`; skip `sleep_claim_guard.dart`, D12).
- [x] **Steps 2–4** (also `test/features/dashboard` for the dashboard sleep card). **Step 5: Commit** — `fix(sleep): personal score and honest wording`

### Task 16: Sleep page sections

**Files:**
- Create (`lib/features/sleep/presentation/widgets/`): `sleep_insights_section.dart`, `sleep_tonight_outlook_card.dart`, `sleep_evening_tags_row.dart`, `sleep_vitals_card.dart`, `sleep_hrv_trend_card.dart`, `sleep_rhythm_card.dart`, `sleep_patterns_card.dart`; `presentation/sheets/sleep_vitals_access_sheet.dart`
- Modify: `presentation/views/sleep_tracking_view.dart` (split into `part`s under `views/sleep_tracking_view/` if it nears 600 lines), `presentation/widgets/sleep_stages_breakdown_card.dart` ("Estimated by your device" caption), `lib/features/dashboard/presentation/widgets/sleep_steps_cards.dart` (top insight title as one line)
- Test: `test/features/sleep/sleep_tracking_view_test.dart` (extend), `test/features/sleep/sleep_sections_test.dart`

**Interfaces:**
- Consumes: `sleepIntelligenceProvider(dateIso)`, `sleepTagsForNightProvider`, `HealthNightVitals.requestNightVitalsAccess/hasNightVitalsAccess` through a provider, `SleepGoalSheet.show(freeDayAverageHours: report.debt.freeDayAverageHours)`

Page order: date navigator → hero gauge with contributions → Tonight's outlook (today, from 15:00) → Insights (top 3, "Show all") → Last evening tags (chips; alcohol, late caffeine, late meal and late workout pre-highlighted as "from your log" when the logs show them; tap toggles) → Vitals vs your normal (each metric: value, usual range bar, status; "Learning your normal: n more nights"; "New device: learning it"; or the "Add overnight vitals" card when there is no access) → HRV trend (fl_chart: 30-night rolling line in the band) → Rhythm & debt (SRI, bedtime ±, weekend shift, 14-night debt sparkline) → Your patterns (each: sentence, "n of N nights", emerging/consistent badge, estimate caption, "Try it for 10 nights" from Task 19) → existing stages, trend chart, wake pattern, lifting correlation → footer "Herculex compares you with your own history. It's coaching, not a medical device."

Vitals access sheet: title "See what your nights do to your body", body listing HRV, breathing rate, blood oxygen and wrist temperature, one button "Continue". A refusal closes the sheet and never blocks.

- [x] **Step 1: Failing widget tests** — `'outlook card shows from 15:00 on today only'`, `'insights show at most three until expanded'`, `'tapping a tag saves it for the selected night'`, `'vitals card shows the usual range'`, `'vitals card shows nights left while learning'`, `'no access shows the add vitals card and its sheet has one Continue button'`, `'patterns card shows how many nights back each pattern'`, `'the dashboard sleep card shows the top insight'`.
- [x] **Steps 2–4** (plus `test/permission_wording_guard_test.dart`, `dart run tool/check_structure.dart`). **Step 5: Commit** — `feat(sleep): coaching sections on the sleep page`

### Task 17: Evening outlook notification

**Files:**
- Create: `lib/features/sleep/data/sleep_outlook_notification_scheduler.dart` (modelled on `DailyLogNotificationScheduler`)
- Modify: notification settings model/repository/provider (`sleepOutlookEnabled` default false), the notification settings screen (one switch "Tonight's sleep outlook"), the app-resume hook (where `weekly_report_resume.dart` hooks in) and wherever the application layer calls `runDailySync`, after it returns (reschedule, D16), `lib/features/notifications/application/notification_settings_provider.dart` (`sleepOutlookNotificationSchedulerProvider`)
- Test: `test/features/sleep/sleep_outlook_notification_test.dart`

**Interfaces:**
- Produces: `class SleepOutlookNotificationScheduler { static const channelId = 'sleep_outlook'; static const notifId = 4101; Future<void> reschedule({required bool enabled, required TonightOutlook? outlook, required DateTime? usualBedtime, required DateTime now}); Future<void> cancel(); }`. Fires once today at `usualBedtime − 2 h` (21:00 when unknown); skipped when that time has passed. Title "Tonight's sleep outlook". Body: the first expected pattern's sentence, else "Aim for bed by {HH:MM}.", else "Your sleep outlook for tonight is ready." Tapping opens `AppRoutes.sleep`.

- [x] **Step 1: Failing tests** — `'schedules two hours before the usual bedtime'`, `'falls back to 21:00'`, `'does nothing when disabled or the time has passed'`, `'body uses the first expected pattern'`.
- [x] **Steps 2–4.** **Step 5: Commit** — `feat(sleep): evening outlook notification`
- [ ] **Phase 3 close:** full verification, a device check on the founder's iPhone and an Android phone (vitals import, page renders with real data) if one is reachable, otherwise listed as a founder step in the final report; merge `feature/sleep-intel-ui` to master.

---

## Phase 4 — Herculex AI sleep coach (branch `feature/sleep-coach-ai`)

### Task 18: `sleep_coach` AI kind

**Files:**
- Modify: `supabase/functions/gemini-analyze/index.ts` (route `kind === "sleep_coach"`, budget like `weekly_report`, quota `GEMINI_LIMIT_SLEEP_COACH` default 5/day), `supabase/functions/gemini-analyze/prompts.ts` (prompt), `lib/services/ai/gemini_backend_service.dart` (`generateSleepCoach({required Map<String, dynamic> facts})`, next to `generateWeeklyReportNarrative`; read that method first and mirror it)
- Create: `supabase/functions/gemini-analyze/sleep_coach_guard.ts`, `supabase/functions/gemini-analyze/sleep_coach_test.ts`, `lib/features/sleep/data/sleep_coach_service.dart`, `lib/features/sleep/presentation/widgets/sleep_coach_card.dart`
- Test: `test/features/sleep/sleep_coach_service_test.dart`

**Interfaces:**
- Consumes: `SleepIntelligenceReport` (Task 14)
- Produces:
  - Payload `sleep_coach_v1` (aggregates only, no dates, no food names, no raw samples): `{ need_h, slept_h, debt_h, strain: {level, systems[], contributors[]}, deviations: [{metric, value, usual_low, usual_high, status}], hrv_trend, rhythm: {sri, bedtime_sd_min, weekend_shift_min}, patterns: [{exposure, outcome, n_with, delta, unit, strength}], yesterday: [exposure ids], outlook: {expected: [...], suggested_bedtime_hhmm} }`.
  - Server guard: fields whitelisted; response schema `{ summary: string, tonight: string[] (≤3), next_time: string[] (≤3) }`; every number in the response must appear in the payload; banned phrases = `SleepClaimGuard.patterns` (copied into the guard with a comment pointing at the Dart source); violations → 422 and the app shows "Herculex AI couldn't write this one. Try again."
  - `class SleepCoachService { Future<SleepCoachReply> ask(SleepIntelligenceReport report); }`, `class SleepCoachReply { String summary; List<String> tonight; List<String> nextTime; }`; client re-checks `SleepClaimGuard`.
  - `SleepCoachCard`: button "Ask Herculex AI" (user-triggered), shows the reply under "Herculex AI · based on the numbers above"; reply cached per `dateIso` in memory.

- [x] **Step 1: Failing tests** — Deno: `'rejects a payload field outside the whitelist'`, `'rejects a reply with a number not in the payload'`, `'rejects a reply with a banned phrase'`, `'accepts a valid reply'`. Dart: `'payload carries no dates or food names'`, `'a guard violation becomes a retryable failure'`, `'a server without the sleep_coach kind gives the same retry message, never a crash'` (the function may be deployed after the app).
- [x] **Step 2: Run → FAIL** (`cd supabase/functions && deno test --no-lock --allow-read --allow-env --ignore='**/._*' gemini-analyze/sleep_coach_test.ts`; Dart as usual).
- [x] **Steps 3–4.** **Step 5: Commit** — `feat(sleep): Herculex AI sleep coach`
- [ ] **Deploy (authorized, D9):** with Supabase access, first download the live `gemini-analyze` source (`npx supabase functions download gemini-analyze --project-ref ldzgyzigvbwofbswitrv`) and diff it against the repo. CLAUDE.md: production has held code git didn't.
  - Fold any live-only code into the repo first and record it.
  - Then `npx supabase functions deploy gemini-analyze --project-ref ldzgyzigvbwofbswitrv --use-api`, and check it with `functions list`.
  - Without access: a founder step in the final report. Until the deploy, the card shows the retry message (pinned by the Dart test above).
  - Merge to master and push.

---

## Phase 5 — Trials (branch `feature/sleep-trials`)

### Task 19: "Try it for 10 nights"

**Files:**
- Create: `intelligence/sleep_trial.dart`, `lib/features/sleep/data/sleep_trial_repository.dart`
- Modify: `sleep_patterns_card.dart` and `sleep_tonight_outlook_card.dart` (button), `sleep_insight_composer.dart` (trial insight, priority 85 while running, 95 when done)
- Test: `test/features/sleep/intelligence/sleep_trial_test.dart`, `test/features/sleep/sleep_trial_repository_test.dart`

**Interfaces:**
- Consumes: `PersonalPattern`, `NightFeatures`, exposures by night
- Produces:
  - `class SleepTrial { String id; DayExposure avoid; PatternOutcome outcome; String startIso; int nights; }` (one active trial; prefs key `sleep_trial_v1`, not synced)
  - `enum TrialStatus { running, done, abandoned }`
  - `class TrialResult { TrialStatus status; int nightsDone; int nightsKept; double? medianDuring; double? medianBefore; double? delta; }`
  - `TrialResult evaluateTrial(SleepTrial t, List<NightFeatures> nights, Map<String, Set<DayExposure>> exposuresByNight, {required String asOfIso})`: "before" = the 28 nights before `startIso`; "during" = trial nights where the exposure was avoided; done after `nights` calendar nights; abandoned when fewer than half were kept. Insight copy: running "Trial: no {exposure phrase}, night {n} of 10." done "Over {kept} nights without {phrase}, your {outcome} was {|delta|} {unit} {better/worse, or later/earlier for bedtime} than the 4 weeks before."

- [x] **Step 1: Failing tests** — `'a kept trial reports the change in the outcome'`, `'nights with the exposure don\'t count as kept'`, `'fewer than half kept is abandoned'`, `'one trial at a time'`, `'trial key never syncs'`.
- [x] **Steps 2–4.** **Step 5: Commit** — `feat(sleep): 10-night sleep trials`
- [ ] **Phase 5 close:** full verification, merge to master, update `.planning/STATE.md` (session update, outside the GSD phases), `LESSONS.md`, Todoist project `6j52c7GW2XmMcRXw`.

---

## Phase verification (end of every phase, before merging)

```bash
~/flutter-3.44/bin/dart analyze lib test tool scripts docs > build/analyze.txt 2>&1; grep -c "error -" build/analyze.txt   # expect 0
~/flutter-3.44/bin/flutter test > build/test.txt 2>&1; tr '\r' '\n' < build/test.txt | tail -3                           # compare with the baseline
git restore outputs/
dart run tool/check_structure.dart                                                                                         # no new entries
```

Baseline before this plan (2026-12-07, `e40553c2`): 4443 passed, 9 skipped, 3 failed (`test/widgets/planned_workout_preview_view_test.dart`, red since `e237facc`). Anything else red is ours.
