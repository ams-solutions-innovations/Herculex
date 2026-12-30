# Next-session prompts — 2026-12-30

One prompt per chat. **1 first**: what the founder says about Ink on the phone
should shape Frost. Older open items (watch and sleep phone checks, sync push
stall, Google sign-in, legal) stay in Todoist.

---

## 1. Ink on the phone, then fix what shows

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
Work, tests and iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot test or build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: new (fix/ink-phone), from master (0aa602aa or newer)
Phase/plan: none ("Ink as built" in docs/simplified-sage-plan-2026-12-20.md)

GOAL
Ink is on my iPhone, and every main screen reads cleanly in it, day and night.

EVIDENCE — how this was found
Merged 2026-12-30 with no build. Only Home was looked at, in rendered images
with test data. Cards that draw their own box were the failure seen there
(grey or borderless), fixed for Home only.

LOC — where to fix
- lib/design_system/components/hx_glass.dart:117 — outline for plain cards
- lib/design_system/components/hx_card.dart:81 — outline; :68 — no grey wash
- lib/design_system/tokens/hx_sage_swap.dart:50 — outline for hxFlat boxes
- lib/design_system/tokens/hx_colors/_ink_palettes.part.dart:8 — day; :45 — night
- lib/design_system/tokens/hx_blocks.dart:53 — Ink tiles
- lib/design_system/theme/app_theme.dart:52 — Ink's button font

WHY
The founder has not seen it; the night palette is not on the canvas.

HOW
Build and install only when I say so, with the three --dart-defines (CLAUDE.md
Gotchas). Then take my screenshots one by one. Look for BoxDecoration cards
that rely on a tint or shadow. Do not change Standard or Sage.

VERIFICATION
~/flutter-3.44/bin/flutter test ends "All tests passed!"; rendered image of
each fixed screen; my OK on the phone.

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: MEDIUM. Founder approval: REQUIRED before a build is installed.
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```

## 2. Frost, the third Simplified style

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
Work and tests: ~/AMSSolutions/Herculex-ios
Flutter: ~/flutter-3.44/bin/flutter
Branch: new (feature/frost), from master
Phase/plan: none

GOAL
Appearance -> Design offers Simplified · Frost, day and night, on Sage's screens.

EVIDENCE — how this was found
Founder, 2026-12-30: asked for the other canvas styles ("like the frost design"),
then "do ink first". Canvas a25a4a0b-d34f-4f99-b9b7-28ccffea9c5e, boards
project/Frost.dc.html and FrostMore.dc.html: teal ground, frosted glass, one
layer deep, solid text, one orange, Figtree.

LOC — where to add it (checked 2026-12-30)
- lib/design_system/tokens/hx_design.dart:8 — the enum (the name is synced; never rename)
- lib/design_system/tokens/hx_look.dart:109 — HxLook.ink as the pattern; :127 — of()
- lib/design_system/tokens/hx_colors.dart:534 — palette choice
- lib/design_system/tokens/hx_blocks.dart:73 — HxBlocks.of
- lib/design_system/tokens/hx_sleep_stages.dart:58 — stage colours
- lib/features/settings/presentation/widgets/design_toggle.dart:15 and :75 — picker labels
- lib/features/watch/application/watch_palettes.dart:21 and :42 — watch colours

WHY
The founder wants a choice of looks.

HOW
Follow commit 300462df. The trap: Frost is glass, and `useGlass` currently also
means "Standard" in places (hxFlat, HxCard, the nav bar picks its pill by it).
Check each before setting it true. Text must reach 4.5:1 on glass over the
ground, not just on the token colour. No drawings.

VERIFICATION
Whole suite passes; an ink_palette_test.dart twin for Frost; rendered images of
Home, day and night, looked at before reporting.

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: MEDIUM. Founder approval: REQUIRED before code (Ink comes first).
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```
