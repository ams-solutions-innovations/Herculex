# Simplified S1: Sage foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Settings → Appearance → Design offers Standard and Simplified · Sage. Choosing Sage reskins the whole app (colours, fonts, flat cards, nav pill with label) without moving anything.

**Architecture:** A new `HxDesign` enum is passed through the one place every colour already comes from, `HxColors.of`. So `context.hx`, `AppTheme` and the ~2,000 legacy `AppColors.*` reads all switch at once. A second `ThemeExtension`, `HxLook`, carries the non-colour differences (fonts, card radius, glass on/off). Components read `context.hxLook`; they never check the design directly.

**Tech Stack:** Flutter 3.44 (`~/flutter-3.44/bin/flutter`), Riverpod StateNotifier, SharedPreferences (synced key), bundled variable fonts.

**Spec:** [docs/simplified-sage-plan-2026-12-20.md](../../simplified-sage-plan-2026-12-20.md) (decisions D1–D9, phase S1) and the canvas boards "Sage night" and "Settings · Standard / Simplified".

## Global Constraints

- Branch `feature/simplified-sage`, worktree `../Herculex-simplified`. Never switch branches in `../Herculex` (another session runs Wave 3 there).
- Standard must be pixel-identical to today. Every Standard palette, font and radius stays as it is.
- No schema change. No change to `theme_mode` (it stays per device).
- Stored values: SharedPreferences key `app_design`, values `standard` | `sage`; an unknown or missing value means `standard`. Never rename enum values (synced).
- `design_system/` must not import `features/`. Imports are `package:herculex/...`. No hand-written file over 600 lines (`hx_colors.dart` is at 596).
- Sage day colours: page `#F3EDE1`, card `#FBF7EF`, ink `#1C2B22`, muted `#4E5C50`, forest `#1F4D3A`, mint `#CFE3C8`, clay `#E07A3F`, line `#E6E0D0`.
- Sage night colours: page `#13221A`, card `#1C3127`, raised `#24402F`, ink `#EDE6D6`, muted `#A9B5A8`, moss `#8FBF9F`, clay `#D9844F`, line `#2C4636`, nav `#0C1611`.
- Fonts: Sage display `Outfit`, body `Inter` (variable TTFs, SIL OFL 1.1, licence files next to them in `assets/fonts/`). Standard keeps `SpaceGrotesk` / `Manrope`.
- Analyze with `~/flutter-3.44/bin/dart analyze lib test tool scripts docs` (whole-project analyze crashes on the Mac). Format only touched files.

## Review Focus

1. **Theme switch while a sheet or pushed screen is open.** Expect: the app rebuilds once (the `ValueKey`) and lands on the same route, not a blank or half-themed screen. Task 6 test `appThemeKey changes when only the design changes`.
2. **A Standard colour theme is kept while in Sage.** Expect: going Sage → Standard brings back the theme the user had (e.g. Pinky), not Classic Blue. Task 5 test `switching design keeps the stored colour theme`.
3. **A second device on an older build reads `app_design: sage`.** Expect: it ignores the unknown key and stays on its own look; no crash. Old builds never read the key, and Task 5's `unknown value falls back to standard` covers a future value on this build.
4. **Text on Sage surfaces stays readable in both brightnesses.** Expect: every text token ≥ 4.5:1 on page and card. Task 2 contrast test.
5. **Reduced motion and web.** Expect: the Sage nav works with reduced motion (no new animation in S1), and web gets Sage colours with the rail's existing shape. Task 8 test `HxNavRail uses palette colours under Sage`.

---

### Task 1: `HxDesign` enum

**Files:**
- Create: `lib/design_system/tokens/hx_design.dart`
- Modify: `lib/design_system/tokens/tokens.dart` (export it)
- Test: `test/design_system/hx_design_test.dart`

**Interfaces:**
- Produces: `enum HxDesign { standard('Standard'), sage('Simplified · Sage'); final String label; bool get isSimplified; static HxDesign fromStored(String? name) }`

- [ ] **Step 1: Write the failing test**

