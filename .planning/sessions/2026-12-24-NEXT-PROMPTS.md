# Next-session prompts — 2026-12-24

One prompt per chat. Order: **1 first** (S6 D builds on screens you have not
seen on the phone), then 2. Prompt 3 is independent. Older open items (sync push
stall, Google sign-in, legal, earlier phone checks) stay in Todoist.

---

## 1. Install S6 + S7 on the iPhone and fix what you find

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
Work, tests and iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot test or build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new, from master
Phase/plan: Simplified (docs/simplified-sage-plan-2026-12-20.md)

GOAL
master is on the iPhone, and every item I list from the phone check is fixed.

EVIDENCE — how this was found
S7 (bc6abf5e) and S6 motion (51469251) were tested in code and rendered images
only; no S7 build has been installed. Checklist: Todoist 6jFqg2rVRcXQrPQw.
My notes from the phone: <PASTE HERE>.

LOC — where to read
- docs/simplified-sage-plan-2026-12-20.md — "S7 as built"
- DEBT.md — "Sage leftovers (Simplified design)": known, not to be fixed again

WHY
Night mode (prompt 2) puts people in these screens more often.

HOW
Build with the three dart-defines from .vscode/launch.json and install with
devicectl; if the phone is unreachable, ask me before making an over-the-air
link. Standard must not change.

VERIFICATION
~/flutter-3.44/bin/flutter test (all pass, 9 skipped);
~/flutter-3.44/bin/dart analyze lib test tool scripts docs (0 errors).

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: LOW. Founder approval: REQUIRED for the list of fixes before code.
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```

---

## 2. Simplified S6 part D: automatic night

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
Work, tests and iOS builds: ~/AMSSolutions/Herculex-ios
Flutter: ~/flutter-3.44/bin/flutter
Branch: new, from master
Phase/plan: Simplified S6, tasks 17 and 18

GOAL
In Sage, an Auto setting switches to night at sunset or wind-down with a fade.

EVIDENCE — how this was found
S6 parts A to C are on master; the plan's part D was not built.

LOC — where to read
- docs/superpowers/plans/2026-12-23-simplified-s6-motion-night-workouts.md:618 — Part D
- same file:620 — Task 17 (when night starts); :656 — Task 18 (setting and fade)
- docs/simplified-sage-plan-2026-12-20.md:23 — decision D4

WHY
It is the last unbuilt part of the redesign.

HOW
Follow the plan's tasks, test first. Reduced motion turns the fade into a plain
change. Standard unchanged.

VERIFICATION
~/flutter-3.44/bin/flutter test (all pass, 9 skipped);
~/flutter-3.44/bin/dart analyze lib test tool scripts docs (0 errors).

RULES
- Do ONLY tasks 17 and 18. Stop after they are merged to master.
- Risk: MEDIUM. Founder approval: REQUIRED to start (phone check comes first).
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```

---

## 3. Put the Apple Watch app back into the iOS build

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

LOC — where to fix
- ios/Runner.xcodeproj/project.pbxproj:77 — "Embed Watch Content", unused
- ios/Runner.xcodeproj/project.pbxproj:369 — Runner target
- ios/Runner.xcodeproj/project.pbxproj:662 — the orphaned target dependency
- docs/apple-watch.md:32 — says Runner embeds the watch app
- docs/superpowers/plans/2026-12-07-open-items.md:291 — the proposal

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
```
