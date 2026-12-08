# Open items and phone build — Implementation Plan

> **For agentic workers:** implement inline with superpowers:executing-plans (no
> subagents unless the founder asks). Steps use checkbox (`- [ ]`) syntax. This
> file is the state: tick a box when it is done and commit the tick, so a later
> chat can resume from here.

**Goal:** close every open Herculex item that code can close, and put each
finished wave on the founder's iPhone over the internet.

**Architecture:** three waves. A: small fixes, one branch each, then a build.
B: features, each with a short design the founder approves before code. C: items
that wait for a founder decision, key or login.

**Spec:** Todoist project Herculex (`6j52c7GW2XmMcRXw`) and
`.planning/sessions/2026-12-07-NEXT-PROMPTS.md`, which holds the anchors and
traps for the task codes used below (H1, F1, W1b, I1, R1, D1, S1, S2, P2). Its
B1 is done (4473f6c9 installed 2026-12-07).

**Run notes (2026-12-07 chat):** flutter runs from the APFS worktree
`~/AMSSolutions/Herculex-work` (on the SSD `flutter test` dies on `._*` files);
merge and push from the SSD checkout. B2 waits for the founder: `npx supabase
projects list` answers AccessTokenRequiredError.

## Global Constraints

- Repo `/Volumes/PortableSSD/AMSSolutions/Herculex/Herculex`; Flutter is
  `~/flutter-3.44/bin/flutter`. Read its `CLAUDE.md` first.
- `git pull --ff-only` before starting (Martin pushes to master). One branch per
  task, failing test first, merge to master, push.
- `~/flutter-3.44/bin/dart analyze lib test tool scripts docs`: 0 errors.
  `flutter test` no worse than about 4370 pass / 9 skipped; the three failures
  of task A5 are known. `git restore outputs/` afterwards.
- Format only the files you touched. `package:herculex/...` imports.
- A drift schema bump is the five chores in `CLAUDE.md`.
- Never delete the app from the phone, never touch Martin's account, never
  import the founder's own Hevy or Health data.
- The founder is likely on the phone, away from the laptop: ask questions in one
  batch and keep working on unrelated tasks while waiting.

## Review Focus

1. Active workout with the keyboard open: set inputs, rest timer and the hidden
   nav bar still behave; no second Done button.
2. A bottom sheet with Cancel/Save while typing: both stay above the Done bar.
3. A button tapped while the keyboard is open still fires.
4. Showing or hiding the Done bar must not rebuild the app under it (focus and
   typed text survive).
5. Health import run twice, or after Herculex exported the same workout: no
   duplicate session.

---

## Wave A — fixes

### A1: Every keyboard can be closed

Founder, 2026-12-07, on the iPhone with 4473f6c9: any keypad, once open, cannot
be closed (Todoist `6j7PVMGJgJm9x26P`). 53 number-pad fields, no app-wide
dismissal, and iOS number pads have no return key.

**Files:**
- Create: `lib/design_system/components/keyboard_dismisser.dart`
- Modify: `lib/app/app.dart:1250` (the `MaterialApp.router` builder, around
  `child`)
- Test: `test/widgets/keyboard_dismisser_test.dart`

**Interfaces:**
- Produces: `KeyboardDismisser({required bool showDoneBar, required Widget
  child})`; the app passes `showDoneBar: _caps.isIOS`.

A tap on empty space unfocuses. With `showDoneBar` and a keyboard up, a 44 pt
bar with a `Done` button sits on the keyboard, and the child's
`MediaQuery.viewInsets.bottom` grows by 44 so layouts move above it. Keep the
widget tree the same shape with and without the bar.

- [x] Write the failing tests: `a tap on empty space closes the keyboard`; `a
      number field on iPhone gets Done, and Done closes the keyboard`; `content
      moves above the Done bar` (a bottom button ends at or above screen height
      minus keyboard minus 44); `no bar when showDoneBar is false`; `a button
      tapped while typing still gets the tap`; `typed text and focus survive the
      bar appearing`
- [x] Check the active workout screen for its own Done control, so two never
      show
- [x] Run them, see them fail
- [x] Implement and wire into `app.dart`
- [x] Pass the new tests plus `test/widgets/active_workout_keyboard_test.dart`
      and `test/weight_picker_sheet_test.dart`
- [x] Merge and push

### A2: Tapping the current tab scrolls it to the top

Founder, 2026-12-07: at the bottom of Profile, tapping the Profile icon does
nothing.

**Files:**
- Modify: `lib/features/shell/main_scaffold.dart:366` (`HxNavBar.onTap`)
- Modify: `lib/features/dashboard/presentation/dashboard_view.dart:56` (has its
  own `ScrollController`, so the primary one does not reach it)