```dart
test('fromStored maps names and falls back to standard', () {
  expect(HxDesign.fromStored('sage'), HxDesign.sage);
  expect(HxDesign.fromStored('standard'), HxDesign.standard);
  expect(HxDesign.fromStored(null), HxDesign.standard);
  expect(HxDesign.fromStored('frost'), HxDesign.standard);
});
test('isSimplified is true only for non-standard designs', () {
  expect(HxDesign.standard.isSimplified, isFalse);
  expect(HxDesign.sage.isSimplified, isTrue);
});
```

- [ ] **Step 2: Run it and see it fail.** `~/flutter-3.44/bin/flutter test test/design_system/hx_design_test.dart`. Expected: compile error, `HxDesign` undefined.
- [ ] **Step 3: Implement the enum** in `hx_design.dart` (plain Dart plus `package:flutter/foundation.dart` at most) and export it from `tokens.dart`.
- [ ] **Step 4: Run the test.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): HxDesign enum for Standard / Simplified"`

---

### Task 2: Sage palettes behind `HxColors.of`

**Files:**
- Create: `lib/design_system/tokens/hx_colors/_sage_palettes.part.dart` (`const HxColors _sageDay`, `_sageNight`)
- Create: `lib/design_system/tokens/hx_colors/_context.part.dart` (move the `HxColorsContext` extension here unchanged, to keep `hx_colors.dart` under 600 lines)
- Modify: `lib/design_system/tokens/hx_colors.dart` (two `part` lines, `of()` signature)
- Test: `test/design_system/sage_palette_test.dart`

**Interfaces:**
- Consumes: `HxDesign` (Task 1).
- Produces: `static HxColors of(Brightness brightness, [AppColorTheme theme = AppColorTheme.classicBlue, HxDesign design = HxDesign.standard])`. If `design == HxDesign.sage`, it returns `_sageDay` / `_sageNight` and ignores `theme`; otherwise it behaves exactly as today.

Palette values (field → day / night):

| field | day | night |
| --- | --- | --- |
| gradientTop, gradientMid, gradientBottom, background | `F3EDE1` | `13221A` |
| primary | `1F4D3A` | `8FBF9F` |
| primaryText | `1F4D3A` | `9CC9AA` |
| primaryContainer | `CFE3C8` | `24402F` |
| onPrimary | `FFFFFF` | `13221A` |
| onSurface | `1C2B22` | `EDE6D6` |
| onSurfaceVariant | `4E5C50` | `A9B5A8` |
| secondary | `6B776D` | `8E9C90` |
| tertiary | `A3AC9F` | `5E6E62` |
| surfaceContainer | `FBF7EF` | `1C3127` |
| surfaceContainerLowest | `FFFFFF` | `0C1611` |
| surfaceVariant | `EAE3D4` | `24402F` |
| outline | `D8D1BF` | `3A5646` |
| outlineVariant | `E6E0D0` | `2C4636` |
| domainTraining | `E07A3F` | `D9844F` |
| domainNutrition | `3F7A4E` | `8FBF9F` |
| domainFasting | `2F7F78` | `6FB3AA` |
| domainRecovery | `5B4E8A` | `8E84D8` |
| macroKcal | `1C2B22` | `EDE6D6` |
| macroProtein | `1F4D3A` | `8FBF9F` |
| macroCarbs | `C9A55A` | `C9A55A` |
| macroFat | `E07A3F` | `D9844F` |
| macroFatText | `A84A1F` | `E39A6B` |
| success | `2C6B45` | `7FC79A` |
| warning | `8A5A0B` | `D9A94A` |
| danger | `A63D24` | `F08A70` |
| glassFill | `FBF7EF` | `1C3127` |
| glassBorder | `00000000` | `00000000` |
| quickAdd | `E07A3F` | `D9844F` |

All colours are `Color(0xFF……)` except glassBorder, which is `Color(0x00000000)`.

- [ ] **Step 1: Write the failing tests**

