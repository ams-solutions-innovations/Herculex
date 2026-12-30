import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Width of a half card on a 360 px phone: 24 px page padding, 16 px gap.
const double halfCardWidth = (360 - 48 - 16) / 2;

/// The palette [pumpCard] builds [design] with.
HxColors paletteOf(HxDesign design, Brightness brightness) =>
    HxColors.of(brightness, AppColorTheme.classicBlue, design);

bool _fontsLoaded = false;

/// The app's own fonts. The test font draws every letter as a full square, so
/// with it a card overflows long before it does on a phone.
Future<void> loadAppFonts() async {
  if (_fontsLoaded) return;
  _fontsLoaded = true;
  for (final family in [
    'Manrope',
    'SpaceGrotesk',
    'Outfit',
    'Inter',
    'PlusJakartaSans',
    'Figtree',
  ]) {
    final bytes = File('assets/fonts/$family-Variable.ttf').readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

/// Pumps one dashboard card. Give [width] for a half-width slot and [height]
/// for a stack, which has a fixed height; without it the card sizes itself.
Future<void> pumpCard(
  WidgetTester t,
  Widget card, {
  HxDesign design = HxDesign.sage,
  Brightness brightness = Brightness.light,
  List<Override> overrides = const [],
  Size size = const Size(390, 844),
  double textScale = 1,
  double? width,
  double? height,
  Map<String, Object> prefs = const {},
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.runAsync(loadAppFonts);
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SharedPreferences.getInstance();

  // Cards still read some colours through the AppColors shim, so point it at
  // the same palette and put it back afterwards.
  final (oldBrightness, oldDesign) = (AppColors.brightness, AppColors.design);
  AppColors.brightness = brightness;
  AppColors.design = design;
  addTearDown(() {
    AppColors.brightness = oldBrightness;
    AppColors.design = oldDesign;
  });

  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        sharedPreferencesProvider.overrideWithValue(store),
        ...overrides,
      ],
      child: MaterialApp(
        theme: AppTheme.buildTheme(
          brightness,
          AppColorTheme.classicBlue,
          design,
        ),
        themeAnimationDuration: Duration.zero,
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: w!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width ?? size.width - 48,
              height: height,
              child: height == null ? SingleChildScrollView(child: card) : card,
            ),
          ),
        ),
      ),
    ),
  );
  // Streams and futures deliver, drawings load.
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 20)),
  );
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

/// Every opaque box colour inside [scope], outermost first. A gradient box
/// has no colour and is skipped.
List<Color> boxFills(WidgetTester t, Finder scope) => [
  for (final box in t.widgetList<DecoratedBox>(
    find.descendant(of: scope, matching: find.byType(DecoratedBox)),
  ))
    if (box.decoration case BoxDecoration(:final color?)) color,
];

/// Whether [scope]'s own surface (its outermost decorated box) is [fill].
bool wears(WidgetTester t, Finder scope, Color fill) {
  final box = t.widget<DecoratedBox>(
    find.descendant(of: scope, matching: find.byType(DecoratedBox)).first,
  );
  final d = box.decoration as BoxDecoration;
  return d.color == fill && d.gradient == null;
}

/// WCAG contrast of two opaque colours.
double contrastOf(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// The colour under [text]: the nearest decorated box above it inside
/// [scope] (a chip, a row), laid over [paper].
Color _under(Element text, Element scope, Color paper) {
  Color? fill;
  text.visitAncestorElements((e) {
    if (e.widget case DecoratedBox(decoration: BoxDecoration(:final color?))) {
      fill = color;
      return false;
    }
    return e != scope;
  });
  return fill == null ? paper : Color.alphaBlend(fill!, paper);
}

/// Every text inside [scope] with an explicit colour that falls under 4.5:1
/// on what it sits on, as `"text": ratio`. Text on a surface that is not a
/// decorated box (a filled button) must be left out by naming it in [skip].
List<String> dimTexts(
  WidgetTester t,
  Finder scope,
  Color paper, {
  Set<String> skip = const {},
}) {
  final found = <String>[];
  for (final element
      in find.descendant(of: scope, matching: find.byType(Text)).evaluate()) {
    final text = element.widget as Text;
    final color = text.style?.color;
    if (text.data == null || color == null || skip.contains(text.data)) {
      continue;
    }
    final under = _under(element, scope.evaluate().first, paper);
    final ratio = contrastOf(Color.alphaBlend(color, under), under);
    if (ratio < 4.5) found.add('"${text.data}": ${ratio.toStringAsFixed(2)}');
  }
  return found;
}
