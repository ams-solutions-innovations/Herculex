# Simplified S2: drawing kit Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The app has one drawing kit: 11 bundled SVG drawings (the 10 canvas drawings plus the "rough night" readiness pose), an `HxDoodle` widget that recolours them from `context.hx`, and figures on four empty states in Sage. Standard looks exactly as today.

**Architecture:** The drawings are authored once in the Sage *day* colours (as on the canvas). `flutter_svg` renders them with a `ColorMapper` (`HxDoodleColors`) that swaps each day colour for the current palette: ink, paper, clay and forest come from `context.hx`, blobs and spot colours from one night/day table. Components never check the design: a new flag `HxLook.showsDoodles` (false in Standard) tells `HxEmptyFigure` whether to draw the figure or the original `Icon`.

**Tech Stack:** Flutter 3.44 (`~/flutter-3.44/bin/flutter`), `flutter_svg ^2.2.4` (new dependency; 2.2.4 is already in the pub cache; depends on `vector_graphics` and `xml`, which the lockfile has).

**Spec:** [docs/simplified-sage-plan-2026-12-20.md](../../simplified-sage-plan-2026-12-20.md) (decision D5, phase S2) and the canvas `a25a4a0b-d34f-4f99-b9b7-28ccffea9c5e`, boards `SageDoodles` (the 10 drawings, greeting cards), `SageGuide` (readiness poses, "One drawing kit" day/night ink) and `SageNight`.

## Global Constraints

- Branch `feature/simplified-s2` in the internal clone `~/AMSSolutions/Herculex-ios` (APFS). Tests, analyze and builds run there, never on the exFAT SSD. Do not push to `origin`.
- Standard must be unchanged: no Standard widget, colour, font or layout may differ. Every call-site edit in Task 6 swaps an `Icon` for `HxEmptyFigure`, which renders that same `Icon` in Standard.
- D5: one kit: line width 2.2 px (details 1.8 px at most), round caps and joins, paper fill, one colour blob behind. At most 20 drawings, 3 poses per figure. Ink follows the palette.
- Drawing set (file in `assets/doodles/`, `HxDoodleId`, canvas label): `wake_up` wakeUp "Wake up", `coffee` coffee "Coffee", `squat_day` squatDay "Squat day", `sleep` sleep "Sleep", `meals` meals "Meals", `steps` steps "Steps", `water` water "Water", `breathe` breathe "Breathe", `new_pr` newPr "New PR", `what_does_this_mean` whatDoesThisMean "What does this mean?", `rough_night` roughNight "Rough night" (the third readiness pose; the other two reuse `wake_up` and `coffee`).
- SVG rules: `viewBox="0 0 120 120"`, no `width`/`height`, no `<text>`, no `style`, no `class`, no gradients, no `opacity`. Every colour is one of the day keys in the table of Task 2.
- Colours of the day palette (from S1): paper `#FBF7EF`, ink `#1C2B22`, clay `#E07A3F`, forest `#1F4D3A`. Night: ink `#EDE6D6`, clay `#D9844F`, blob (mint) `#2F5240`, paper raised `#24402F` (all as on the canvas).
- No animation in S2 (the living figure is S6). No schema, sync or setting change.
- `design_system/` must not import `features/`. Imports are `package:herculex/...`. Hand-written files stay under 600 lines. Analyze with `~/flutter-3.44/bin/dart analyze lib test tool scripts docs`; structure check `~/flutter-3.44/bin/dart run tool/check_structure.dart`; format only touched files. After `pub add`, never let Flutter 3.41 re-run `pub get` (CLAUDE.md gotcha).

## Review Focus

1. **Standard unchanged.** Expect: the four adopted empty states draw the same `Icon` (glyph, size, colour) in Standard and no `HxDoodle`. Task 6 test `standard renders the original icon and no doodle`.
2. **Day to night while a drawing is on screen.** Expect: the same widget recolours on a brightness change, no stale colours from the SVG cache. Task 4 test `recolours when the palette changes`.
3. **An SVG with a colour the table does not know, or a renamed file.** Expect: caught at test time, not as a black or invisible shape on the phone. Task 3 tests `every colour is a known key` and `ids and files match one to one`.
4. **Narrow phone and big text.** Expect: the 112 px figure plus text fits a 280 px box at text scale 2.0 without an overflow. Task 6 test `fits a narrow box at large text`.
5. **Screen readers.** Expect: a figure next to a title is skipped by the reader unless it is given a label. Task 4 test `is hidden from semantics unless labelled`.