```dart
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

test('sage ignores the colour theme', () {
  final a = HxColors.of(Brightness.light, AppColorTheme.pinky, HxDesign.sage);
  final b = HxColors.of(Brightness.light, AppColorTheme.oceanTeal, HxDesign.sage);
  expect(identical(a, b), isTrue);
  expect(a.background, const Color(0xFFF3EDE1));
  expect(HxColors.of(Brightness.dark, AppColorTheme.pinky, HxDesign.sage).background,
      const Color(0xFF13221A));
});
test('standard is unchanged', () {
  for (final t in AppColorTheme.values) {
    for (final b in Brightness.values) {
      expect(identical(HxColors.of(b, t), HxColors.of(b, t, HxDesign.standard)), isTrue);
    }
  }
  expect(identical(HxColors.of(Brightness.dark, AppColorTheme.vividGreen), HxColors.vividGreenDark), isTrue);
});
test('sage text tokens reach 4.5:1 on page and card', () {
  for (final b in Brightness.values) {
    final p = HxColors.of(b, AppColorTheme.classicBlue, HxDesign.sage);
    for (final fg in [p.onSurface, p.onSurfaceVariant, p.primaryText, p.macroFatText, p.danger, p.success, p.warning]) {
      expect(contrast(fg, p.background), greaterThanOrEqualTo(4.5));
      expect(contrast(fg, p.surfaceContainer), greaterThanOrEqualTo(4.5));
    }
    expect(contrast(p.onPrimary, p.primary), greaterThanOrEqualTo(4.5));
  }
});
```

- [ ] **Step 2: Run the tests and see them fail.** Expected: compile error, `of()` takes no design argument.
- [ ] **Step 3: Implement it.** Add the two part files, the third parameter on `of()` (one early `if (design == HxDesign.sage) return …`), and the import of `hx_design.dart`. Check `wc -l lib/design_system/tokens/hx_colors.dart` ≤ 600.
- [ ] **Step 4: Run the tests and `test/design_system/` + `test/widgets/hx_nav_bar_test.dart`.** Expected: all PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): Sage day and night palettes behind HxColors.of"`

---

### Task 3: `HxLook` extension and bundled fonts

**Files:**
- Create: `lib/design_system/tokens/hx_look.dart`
- Add: `assets/fonts/Outfit-Variable.ttf`, `assets/fonts/Inter-Variable.ttf`, `assets/fonts/OFL-Outfit.txt`, `assets/fonts/OFL-Inter.txt`. Take them from the upstream Google Fonts repos (`google/fonts`: `ofl/outfit/Outfit[wght].ttf`, `ofl/inter/Inter[opsz,wght].ttf`) and rename on copy.
- Modify: `pubspec.yaml` (families `Outfit`, `Inter`, under the existing `fonts:` comment), `lib/design_system/tokens/tokens.dart` (export)
- Test: `test/design_system/hx_look_test.dart`

**Interfaces:**
- Consumes: `HxDesign`, `HxRadius`.
- Produces:

```dart
@immutable
class HxLook extends ThemeExtension<HxLook> {
  const HxLook({required this.design, required this.fontDisplay, required this.fontBody,
      required this.cardRadius, required this.useGlass});
  final HxDesign design;
  final String fontDisplay;   // standard 'SpaceGrotesk', sage 'Outfit'
  final String fontBody;      // standard 'Manrope',      sage 'Inter'
  final double cardRadius;    // standard HxRadius.xl (28), sage 26
  final bool useGlass;        // standard true,           sage false
  static const HxLook standard = …; static const HxLook sage = …;
  static HxLook of(HxDesign design);
  // copyWith() => this; lerp: t < 0.5 ? this : other
}
extension HxLookContext on BuildContext { HxLook get hxLook; } // falls back to HxLook.standard
```

- [ ] **Step 1: Write the failing tests**

