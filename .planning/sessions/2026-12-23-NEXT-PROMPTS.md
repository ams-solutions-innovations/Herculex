# Next-session prompts — 2026-12-23

One prompt per chat. Order: **1 first** (it needs your phone notes, and S6 builds
on those colours), then 2. Prompts 3 and 4 are independent and can go any time.
Older open items (sync push stall, Google sign-in, legal, earlier phone checks)
stay in Todoist and are not repeated here.

---

## 1. Fix what the S4b + S5 phone check finds

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
Work, tests and iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot test or build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new, from master
Phase/plan: Simplified (docs/simplified-sage-plan-2026-12-20.md)

GOAL
Every item I list from the phone check is fixed and visible on the iPhone.

EVIDENCE — how this was found
S4b + S5 (master ea86f7d7) were installed on 2026-12-23, tested only in code
and rendered images. My notes from the phone: <PASTE HERE>.
The checklist is Todoist 6jFcjcrmP9qP3F6P.

LOC — where to fix
- docs/simplified-sage-plan-2026-12-20.md:146 — "S4b as built"
- docs/simplified-sage-plan-2026-12-20.md:169 — "S5 as built" (rules Sage claims by)
Find the exact lines for each note before editing.

WHY
S6 adds motion on top of these screens, so visual faults should go first.

HOW
Standard must not change. Render day and night before and after. Do not loosen
the confidence floors to make Insights look fuller: fewer notes is intended.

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

## 2. Plan Simplified S6 (motion and night) — plan only

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
Work, tests and iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot test or build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: master (plan only)
Phase/plan: Simplified S6

GOAL
A written S6 plan in docs/superpowers/plans/, waiting for my OK. No code.

EVIDENCE — how this was found
S6 is the last slice in the Sage plan table and its plan is "to write".

LOC — where to read
- docs/simplified-sage-plan-2026-12-20.md:40 — S6 scope
- docs/simplified-sage-plan-2026-12-20.md:27 — D8, the allowed motion
- DEBT.md:116 — "Sage S5 leftovers"

WHY
Motion and night are the unbuilt part of the redesign.

HOW
Use superpowers:writing-plans. Nothing may delay a log; reduced motion turns
everything into fades; Standard unchanged.

VERIFICATION
The plan file exists, names exact files per task and has a test for each.

RULES
- Do ONLY this task. Stop and wait for my OK before building.
- Risk: LOW. Founder approval: REQUIRED before code.
```

---

## 3. Three Home defects seen on the phone

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
Work, tests and iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot test or build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new, from master
Phase/plan: none

GOAL
The Calories tile shows its whole target, Mini Workouts rows match their tile,
and the Labs card shows all its text.

EVIDENCE — how this was found
Seen on the founder's iPhone on 2026-12-23 and left out of S5 (DEBT.md:112-114).

LOC — where to fix
- lib/design_system/components/hx_stat_tile.dart:115 — secondaryValue ellipsizes
- lib/features/dashboard/presentation/widgets/macro_grid.dart:60 — the Calories tile value
- lib/features/dashboard/presentation/widgets/mini_workouts_card.dart:18 — card rows
- lib/features/labs/presentation/labs_view.dart:85 — maxLines 3 + ellipsis

WHY
They are on the Home screen, seen every day.

HOW
Reproduce each in a widget test at 390 px first. hx_stat_tile is shared, so
check Standard stays the same. Confirm which Labs text is cut before changing
line 85; it is the likeliest place, not a proven one.

VERIFICATION
New tests fail before and pass after; full suite passes.

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: LOW. Founder approval: REQUIRED (not picked for S5).
```

---

## 4. Put the Apple Watch app back into the iOS build

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
Work, tests and iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot test or build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new, from master
Phase/plan: none (Todoist 6j9Cj79pPCRC7MWP, step 1)

GOAL
`Runner.app/Watch/HerculexWatch.app` exists in a release build and the app opens
on the watch.

EVIDENCE — how this was found
The 2026-12-23 build printed "Watch companion app found" but had no Watch
folder; the Runner target lists no embed phase and no dependency. Open since 58158c00.

LOC — where to fix
- ios/Runner.xcodeproj/project.pbxproj:77 — "Embed Watch Content", unused
- ios/Runner.xcodeproj/project.pbxproj:348 — Runner target (phases, dependencies)
- ios/Runner.xcodeproj/project.pbxproj:662 — the orphaned target dependency
- docs/apple-watch.md:32 — says Runner embeds the watch app
- docs/superpowers/plans/2026-12-07-open-items.md:290 — the proposal

WHY
No iPhone build since 1 December has updated the watch app.

HOW
Re-attach the phase before "Thin Binary" with its dependency. The watch must be
registered in the signing profile, so install by cable; do not embed it in an
over-the-air build. Why 58158c00 removed it is unknown: check that the build
still succeeds on Flutter 3.44.

VERIFICATION
flutter build ios with the three dart-defines succeeds; `ls
build/ios/iphoneos/Runner.app/Watch` lists HerculexWatch.app; it opens on the watch.

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: HIGH (Xcode project, signing). Founder approval: REQUIRED before code.
```
