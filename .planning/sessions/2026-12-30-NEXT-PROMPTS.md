# Next-session prompts — 2026-12-30 (after Frost)

One prompt per chat. **1 first**: what the founder says about Ink and Frost on
the phone should shape Lab. Older open items (watch and sleep phone checks, sync
push stall, Google sign-in, legal) stay in Todoist.

---

## 1. Ink, Frost and the sleep faces on the phone, then fix what shows

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
Tests and iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot test or build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new (fix/styles-phone), from master (43544463 or newer)
Phase/plan: none ("Ink as built", "Frost as built" in docs/simplified-sage-plan-2026-12-20.md)

GOAL
Every main screen and the sleep faces read cleanly in Ink and Frost on my
iPhone, day and night.

EVIDENCE — how this was found
Both merged 2026-12-30 and installed that day on the iPhone 15 and the watch
(release of 62908f79), not yet checked there. Ink was looked at only on Home, Frost on
Home, Sleep and Appearance, in rendered images with test data. I called the old
sleep faces ugly (near-black eyes in Sage night, near-black discs in Frost day);
the new ones were seen only in a render.

LOC — where to fix
- lib/features/sleep/presentation/widgets/sleep_mood_face.dart:36 — soft faces outside Standard
- lib/design_system/components/hx_glass.dart:102 — paper/glass card; :67 passes `frosted`
- lib/design_system/components/hx_card.dart:70 — no grey wash; :84 — rim
- lib/design_system/tokens/hx_sage_swap.dart:46 — hxCardFill; :52 — hxFlat
- lib/design_system/tokens/hx_colors/_frost_palettes.part.dart:12 — day; :49 — night
- lib/design_system/tokens/hx_colors/_ink_palettes.part.dart:8 — day; :45 — night
- lib/design_system/tokens/hx_blocks.dart:79 — Frost tiles; :57 — Ink tiles

WHY
I have not judged either style on a device.

HOW
The build is already on my devices: take my screenshots one by one. Build and
install again only when I say so, with the three --dart-defines from
.vscode/launch.json (CLAUDE.md Gotchas). In Frost, look for boxes filled
with surfaceContainerLowest that look solid beside glass cards (DEBT "Frost
leftovers"); in Ink, hand-built BoxDecorations with no outline. Do not add live
blur and do not set useGlass true: it also means "Standard" in places. Do not
change Standard.

VERIFICATION
~/flutter-3.44/bin/flutter test ends "All tests passed!" (about 25 min);
rendered image of each fixed screen; my OK on the phone.

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: MEDIUM. Founder approval: REQUIRED before another build is installed.
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```

## 2. Lab, the last Simplified style

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
Tests: ~/AMSSolutions/Herculex-ios
Flutter: ~/flutter-3.44/bin/flutter
Branch: new (feature/lab), from master
Phase/plan: none

GOAL
Appearance -> Design offers Simplified · Lab, day and night, on Sage's screens.

EVIDENCE — how this was found
Founder, 2026-12-30: asked for the other canvas styles; Ink and Frost are built.
Canvas a25a4a0b-d34f-4f99-b9b7-28ccffea9c5e, boards project/Lab.dc.html and
project/LabMore.dc.html (both listed on the canvas 2026-12-30).

LOC — where to add it (checked 2026-12-30 on 43544463)
- lib/design_system/tokens/hx_design.dart:5 — the enum (the name is synced; never rename)
- lib/design_system/tokens/hx_look.dart:132 — HxLook.frost as a pattern; :150 — of()
- lib/design_system/tokens/hx_colors/_frost_palettes.part.dart:88 — _simplified() picks the palette
- lib/design_system/tokens/hx_blocks.dart:101 — HxBlocks.of
- lib/design_system/tokens/hx_sleep_stages.dart:72 — stage colours
- lib/features/settings/presentation/widgets/design_toggle.dart:12 and :77 — picker labels
- lib/features/watch/application/watch_palettes.dart:9 and :47 — watch colours

WHY
The founder wants a choice of looks.

HOW
Follow commits 300462df (Ink) and ba04fd57 (Frost). lib/design_system/tokens/
hx_colors.dart is at the 600-line limit: add the palette as a new part file and
a line in _simplified(). Run the whole suite: tests loop over HxDesign.values,
and two tests use a made-up name ('lab') as their unknown value
(test/design_system/hx_design_test.dart, app_design_provider_test.dart), so
change those. No drawings.

VERIFICATION
Whole suite passes; a twin of test/design_system/frost_palette_test.dart for
Lab; rendered images of Home, day and night, looked at before reporting.

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: MEDIUM. Founder approval: REQUIRED before code (the phone check comes first).
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```