```dart
test('HxLook.of picks the design', () {
  expect(HxLook.of(HxDesign.standard).fontDisplay, 'SpaceGrotesk');
  expect(HxLook.of(HxDesign.sage).fontDisplay, 'Outfit');
  expect(HxLook.of(HxDesign.sage).fontBody, 'Inter');
  expect(HxLook.of(HxDesign.sage).useGlass, isFalse);
  expect(HxLook.of(HxDesign.sage).cardRadius, 26);
});
test('Sage font files are bundled and declared', () {
  for (final f in ['Outfit-Variable.ttf', 'Inter-Variable.ttf', 'OFL-Outfit.txt', 'OFL-Inter.txt']) {
    expect(File('assets/fonts/$f').existsSync(), isTrue, reason: f);
  }
  final pubspec = File('pubspec.yaml').readAsStringSync();
  expect(pubspec, contains('family: Outfit'));
  expect(pubspec, contains('family: Inter'));
});
testWidgets('context.hxLook falls back to standard without the extension', (t) async {
  late HxLook seen;
  await t.pumpWidget(Builder(builder: (c) { seen = c.hxLook; return const SizedBox(); }));
  expect(seen, same(HxLook.standard));
});
```

- [ ] **Step 2: Run the tests and see them fail.**
- [ ] **Step 3: Implement `hx_look.dart`, add the font files and the pubspec entries.** Run `~/flutter-3.44/bin/flutter pub get`, then `git restore pubspec.lock` if pub only rewrote it.
- [ ] **Step 4: Run the tests.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): HxLook extension and bundled Outfit/Inter"`

---

### Task 4: `AppTheme` builds from the design

**Files:**
- Modify: `lib/design_system/theme/app_theme.dart`
- Test: `test/design_system/app_theme_design_test.dart`

**Interfaces:**
- Consumes: `HxColors.of(b, theme, design)`, `HxLook.of(design)`.
- Produces: `static ThemeData buildTheme(Brightness brightness, [AppColorTheme colorTheme = AppColorTheme.classicBlue, HxDesign design = HxDesign.standard])`. The theme registers both `HxColors` and `HxLook` as extensions. `AppTheme.fontBody` / `fontDisplay` stay as the Standard constants, because 18 call sites outside the theme use them. S4 decides which of those should follow the design.

- [ ] **Step 1: Write the failing tests**

```dart
test('sage theme uses Sage palette, fonts and card radius', () {
  final t = AppTheme.buildTheme(Brightness.light, AppColorTheme.pinky, HxDesign.sage);
  expect(t.extension<HxColors>()!.background, const Color(0xFFF3EDE1));
  expect(t.extension<HxLook>()!.design, HxDesign.sage);
  expect(t.textTheme.displayLarge!.fontFamily, 'Outfit');
  expect(t.textTheme.bodyMedium!.fontFamily, 'Inter');
  expect(t.colorScheme.primary, const Color(0xFF1F4D3A));
});
test('standard theme is unchanged', () {
  final t = AppTheme.buildTheme(Brightness.dark, AppColorTheme.vividGreen);
  expect(t.extension<HxLook>(), same(HxLook.standard));
  expect(t.textTheme.displayLarge!.fontFamily, 'SpaceGrotesk');
  expect(t.textTheme.bodyMedium!.fontFamily, 'Manrope');
  expect(t.extension<HxColors>(), same(HxColors.vividGreenDark));
});
```

- [ ] **Step 2: Run the tests and see them fail.**
- [ ] **Step 3: Implement.** Thread `design` through `_buildTheme`, resolve `look = HxLook.of(design)`, and replace the `fontBody`/`fontDisplay` uses inside `_buildTheme` and `_buildTextTheme` with `look.fontBody`/`look.fontDisplay` (pass `look` into `_buildTextTheme`). Use `look.cardRadius` wherever the theme sets a card or dialog radius from `HxRadius.xl`. Keep `lightThemeWith`/`darkThemeWith` as they are (Standard).
- [ ] **Step 4: Run the new tests and every test that calls `AppTheme.`** (`grep -rl "AppTheme\." test`). Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): AppTheme builds Sage fonts and palette"`

---

### Task 5: `appDesignProvider` and the synced key