- Test: `test/widgets/tab_reselect_scroll_test.dart` (the harness in
  `test/widgets/active_workout_keyboard_test.dart` already pumps `MainScaffold`)

**Interfaces:**
- Produces: `mainTabReselectProvider = StateProvider<int>` next to
  `mainTabIndexProvider`, incremented on each re-tap.

Another tab: switch, as today. Same tab: animate `PrimaryScrollController` to 0
(300 ms, `Curves.easeOutCubic`) if it has clients, and bump the provider; the
dashboard listens and scrolls its own controller.

- [x] Failing tests: `tapping the current Profile tab scrolls to the top`,
      the same for the dashboard, and `tapping another tab only switches`
- [x] Implement; check the Nutrition and Workouts tabs scroll up too
- [x] Merge and push

### A3–A5: small ones

- [x] A3: H1, Android widget counts burned calories with the setting off
- [x] A4: F1, flaky gamification test
- [x] A5: three tests in `test/widgets/planned_workout_preview_view_test.dart`
      fail since `e237facc` (Todoist `6j7mHH3Xfw5Q3PcP`). Decide whether the
      test or the app is wrong; Martin may have fixed it already.

### A6: Build and send

- [x] Follow "Build and send over the internet" below
- [ ] Founder confirms A1 and A2 on the phone; complete their Todoist tasks

---

## Wave B — features (design, founder's "ok", then code)

### B1: Import workouts from Apple Health / Health Connect (W1b)

Todoist `6j7m6mGJV6WWp2PP`. Decided: a button, the user sees the list and
confirms. Burned calories already work with the setting on (founder,
2026-12-07). Tell the founder first that Health holds a summary only (type,
time, kcal, distance, heart rate), no exercises or sets.

Recommendation to put to the founder: record the source in the session notes as
the Hevy import does (no schema change, no Supabase migration), reuse its
duplicate rule and Undo, require `HealthService.hasOwnGrant`.

- [x] Short design, founder's ok (plus a one-tap card on Home, their choice)
- [x] Own plan file in `docs/superpowers/plans/`
      (`2026-12-07-health-workout-import.md`)
- [x] Implement, test, merge, push (`43e20619`; 4503 pass / 9 skipped)
- [ ] Build and send; founder confirms

### B2: Import workouts from a screenshot (I1)

Todoist `6j7PV9MhxVMPF5JP`. The founder's case is screenshots of other apps. It
needs the AI function deployed first (D1, risk HIGH).

- [ ] `npx supabase projects list`. If it fails, the founder has to run
      `npm install` and `npx supabase login` in Terminal on the laptop: write
      the design, mark this task waiting, move on.
- [ ] D1: show what is live against git, wait for the founder's go, deploy,
      verify
- [ ] Design (the AI only proposes; the user edits and confirms), founder's ok
- [ ] Plan file, implement, test, merge; second deploy needs its own go
- [ ] Build and send; founder confirms

### B3: Import routines (R1)

Todoist `6j7PV8gv6vC6PqMP`.

- [x] Ask: from which app, and into templates or programs? Hevy, templates.
      Agree with Martin before touching templates or programs: built on the
      existing `saveSessionAsTemplate`, no template or program code changed
- [x] Design only, unless the founder then says build: the founder chose A

Design put to the founder 2026-12-07 (source: Hevy, their answer):

- Hevy's CSV export holds workouts only, no routines.
- **A (recommended): build templates from imported history.** Group imported
  Hevy workouts by title; the newest of each becomes a template (exercises,
  set count, reps, weight), picked and confirmed by the user. Works with free
  Hevy, no key. Misses rest times, rep ranges, folders, never-done routines.
- **B: Hevy public API** (`GET /v1/routines`, header `api-key`). Exact
  routines, but Hevy Pro only, the user has to fetch a key at
  hevy.com/settings?developer, and Hevy says it may change or drop the API.
- Templates, not programs. Agree with Martin first. No code yet.

The founder then sent a Hevy share link (`hevy.com/routine/<id>`). Its public
page holds only the title, author, exercise count and a muscle picture, not the
exercises or sets, so the link alone cannot be imported. Put to the founder:
**A** as above, or a screenshot of the routine read by AI (with B2).

The founder chose **A** (2026-12-07). Built and merged `04a6d8dd`: under the
Hevy import, "Routines" lists each imported title without a template, nothing
ticked; "Create templates" copies the last session of each. A routine never
trained still needs the screenshot way (B2).

### Founder's phone check (2026-12-07 evening)