---

### Task 1: `flutter_svg` and the `HxLook.showsDoodles` flag

**Files:**
- Modify: `pubspec.yaml`, `pubspec.lock` (via `pub add`)
- Modify: `lib/design_system/tokens/hx_look.dart`
- Test: `test/design_system/hx_look_test.dart` (extend)

**Interfaces:**
- Produces: `HxLook.showsDoodles` (`final bool`, required constructor field; `standard` false, `sage` true).

- [ ] **Step 1: Write the failing test** (add to `hx_look_test.dart`)

```dart
test('only simplified looks show doodles', () {
  expect(HxLook.standard.showsDoodles, isFalse);
  expect(HxLook.sage.showsDoodles, isTrue);
  expect(HxLook.of(HxDesign.standard).showsDoodles, isFalse);
  expect(HxLook.of(HxDesign.sage).showsDoodles, isTrue);
});
```

- [ ] **Step 2: Run it and see it fail.** `~/flutter-3.44/bin/flutter test test/design_system/hx_look_test.dart`. Expected: compile error, `showsDoodles` undefined.
- [ ] **Step 3: Add the dependency and the field.** `~/flutter-3.44/bin/flutter pub add flutter_svg:^2.2.4`; confirm `git diff pubspec.lock` only adds `flutter_svg` (and `vector_graphics*` if new) and does not downgrade `meta` or `test_api`. Add `required this.showsDoodles` to `HxLook` and set it in both constants.
- [ ] **Step 4: Run the test.** Expected: PASS (all of `hx_look_test.dart`).
- [ ] **Step 5: Commit.** `git commit -m "feat(design): flutter_svg and HxLook.showsDoodles"`

---

### Task 2: `HxDoodleColors`, the recolour table

**Files:**
- Create: `lib/design_system/components/hx_doodle/hx_doodle_colors.dart`
- Test: `test/design_system/hx_doodle_colors_test.dart`

**Interfaces:**
- Consumes: `HxColors` (`onSurface`, `surfaceContainer`, `surfaceVariant`, `domainTraining`, `primary`), `package:flutter_svg/flutter_svg.dart` `ColorMapper`.
- Produces: `class HxDoodleColors extends ColorMapper { const HxDoodleColors._(...); factory HxDoodleColors.of(HxColors hx, Brightness brightness); Color substitute(String? id, String elementName, String attributeName, Color color); }`. Value equality (`==`/`hashCode`) over the resolved map, because `flutter_svg` caches by loader and requires an immutable mapper. `substitute` compares RGB only (ignores alpha) and returns the input unchanged for an unknown colour. Also `static const Set<int> dayKeys` (the 0xRRGGBB of every key below) for the asset lint.

Mapping (day key → role). Sage day uses the day value itself; night uses the second column.

| key | role | day | night |
| --- | --- | --- | --- |
| `1C2B22` | ink | `hx.onSurface` | `hx.onSurface` |
| `FBF7EF` | paper | `hx.surfaceContainer` | `hx.surfaceVariant` (raised, so the figure lifts off the night card) |
| `E07A3F` | clay | `hx.domainTraining` | `hx.domainTraining` |
| `1F4D3A` | forest | `hx.primary` | `hx.primary` |
| `CFE3C8` | blob mint | `CFE3C8` | `2F5240` |
| `EADFC8` | blob sand | `EADFC8` | `4A4636` |
| `D6E6E4` | blob water | `D6E6E4` | `2F5450` |
| `F6E1D2` | blob / skin peach | `F6E1D2` | `5A4033` |
| `E4E0EE` | blob lavender | `E4E0EE` | `3A3A5A` |
| `F2C46B` | gold | `F2C46B` | `7A5F25` |
| `BFDCD8` | water fill | `BFDCD8` | `3F6A66` |
| `8FC2BC` | drop | `8FC2BC` | `3F6A66` |
| `E9D9C4` | robe | `E9D9C4` | `3E5A49` |
| `A9A290` | steam, ground dashes | `A9A290` | `7C8A7E` |
| `C9A58C` | pillow crease | `C9A58C` | `8A6E5C` |