**Files:**
- Modify: `lib/design_system/theme/theme_provider.dart` (provider and notifier)
- Modify: `lib/design_system/theme/colors.dart` (`static HxDesign design = HxDesign.standard;`, and `_p` passes it)
- Modify: `lib/main.dart:95-102` (seed `AppColors.design` from prefs before the first frame, next to `colorTheme`)
- Modify: `lib/app/synced_preferences.dart` (add `AppDesignNotifier.prefsKey` to `SyncedPreferenceKeys.exact`)
- Test: `test/design_system/app_design_provider_test.dart`

**Interfaces:**
- Produces:

```dart
final appDesignProvider = StateNotifierProvider<AppDesignNotifier, HxDesign>(…);
class AppDesignNotifier extends StateNotifier<HxDesign> {
  static const prefsKey = 'app_design';
  void set(HxDesign design); // writes design.name, sets AppColors.design
}
```

- [ ] **Step 1: Write the failing tests** (override `sharedPreferencesProvider` with `SharedPreferences.setMockInitialValues`, as the existing provider tests do)

```dart
test('reads sage from prefs and seeds AppColors.design', …
  // prefs {'app_design': 'sage'} → container.read(appDesignProvider) == HxDesign.sage; AppColors.design == HxDesign.sage
test('unknown value falls back to standard', …  // {'app_design': 'frost'} → HxDesign.standard
test('set persists and updates the shim', …     // set(sage) → prefs.getString('app_design') == 'sage'; AppColors.background == const Color(0xFFF3EDE1) with brightness light
test('switching design keeps the stored colour theme', … // prefs {'app_color_theme': 'pinky'}; set(sage) then set(standard) → appColorThemeProvider == pinky; AppColors.primary == HxColors.pinkyLight.primary
test('app_design follows the account', () => expect(SyncedPreferenceKeys.isSynced('app_design'), isTrue));
```

Reset `AppColors.design = HxDesign.standard` in `tearDown`, because it is a global.

- [ ] **Step 2: Run the tests and see them fail.**
- [ ] **Step 3: Implement**, mirroring `appColorThemeProvider` (initial from `HxDesign.fromStored`, set `AppColors.design` in the provider body and in `set`). In `widgetThemeSyncControllerProvider`, pass the design to both `HxColors.of` calls **only when** `appearance.colorTheme == null`: an explicit widget theme stays a Standard palette.
- [ ] **Step 4: Run the tests plus `test/app/`.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): appDesignProvider, synced app_design key"`

---

### Task 6: Wire the design into `HerculexApp`

**Files:**
- Modify: `lib/app/app.dart:1386-1419`
- Create: `lib/app/app_theme_key.dart` (`String appThemeKey(ThemeMode mode, Brightness effective, AppColorTheme theme, HxDesign design)`)
- Test: `test/app/app_theme_key_test.dart`

**Interfaces:**
- Consumes: `appDesignProvider`, `AppTheme.buildTheme(b, theme, design)`.

- [ ] **Step 1: Write the failing test**

```dart
test('appThemeKey changes when only the design changes', () {
  final a = appThemeKey(ThemeMode.system, Brightness.light, AppColorTheme.classicBlue, HxDesign.standard);
  final b = appThemeKey(ThemeMode.system, Brightness.light, AppColorTheme.classicBlue, HxDesign.sage);
  expect(a, isNot(b));
  expect(a, 'system_light_classicBlue_standard');
});
```

- [ ] **Step 2: Run it and see it fail.**
- [ ] **Step 3: Implement.** In `build`: `final design = ref.watch(appDesignProvider);`, `AppColors.design = design;`, `key: ValueKey(appThemeKey(...))`, and pass `design` to both `buildTheme` calls. The `ValueKey` hack is Phase 9's to remove, so leave the comment and the mechanism as they are.
- [ ] **Step 4: Run the test, then the whole suite** (`~/flutter-3.44/bin/flutter test > /tmp/s1-t6.txt 2>&1; tr '\r' '\n' < /tmp/s1-t6.txt | grep -E "^\+[0-9]+|Some tests failed|All tests passed" | tail -3`). Expected: All tests passed (≈5,912 + new). Then `git restore outputs/`.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): app rebuilds in the chosen design"`

