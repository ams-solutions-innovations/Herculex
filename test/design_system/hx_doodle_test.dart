import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_doodle/hx_doodle_colors.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

Future<void> pumpDoodle(
  WidgetTester t,
  HxDoodleId id, {
  Brightness brightness = Brightness.light,
  double size = 120,
  String? semanticLabel,
  bool onBrightFill = false,
}) async {
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(
        brightness,
        AppColorTheme.classicBlue,
        HxDesign.sage,
      ),
      home: Scaffold(
        body: Center(
          child: HxDoodle(
            id,
            size: size,
            semanticLabel: semanticLabel,
            onBrightFill: onBrightFill,
          ),
        ),
      ),
    ),
  );
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pumpAndSettle(); // lets the theme animation finish
}

Object? mapperOf(WidgetTester t) =>
    (t.widget<SvgPicture>(find.byType(SvgPicture)).bytesLoader
            as SvgAssetLoader)
        .colorMapper;

void main() {
  testWidgets('draws the asset at the requested size', (t) async {
    await pumpDoodle(t, HxDoodleId.coffee, size: 96);
    final svg = t.widget<SvgPicture>(find.byType(SvgPicture));
    expect(svg.width, 96);
    expect(svg.height, 96);
    expect(
      (svg.bytesLoader as SvgAssetLoader).assetName,
      HxDoodleId.coffee.asset,
    );
  });

  testWidgets('recolours when the palette changes', (t) async {
    await pumpDoodle(t, HxDoodleId.squatDay);
    final day = mapperOf(t);
    await pumpDoodle(t, HxDoodleId.squatDay, brightness: Brightness.dark);
    expect(mapperOf(t), isNot(day));
  });

  testWidgets('a drawing on a bright fill keeps dark ink at night', (t) async {
    await pumpDoodle(
      t,
      HxDoodleId.wakeUp,
      brightness: Brightness.dark,
      onBrightFill: true,
    );
    final day = HxColors.of(
      Brightness.light,
      AppColorTheme.classicBlue,
      HxDesign.sage,
    );
    expect(mapperOf(t), HxDoodleColors.of(day, Brightness.light));
  });

  testWidgets('is hidden from semantics unless labelled', (t) async {
    await pumpDoodle(t, HxDoodleId.water);
    expect(find.bySemanticsLabel('Water'), findsNothing);
    await pumpDoodle(t, HxDoodleId.water, semanticLabel: 'Water');
    expect(find.bySemanticsLabel('Water'), findsOneWidget);
  });

  testWidgets('every drawing renders in both palettes without errors', (
    t,
  ) async {
    for (final id in HxDoodleId.values) {
      for (final b in Brightness.values) {
        await pumpDoodle(t, id, brightness: b);
        expect(t.takeException(), isNull, reason: '${id.name} $b');
      }
    }
  });

  testWidgets('the blob is see-through on a night tile', (t) async {
    final tile = HxBlocks.night.sleep;
    final boundary = GlobalKey();
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildTheme(
          Brightness.dark,
          AppColorTheme.classicBlue,
          HxDesign.sage,
        ),
        home: Center(
          child: RepaintBoundary(
            key: boundary,
            child: ColoredBox(
              color: tile,
              child: const HxDoodle(HxDoodleId.wakeUp, size: 120),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    final box =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await t.runAsync(() async {
      final image = await box.toImage();
      return image.toByteData(format: ui.ImageByteFormat.rawRgba);
    });
    // A point of the blob that no line or figure covers.
    final at = (80 * 120 + 92) * 4;
    final want = Color.alphaBlend(const Color(0x26FFFFFF), tile);
    for (final (offset, channel) in [(0, want.r), (1, want.g), (2, want.b)]) {
      expect(
        bytes!.getUint8(at + offset),
        closeTo(channel * 255, 2),
        reason: 'channel $offset',
      );
    }
  });
}