Night values other than the canvas ones (ink, clay, mint blob, raised paper) are starting values: keep all night fills dark and adjust until the contrast test passes; the founder tunes them on the phone.

- [ ] **Step 1: Write the failing tests**

```dart
final day = HxColors.of(Brightness.light, AppColorTheme.classicBlue, HxDesign.sage);
final night = HxColors.of(Brightness.dark, AppColorTheme.classicBlue, HxDesign.sage);
test('ink, paper, clay and forest come from the palette', () {
  final m = HxDoodleColors.of(day, Brightness.light);
  expect(m.substitute(null, 'path', 'stroke', const Color(0xFF1C2B22)), day.onSurface);
  expect(m.substitute(null, 'path', 'fill', const Color(0xFFFBF7EF)), day.surfaceContainer);
  final n = HxDoodleColors.of(night, Brightness.dark);
  expect(n.substitute(null, 'path', 'fill', const Color(0xFFFBF7EF)), night.surfaceVariant);
  expect(n.substitute(null, 'path', 'fill', const Color(0xFFCFE3C8)), const Color(0xFF2F5240));
});
test('alpha is ignored and unknown colours pass through', () {
  final m = HxDoodleColors.of(night, Brightness.dark);
  expect(m.substitute(null, 'path', 'fill', const Color(0x80CFE3C8)), const Color(0xFF2F5240));
  expect(m.substitute(null, 'path', 'fill', const Color(0xFF123456)), const Color(0xFF123456));
});
test('equal palettes give equal mappers', () {
  expect(HxDoodleColors.of(day, Brightness.light), HxDoodleColors.of(day, Brightness.light));
  expect(HxDoodleColors.of(day, Brightness.light) == HxDoodleColors.of(night, Brightness.dark), isFalse);
});
test('night ink reads on every night fill, day ink on every day fill (3:1)', () {
  // fills = paper + blob/skin/gold/water/drop/robe keys; ratio via computeLuminance
});
```

- [ ] **Step 2: Run it and see it fail** (`hx_doodle_colors.dart` missing).
- [ ] **Step 3: Implement `HxDoodleColors`** as above. Keep the two tables as `const` maps keyed by the RGB int.
- [ ] **Step 4: Run it.** Expected: PASS. Adjust night values only if the contrast test fails.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): HxDoodleColors recolours the drawing kit"`

---

### Task 3: the 11 SVG assets and `HxDoodleId`

**Files:**
- Create: `assets/doodles/{wake_up,coffee,squat_day,sleep,meals,steps,water,breathe,new_pr,what_does_this_mean,rough_night}.svg`
- Create: `lib/design_system/components/hx_doodle/hx_doodle_id.dart`
- Modify: `pubspec.yaml` (add `- assets/doodles/` to `flutter: assets:`)
- Test: `test/design_system/hx_doodle_assets_test.dart`

**Interfaces:**
- Consumes: `HxDoodleColors.dayKeys` (Task 2).
- Produces: `enum HxDoodleId { wakeUp, coffee, squatDay, sleep, meals, steps, water, breathe, newPr, whatDoesThisMean, roughNight; String get asset; String get label; }` where `asset` is `'assets/doodles/<file>.svg'` and `label` the canvas label from Global Constraints.

- [ ] **Step 1: Write the failing tests**