---

### Task 7: Flat surfaces in Sage (no blur)

**Files:**
- Modify: `lib/design_system/components/hx_glass.dart`
- Test: `test/design_system/hx_glass_design_test.dart`

**Interfaces:**
- Consumes: `context.hxLook.useGlass`.
- Behaviour: when `useGlass` is false, draw no `BackdropFilter` and no `ClipPath`. Draw a `DecoratedBox` with `fill ?? hx.surfaceContainer` at full opacity, the same radius or shape, no border unless `borderColor` is passed, and a neutral shadow `BoxShadow(color: Color(0x1A1C2B22), blurRadius: 20, offset: Offset(0, 8), spreadRadius: -14)` (the canvas card shadow; it is ink-tinted, never coloured). `GlassContainer` delegates to `HxGlass`, so it follows.

- [ ] **Step 1: Write the failing tests** (pump inside `MaterialApp(theme: AppTheme.buildTheme(Brightness.light, AppColorTheme.classicBlue, design))`)

```dart
testWidgets('standard keeps the blur', …   // find.byType(BackdropFilter) findsOneWidget
testWidgets('sage draws a flat card', …    // find.byType(BackdropFilter) findsNothing; the DecoratedBox color == Color(0xFFFBF7EF)
testWidgets('sage keeps an explicit fill', … // HxGlass(fill: Color(0xFF1F4D3A)) → that colour, opaque
```

- [ ] **Step 2: Run them and see them fail.**
- [ ] **Step 3: Implement** with an early branch in `build`.
- [ ] **Step 4: Run them plus `test/widgets/`.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): flat paper surfaces instead of glass in Sage"`

---

### Task 8: Sage nav pill (label on the current page)

**Files:**
- Modify: `lib/design_system/components/hx_nav_bar.dart` (411 lines. If the Sage branch pushes it past 600, put the Sage pill in `hx_nav_bar/_sage_pill.part.dart`)
- Modify: `lib/design_system/components/hx_nav_rail.dart` (colours only: it must read `context.hx`, not hard-coded glass, so Sage shows. No shape change.)
- Test: `test/design_system/hx_nav_bar_sage_test.dart`