- [x] Sleep was never imported on iPhone: the read asked for `SLEEP_SESSION`
      (Android only), which fails the whole read, and left out `SLEEP_LIGHT`
      (Apple's Core sleep). Fixed, merged `99fb03eb`
- [x] Home card offered one workout at a time. Now lists all of the week with
      "Add all" and "See all"; minimum length 10 → 5 minutes. Merged `94b7d5de`
- [x] Build `94b7d5de` installed on the iPhone (4507 tests pass, 9 skipped)
- [ ] Founder confirms sleep shows and the card is right
- [x] Calendar (founder's "ok"): swipe or arrows move weeks (days in day
      view) with a Today button; the title opens a full-screen month, a tapped
      day lists its workouts. Merged `2effac16`
- [x] Build `04a6d8dd` (calendar and Hevy templates) installed on the iPhone;
      4516 tests pass, 9 skipped
- [ ] Founder confirms the calendar and the Hevy templates

### Founder's night batch (2026-12-07 late)

Plan: `2026-12-07-sleep-history-profile-split-weight-to-health.md`. Merged
`94922d49`, pushed; 4542 tests pass, 9 skipped; analyze clean.

- [x] Sleep: every night in Apple Health is imported once (back to Sep 2014,
      90 days per read, behind the daily sync), then the last 30 nights daily.
      A night belongs to the day you woke; sleep ending after 18:00 counts
      for the next night. Hand-entered nights are never replaced
- [x] Profile is only the profile; a gear top-right opens Settings. Weekly
      reports, Import workouts and the Health tile moved to Data & Library,
      Switch account to Account
- [x] A weight logged in Herculex is written to Apple Health / Health
      Connect (`logBodyweight`); asked once for write access; Herculex's own
      samples are not imported back
- [x] Build `94922d49` installed on the iPhone
- [ ] Founder confirms the three on the phone (Todoist tasks hold the steps)
- Deferred minors: Health Connect asks once more after a refused weight
  write; web-desktop gear's outer 12 px not tappable; `AppAppearanceCard`
  unused; weigh-ins written as automatic, not manual; one 30-night sleep read
  per cold start

### Sleep P0 and P1 (2026-12-08)

Merged `6bf4f74d`, pushed; 4569 tests pass, 9 skipped; analyze has no errors.
No phone build yet: the founder builds later at home.

- [x] P0: sleep trend updates when data arrives; scrolled content stays clear
      of the status bar; experiment dialog matches the finding (new sleep
      template); Home widgets move by drag, stacking needs a hold on the middle
- [x] P1: bedtime, wake time and stages are stored (`sleep_segments`, schema
      56, device-only); full Health history is read once more; new "Wake time
      by weekday" card
- [ ] Founder checks on the phone (Todoist tasks hold the steps)
- [ ] P2: new Sleep screen (90D/1Y/All with period comparison, time-based
      axis, chart higher, hypnogram, regularity, movable cards)
- [ ] P3: sleep patterns in Labs, Hercul insights, sleep experiments
- [ ] P4: workout calendar header

---

## Wave C — ask, don't assume

- [ ] C1: S1, iOS store files. Ask iPhone-only or iPad; show the strings before
      editing
- [x] C2: S2, report and block in Gym Buddy: recommendation and cost, no code
- [x] C3: Apple Watch app is missing from iOS builds since `58158c00` (Todoist
      `6j7p84g7fpMPC8qw`): proposal only. The signing profile registers the
      iPhone alone, so do not embed the watch app in an over-the-air build.
- [ ] C4: P2, Google sign-in on iOS: blocked until the founder gives the iOS
      OAuth client id
- [x] C5: legal (Todoist `6j6hgXXwpFPG289P`): compare other fitness apps' and
      Tremble's terms and privacy policy with `docs/PRIVACY_POLICY.md` and
      `docs/TERMS_OF_SERVICE.md`; deliver a gap list, no edits

### Wave C results (2026-12-07, no code changed)

**C1, deferred by the founder (2026-12-07): not needed until Herculex goes to
the App Store. Do not ask again before then.** iPhone only (founder).
`TARGETED_DEVICE_FAMILY` "1,2" becomes "1", add `PrivacyInfo.xcprivacy` (verify
Apple's current reasons first). Speech, HealthUpdate and Calendars strings stay.

- Camera: "Herculex uses the camera to scan food barcodes, take food, progress
  and exercise photos, and read Gym Buddy QR codes."
- Photos (missing today): "Herculex opens photos you pick for meals, progress
  check-ins, body measurements and workouts."
- Microphone: "Herculex records your voice so you can describe foods and meals
  out loud."
- HealthShare: "Herculex reads steps, activity, sleep, heart rate, weight,
  water, nutrition, workouts and cycle data to show your progress and recovery,
  and to import workouts you choose."

**C2, recommendation.** Another user sees only the profile name (free text) and
a preset avatar, after joining by QR; friends are not live. Guideline 1.2 wants
a filter, report, block and contact. Before store submission: Report (mail to
info@amssolutions.biz with the session id), Block (kept on the device), a small
name filter, one rule in the Terms. No migration. About 0.5-1 day. A server
report table only when friends go live.

**C3, proposal.** Re-attach "Embed Watch Content" (`63AFBC3BEB426B1D322F9A28`)
before "Thin Binary" with its target dependency, register the watch in the
signing profile, install by cable. About half a day. Why `58158c00` detached it
is not known.

**C5, gap list** (compared with Hevy, Strong, MyFitnessPal and Tremble; not a
legal review).

Wrong in our policy today:
- 2E says the camera only reads barcodes and saves no photos.
- 1 says the account is an anonymous UUID: we hold the email, and Gym Buddy
  sends the profile name.
- 2C says Health steps, sleep and heart rate are never transmitted; the weekly
  report syncs their averages, and imported Health workouts sync.
- 3 names three AI uses; voice, labs, program brief, supplement, label and
  exercise photos are missing. Gym Buddy is not mentioned at all.

Missing in the policy: minimum age, retention, transfers outside the EU,
complaint to Informacijski pooblascenec, rectification/restriction/objection,
notice of changes. Missing in the Terms: minimum age, consumer-law carve-out,
content rules and reporting, AI accuracy disclaimer, notice of changes,
Slovenian law and consumer disputes (Tremble 14-15 can be reused).

**Found on the way, the biggest store risk.** Food photo and voice logging send
data to Google Gemini with no in-app notice (guideline 5.1.2(i): disclose
third-party AI and ask first). Body fat, dream physique and weekly report do
ask. Proposal: one consent before the first AI use, withdrawable in settings.
About half a day. New behaviour, so it needs the founder's ok.

## Founder only

- Confirmation email, password reset, new email design: SMTP and templates are
  set (2026-12-07), the three checks are open (`6j6MgxQVqRWJq2Fv`,
  `6j6Mh2C7JvQRWCGv`, `6j6Mh2PWgfHx267v`)
- Two-account test (`6j7mVhhp2MHfHgVw`), older phone checks (`6j7mVhjVJpxq8hFw`)
- Delete `hx-verify-temp.sparsebundle` (`6j7mVhxFxVM4Xv7P`)
- Google iOS OAuth client; Gemini key billing in Google Cloud

---

## Build and send over the internet

Worked on 2026-12-07; the app's data survived.

1. In `~/AMSSolutions/Herculex-ios`: `git checkout master && git pull --ff-only`,
   `flutter pub get`, `flutter build ios --release` with the three
   `--dart-define` values from `.vscode/launch.json`, each its own argument.
2. `strings build/ios/iphoneos/Runner.app/Frameworks/App.framework/App | grep -c
   'supabase.co --dart-define'` prints 0; `codesign --verify --deep --strict`
   passes. If the schema is above 55, tell the founder before sending: an older
   build cannot go back on top.
3. If `xcrun devicectl list devices` shows the iPhone as reachable, install with
   `devicectl` and stop here.
4. Otherwise, in a scratch folder: copy `Runner.app` to `stage/Payload/` with
   `ditto`; `zip -qry` it to `serve/<random>/Herculex.ipa`; beside it write
   `manifest.plist` (asset kind `software-package` with the IPA's public URL;
   `bundle-identifier` `com.ams.herculex`, `bundle-version`, `kind` `software`,
   `title`) and an `index.html` whose button links to
   `itms-services://?action=download-manifest&url=<URL-encoded manifest URL>`.
   Leave `serve/index.html` empty.
5. Serve on `127.0.0.1:8765` with this, started as `caffeinate -i perl -e 'alarm
   7200; exec @ARGV' python3 -I serve.py` so it dies after two hours:

   ```python
   import functools, http.server, pathlib

   class Handler(http.server.SimpleHTTPRequestHandler):
       extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map,
                         ".plist": "text/xml"}

       def list_directory(self, path):
           self.send_error(404)

   root = pathlib.Path(__file__).resolve().parent / "serve"
   http.server.ThreadingHTTPServer(
       ("127.0.0.1", 8765), functools.partial(Handler, directory=str(root))
   ).serve_forever()
   ```

6. `cloudflared tunnel --no-autoupdate --url http://127.0.0.1:8765` in the
   background; the public URL is in its log. Check with `curl` that the page
   opens, the manifest is `text/xml` and the IPA's `content-length` matches.
7. The founder opens the link in Safari. Stop both processes when they confirm.

Traps: zsh does not word-split a variable of curl flags (use an array);
`tail -f log | grep -m1` hangs after the match.