```dart
test('ids and files match one to one', () {
  final files = Directory('assets/doodles').listSync().whereType<File>().map((f) => f.path.split('/').last).toSet();
  expect(HxDoodleId.values.map((i) => i.asset.split('/').last).toSet(), files);
  expect(HxDoodleId.values.length, lessThanOrEqualTo(20)); // D5
});
test('every svg follows the kit rules', () {
  for (final id in HxDoodleId.values) {
    final s = File(id.asset).readAsStringSync();
    expect(s, contains('viewBox="0 0 120 120"'), reason: id.name);
    for (final banned in ['<text', 'style=', 'class=', 'Gradient', 'opacity=', 'width="1', 'height="1']) {
      expect(s.contains(banned), isFalse, reason: '${id.name} has $banned');
    }
    expect(s.length, lessThan(8192), reason: id.name);
  }
});
test('every colour is a known key', () {
  final hex = RegExp(r'#([0-9A-Fa-f]{6})\b');
  for (final id in HxDoodleId.values) {
    for (final m in hex.allMatches(File(id.asset).readAsStringSync())) {
      expect(HxDoodleColors.dayKeys, contains(int.parse(m[1]!, radix: 16)), reason: '${id.name} ${m[0]}');
    }
  }
});
test('line widths stay in the kit', () {
  // every stroke-width in every file is 2, 2.2 or 1.8
});
```

- [ ] **Step 2: Run it and see it fail** (no assets, no enum).
- [ ] **Step 3: Create the SVGs by extraction, not redrawing.** With `read_file` (paths) save canvas boards `project/SageDoodles.dc.html` and `project/SageGuide.dc.html` into the scratchpad. A throwaway script (kept out of the repo) cuts each `<svg ... viewBox="0 0 120 120" ... aria-label="<label>">` from the first grid of `SageDoodles` (the 10 labelled ones; the pairs inside the greeting cards are copies) and the third readiness card of `SageGuide` (blob `#E4E0EE`, phone `rect x="80" y="20"`) as `rough_night`. Normalise: wrap as `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120">…</svg>`, drop `width`, `height`, `role`, `aria-*`, every `opacity="1"`. In `sleep.svg` replace the two `<text>` z letters with `<path d="M77 28h6l-6 7h6M88 19h4l-4 5h4" fill="none" stroke="#1F4D3A" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>`. Add the declaration to `pubspec.yaml`, then `HxDoodleId` with `asset` and `label`.
- [ ] **Step 4: Run the tests.** Expected: PASS. If `every colour is a known key` names a colour, add it to the Task 2 table (day and night value) instead of editing the SVG.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): the 11 Sage drawings as SVG assets"`

---

### Task 4: `HxDoodle` widget

**Files:**
- Create: `lib/design_system/components/hx_doodle.dart`
- Modify: `lib/design_system/components/components.dart` (export it and `hx_doodle/hx_doodle_id.dart`)
- Test: `test/design_system/hx_doodle_test.dart`

**Interfaces:**
- Consumes: `HxDoodleId`, `HxDoodleColors`, `context.hx`, `Theme.of(context).brightness`.
- Produces: `class HxDoodle extends StatelessWidget { const HxDoodle(this.id, {super.key, this.size = 120, this.semanticLabel}); }`. Builds `SvgPicture.asset(id.asset, width: size, height: size, colorMapper: HxDoodleColors.of(context.hx, brightness), semanticsLabel: semanticLabel, excludeFromSemantics: semanticLabel == null)`.

- [ ] **Step 1: Write the failing tests** (helper `pumpDoodle(tester, id, {design, brightness})` wraps in `MaterialApp` with `AppTheme` for that design and `tester.runAsync` + `pumpAndSettle` so the asset loads)

```dart
testWidgets('draws the asset at the requested size', (t) async {
  await pumpDoodle(t, HxDoodleId.coffee, size: 96);
  final svg = t.widget<SvgPicture>(find.byType(SvgPicture));
  expect(svg.width, 96); expect(svg.height, 96);
});
testWidgets('recolours when the palette changes', (t) async {
  await pumpDoodle(t, HxDoodleId.squatDay, brightness: Brightness.light);
  final day = t.widget<SvgPicture>(find.byType(SvgPicture)).colorMapper;
  await pumpDoodle(t, HxDoodleId.squatDay, brightness: Brightness.dark);
  expect(t.widget<SvgPicture>(find.byType(SvgPicture)).colorMapper, isNot(day));
});
testWidgets('is hidden from semantics unless labelled', (t) async {
  await pumpDoodle(t, HxDoodleId.water);
  expect(find.bySemanticsLabel('Water'), findsNothing);
  await pumpDoodle(t, HxDoodleId.water, semanticLabel: 'Water');
  expect(find.bySemanticsLabel('Water'), findsOneWidget);
});
testWidgets('every drawing renders in both palettes without errors', (t) async {
  for (final id in HxDoodleId.values) {
    for (final b in Brightness.values) { await pumpDoodle(t, id, brightness: b); expect(t.takeException(), isNull, reason: '${id.name} $b'); }
  }
});
```