**Interfaces:**
- Consumes: `context.hxLook`, `context.hx`, the existing `HxNavBar.destinations` (labels Dashboard, Nutrition, Sleep, Workouts, Profile).
- Behaviour when `!useGlass`:
  - The bar is a solid pill, `68` high, radius `34`. Its colour is `hx.onSurface` in day and `#0C1611` (`hx.surfaceContainerLowest`) at night.
  - The selected item is a pill `52` high, filled `hx.background` (day) or `hx.surfaceVariant` (night), with the icon and the destination's label (Inter 14, w600, `hx.onSurface`). The label for Dashboard reads **"Home"** in Sage only.
  - Other items are icon-only, in `hx.tertiary`.
  - The quick-add "+" stays a separate circle filled `hx.quickAdd`, icon `hx.onPrimary`.
  - The selection slide uses the existing animation and duration. There is no new motion in S1, and reduced motion behaves as today.
  - Semantics: each item keeps its tooltip or label, and the selected one is marked selected.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('sage shows the current page label', …   // index 2 → find.text('Sleep') findsOneWidget; find.text('Nutrition') findsNothing
testWidgets('sage calls the dashboard Home', …        // index 0 → find.text('Home') findsOneWidget
testWidgets('sage nav has no blur', …                 // find.descendant(of: find.byType(HxNavBar), matching: find.byType(BackdropFilter)) findsNothing
testWidgets('standard nav is unchanged', …            // standard theme → no visible label text; BackdropFilter present
testWidgets('HxNavRail uses palette colours under Sage', … // Sage day theme → the rail's surface colour == Color(0xFFFBF7EF) (hx.surfaceContainer), no BackdropFilter
```

- [ ] **Step 2: Run them and see them fail.**
- [ ] **Step 3: Implement** a Sage branch in `_HxNavBarState.build` (or the part file). Keep the hit areas ≥ 44 px.
- [ ] **Step 4: Run them plus `test/widgets/hx_nav_bar_test.dart`, `test/design_system/hx_nav_rail_test.dart` and `test/features/shell/`.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(design): Sage nav pill names the current page"`

---

### Task 9: Design picker in Appearance

**Files:**
- Create: `lib/features/settings/presentation/widgets/design_toggle.dart` (`AppDesignToggle`; `appearance_toggles.dart` is 512 lines, so the new widget gets its own file)
- Modify: `lib/features/settings/presentation/appearance_settings_view.dart`
- Modify: `lib/features/settings/presentation/widgets/appearance_toggles.dart:464` (the second `AppColorTheme` row: hide it in Sage, as in the view)
- Test: `test/features/settings/design_toggle_test.dart`

**Interfaces:**
- Consumes: `appDesignProvider`, `showHxPicker`.
- Behaviour:
  - A new first row, **"Design"** (icon `Icons.style_outlined`), shows the current `HxDesign.label`. It opens `showHxPicker<HxDesign>` with both values. Under each value is a one-line note:
    - Standard: "Glass, nine colour themes".
    - Simplified · Sage: "Calm paper cards, drawings, day and night".
  - While Sage is active, the **"App Colors"** row is replaced by a read-only row **"Style"**, trailing "Sage". The stored colour theme is kept untouched, so it comes back when Standard is chosen.
  - Theme (Light / Dark / System) and Notification Theme are unchanged.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('picking Sage sets the design and hides App Colors', …
  // tap 'Design' → tap 'Simplified · Sage' → container.read(appDesignProvider) == HxDesign.sage;
  // find.text('App Colors') findsNothing; find.text('Style') findsOneWidget
testWidgets('Standard shows App Colors again with the old theme', …
  // prefs app_color_theme=pinky, app_design=sage → pick Standard → find.text('App Colors') findsOneWidget; trailing shows 'Pinky'
```

- [ ] **Step 2: Run them and see them fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run them plus `test/features/settings/`.** Expected: PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(settings): Design picker: Standard or Simplified · Sage"`

---

### Task 10: Verify, record, hand over

**Files:**
- Modify: `CONTEXT.md` (session note), `DEBT.md` (the hard-coded colours that clash with cream, found in step 3, for S4), `docs/simplified-sage-plan-2026-12-20.md` (S1 "as built"), `docs/ui-rework/ROADMAP.md` (one line under Phase 9: `AppColors.design` exists and goes with the shim)

- [ ] **Step 1: Full checks.**
  - `~/flutter-3.44/bin/flutter test > /tmp/s1.txt 2>&1`: all pass.
  - `~/flutter-3.44/bin/dart analyze lib test tool scripts docs > /tmp/s1a.txt 2>&1`: 0 errors and no new warnings in touched files.
  - `~/flutter-3.44/bin/dart run tool/check_structure.dart`: no new violations.
  - Then `git restore outputs/`.
- [ ] **Step 2: Build and install.** Make an APFS clone at `~/AMSSolutions/Herculex-ios`, check out `feature/simplified-sage` there, and build iOS release with the three `--dart-define`s. The `strings` check must print 0. Install over the air (ask the founder first).
- [ ] **Step 3: Screen pass, in Sage day and Sage night.** Take a screenshot of each tab plus Log weight, the rambler, the Customize Dashboard sheet and a workout in progress. List every spot where a hard-coded colour fights the cream (white-on-cream, glass leftovers, blue accents) in `DEBT.md` under "Sage S4", with file:line.
- [ ] **Step 4: Todoist.** Add a "Check on the phone: Simplified S1" task listing:
  - switch Standard ↔ Sage, and day ↔ night;
  - the colour theme comes back after returning to Standard;
  - the nav label shows on each tab;
  - Sleep, Log weight and the rambler are readable.
- [ ] **Step 5: Commit** the docs (`docs: Simplified S1 as built`). Don't merge: `feature/simplified-sage` merges after Wave 3, on the founder's go.
