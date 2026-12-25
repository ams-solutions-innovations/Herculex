# Next-session prompts — 2026-12-25

One prompt per chat. Order: **1, then 2**; they don't depend on each other.
Older open items (sync push stall, Google sign-in, legal, earlier phone checks)
stay in Todoist.

---

## 1. Simplified S8: automatic night, then close S6

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
Work, tests and iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot test or build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new (feature/simplified-s8), from master (pull first; fb547d2c or newer)
Phase/plan: Simplified S8 = the open parts of S6: tasks 17, 18 and 19

GOAL
In Sage, an Auto setting switches to night at sunset or wind-down with a fade,
it is on my iPhone, and I have the phone checklist for the whole of S6.

EVIDENCE — how this was found
S6 parts A to C are on master; part D was never built (lib/app/night_fade.dart
and lib/core/utils/solar_times.dart don't exist, checked 2026-12-25). Decision D4
promised the mode. S7 and its phone fixes (fb547d2c) are done and confirmed.

LOC — where to work (checked 2026-12-25)
- docs/superpowers/plans/2026-12-23-simplified-s6-motion-night-workouts.md:620 — Task 17 (when night starts); :656 — Task 18 (setting and fade); :694 — Task 19 (close); :30 — decisions 1, 6, 7
- lib/main.dart:89 — first frame reads theme_mode; :106 — sets the status bar once
- lib/app/app.dart:1389 — themeMode watch; :1410 — appThemeKey (rebuilds the whole tree); :1490 — ThemedSystemBars
- lib/design_system/theme/theme_provider.dart:12 — themeModeProvider; :166 — widget appearance brightness
- lib/features/settings/presentation/widgets/appearance_toggles.dart:115 — Light/Dark toggle; :269 — widget toggle
- lib/features/settings/presentation/appearance_settings_view.dart:29 — Sage-only settings block
- lib/features/auth/data/device_scoped_preferences.dart:18 — device-only keys; pinned by test/features/auth/local_account_wiper_test.dart
- lib/features/sleep/application/sleep_intelligence_providers.dart:198 — usualBedtimeTonight
- lib/features/sleep/domain/wake_alarm.dart:51 — windDownAtFor

WHY
It is the last unbuilt part of the redesign.

HOW
Follow the plan's tasks, test first. No location access: sunset comes from the
time zone. The switch waits during a workout, an open sheet or typing, so no
typed value is lost. Reduced or Calm motion: a 200 ms cross-fade.
Traps:
- The plan is older than fb547d2c. Status bar icons now follow the theme's
  brightness through ThemedSystemBars; don't add SystemChrome calls.
- Sage cards are flat now (hxFlat) and day warning is orange; check new UI
  against that.
- core/ must not import features/. Standard must not change.
- Task 19's baselines are old: now 6,946 passed, 9 skipped, 63 structure violations.
Install with the three dart-defines from .vscode/launch.json and devicectl; if
the phone is unreachable, ask me before making an over-the-air link.

VERIFICATION
~/flutter-3.44/bin/flutter test (all pass, 9 skipped), then git restore outputs/;
~/flutter-3.44/bin/dart analyze lib test tool scripts docs (0 errors);
~/flutter-3.44/bin/dart run tool/check_structure.dart (63 or fewer).

RULES
- Do ONLY tasks 17, 18 and 19. Stop after they are merged to master.
- Risk: MEDIUM. Founder approval: REQUIRED before code (show what will change and any place the plan no longer fits).
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```

---

## 2. Put the Apple Watch app back into the iOS build

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
Work, tests and iOS builds: ~/AMSSolutions/Herculex-ios
Flutter: ~/flutter-3.44/bin/flutter
Branch: new, from master
Phase/plan: none (Todoist 6j9Cj79pPCRC7MWP, step 1)

GOAL
`Runner.app/Watch/HerculexWatch.app` exists in a release build and the app opens
on the watch.

EVIDENCE — how this was found
The 2026-12-23 build printed "Watch companion app found" but had no Watch
folder. Open since 58158c00.

LOC — where to fix (checked 2026-12-25)
- ios/Runner.xcodeproj/project.pbxproj:77 — "Embed Watch Content", unused
- ios/Runner.xcodeproj/project.pbxproj:369 — Runner target
- ios/Runner.xcodeproj/project.pbxproj:662 — the orphaned target dependency
- docs/apple-watch.md:32 — says Runner embeds the watch app
- docs/superpowers/plans/2026-12-07-open-items.md:289 — the proposal

WHY
No iPhone build since 1 December has updated the watch app.

HOW
Re-attach the phase before "Thin Binary" with its dependency. Register the watch
in the signing profile and install by cable; do not embed it in an over-the-air
build. Why 58158c00 removed it is unknown: check the build still succeeds.

VERIFICATION
flutter build ios with the three dart-defines succeeds; `ls
build/ios/iphoneos/Runner.app/Watch` lists HerculexWatch.app; it opens on the watch.

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: HIGH (Xcode project, signing). Founder approval: REQUIRED before code.

Report at the end: files changed, verification output, commit SHA, deviations.
```