- [ ] **Step 2: Run it and see it fail.**
- [ ] **Step 3: Implement `HxDoodle`** as specified.
- [ ] **Step 4: Run it.** Expected: PASS.
- [ ] **Step 5: Look at the drawings.** Write a throwaway test (not committed) that renders all 11 drawings in a 4 × 3 grid, day and night, to PNG via `RepaintBoundary.toImage`, save to `/private/tmp/claude-501/s/502639213847/scratchpad/doodle-sheet-{day,night}.png`, and open both with Read. Compare against the canvas board: text-free, blob behind figure, nothing black or missing, `sleep` shows its two z's. Fix SVG or table, not the widget.
- [ ] **Step 6: Commit.** `git commit -m "feat(design): HxDoodle widget"`

---

### Task 5: `HxReadinessPose`

**Files:**
- Create: `lib/design_system/components/hx_doodle/hx_readiness_pose.dart`
- Modify: `lib/design_system/components/components.dart` (export it)
- Test: `test/design_system/hx_readiness_pose_test.dart`

**Interfaces:**
- Consumes: `HxDoodleId`.
- Produces: `enum HxReadinessPose { good, okay, rough; HxDoodleId get doodle; static HxReadinessPose fromScore(num score); }`. `good` is `wakeUp`, `okay` is `coffee`, `rough` is `roughNight`. Bands on a 0–100 score: `>= 75` good, `50..74.99` okay, `< 50` rough (canvas examples: 86, 64, 38). These cut-points are a heuristic of this plan; S3 owns the final copy and may retune. A NaN score is `okay` (neutral); scores outside 0–100 are clamped.

- [ ] **Step 1: Write the failing test**

```dart
test('bands follow the canvas examples', () {
  expect(HxReadinessPose.fromScore(86), HxReadinessPose.good);
  expect(HxReadinessPose.fromScore(75), HxReadinessPose.good);
  expect(HxReadinessPose.fromScore(64), HxReadinessPose.okay);
  expect(HxReadinessPose.fromScore(50), HxReadinessPose.okay);
  expect(HxReadinessPose.fromScore(38), HxReadinessPose.rough);
  expect(HxReadinessPose.fromScore(49.9), HxReadinessPose.rough);
});
test('odd scores never throw', () {
  expect(HxReadinessPose.fromScore(double.nan), HxReadinessPose.okay);
  expect(HxReadinessPose.fromScore(-5), HxReadinessPose.rough);
  expect(HxReadinessPose.fromScore(140), HxReadinessPose.good);
});
test('each pose maps to its drawing', () {
  expect(HxReadinessPose.good.doodle, HxDoodleId.wakeUp);
  expect(HxReadinessPose.okay.doodle, HxDoodleId.coffee);
  expect(HxReadinessPose.rough.doodle, HxDoodleId.roughNight);
});
```

- [ ] **Step 2: Run it and see it fail.**
- [ ] **Step 3: Implement the enum.**
- [ ] **Step 4: Run it.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): HxReadinessPose maps a score to a drawing"`

---

### Task 6: `HxEmptyFigure` and four empty states

**Files:**
- Create: `lib/design_system/components/hx_empty_figure.dart`
- Modify: `lib/design_system/components/components.dart` (export)
- Modify (swap the `Icon` for `HxEmptyFigure`, nothing else):
  - `lib/features/analytics/presentation/views/personal_records_view.dart` `_EmptyState` (`Icons.emoji_events_outlined`, 48) → `newPr`
  - `lib/features/workouts/presentation/views/templates_view.dart` `_EmptyState` (`Icons.folder_copy_outlined`, 48, `AppColors.primary`) → `squatDay`
  - `lib/features/profile/presentation/custom_foods_view.dart` (`Icons.restaurant_rounded`, 48, `hx.secondary` at 0.5) → `meals`
  - `lib/features/profile/presentation/custom_recipes_view.dart` (`Icons.menu_book_rounded`, 48, `hx.secondary` at 0.5) → `meals`
- Test: `test/design_system/hx_empty_figure_test.dart`

**Interfaces:**
- Consumes: `HxDoodle`, `context.hxLook.showsDoodles`.
- Produces: `class HxEmptyFigure extends StatelessWidget { const HxEmptyFigure({super.key, required this.doodle, required this.icon, this.iconSize = 48, this.iconColor, this.size = 112}); }`. If `showsDoodles` it returns `HxDoodle(doodle, size: size)`; otherwise exactly `Icon(icon, size: iconSize, color: iconColor)`.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('standard renders the original icon and no doodle', (t) async {
  await pumpUnder(t, HxDesign.standard, const HxEmptyFigure(doodle: HxDoodleId.newPr, icon: Icons.emoji_events_outlined, iconColor: Color(0xFF123456)));
  final icon = t.widget<Icon>(find.byType(Icon));
  expect(icon.icon, Icons.emoji_events_outlined); expect(icon.size, 48); expect(icon.color, const Color(0xFF123456));
  expect(find.byType(HxDoodle), findsNothing);
});
testWidgets('sage renders the doodle and no icon', (t) async { /* find HxDoodle, no Icon */ });
testWidgets('fits a narrow box at large text', (t) async {
  // 280 px wide Column: HxEmptyFigure + two Text lines, textScaler 2.0, Sage; expect takeException() isNull
});
```

- [ ] **Step 2: Run it and see it fail.**
- [ ] **Step 3: Implement `HxEmptyFigure`, then make the four call-site swaps.** Keep each site's own `iconSize`, `iconColor` and spacing so Standard is byte-for-byte the same widget tree plus one wrapper.
- [ ] **Step 4: Run the new test and `dart analyze lib test`.** Expected: PASS, no new warnings.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): empty states draw a figure in Sage"`

---

### Task 7: verify, document, merge, install

**Files:**
- Modify: `docs/simplified-sage-plan-2026-12-20.md` (S2 row links this plan; add "S2 as built")
- Modify: `DEBT.md` (only if something was knowingly left)

- [ ] **Step 1: Whole suite and checks** from the internal clone: `~/flutter-3.44/bin/flutter test` (about 8 min) all green; `~/flutter-3.44/bin/dart analyze lib test tool scripts docs` clean; `~/flutter-3.44/bin/dart run tool/check_structure.dart` clean. Quote the totals in the hand-off. `git diff master --stat -- lib` must touch only `design_system/` and the four call-site files.
- [ ] **Step 2: Standard check.** `git diff master -- lib/features` shows only `Icon(` → `HxEmptyFigure(` swaps and the import line, no other change.
- [ ] **Step 3: Docs.** Add "S2 as built" (differences from this plan, the 11-not-13 file count, the pose cut-points, sites not yet given figures: sleep and steps chart empties, weekly reports, supplements) to the Sage plan; link this plan in its phase table. Commit `docs: Simplified S2 as built`.
- [ ] **Step 4: Merge.** `git checkout master && git merge --no-ff feature/simplified-s2 -m "Merge feature/simplified-s2: Simplified S2 (drawing kit)"`, then bring `master` to the SSD repo the same way S1 did (`ssd` remote). No push to `origin`. Delete the feature branch.
- [ ] **Step 5: Install on the iPhone.** Release build from the clone with the three `--dart-define`s from `.vscode/launch.json` (CLAUDE.md "iOS builds"); `strings …/App.framework/App | grep -c 'supabase.co --dart-define'` prints 0; `xcrun devicectl list devices`; if reachable, `xcrun devicectl device install app --device <id> build/ios/iphoneos/Runner.app`. If the phone is unreachable, ask before the cloudflared over-the-air route. Free rebuildable files first if the disk is under 3 GB (internal disk is at 98%).
- [ ] **Step 6: Hand off.** Send the day and night contact sheets and say which four screens show figures in Sage (Settings → Appearance → Design → Simplified · Sage; PRs, workout templates, custom foods and recipes when empty).
