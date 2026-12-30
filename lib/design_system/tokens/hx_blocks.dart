import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/hx_colors.dart';
import 'package:herculex/design_system/tokens/hx_design.dart';
import 'package:herculex/design_system/tokens/hx_look.dart';

/// What a tinted tile is about. Colour means area, never state.
enum HxBlock { hero, sleep, training, food, body, sand }

/// The tile tints of the Simplified designs. Ink and captions reach 4.5:1 on all of them
/// (test/design_system/hx_blocks_test.dart).
@immutable
class HxBlocks {
  const HxBlocks({
    required this.hero,
    required this.sleep,
    required this.training,
    required this.food,
    required this.body,
    required this.sand,
    required this.plate,
    this.heroText = heroInk,
  });

  final Color hero;
  final Color sleep;
  final Color training;
  final Color food;
  final Color body;
  final Color sand;

  /// The inset a chart or ring sits on, inside a tile.
  final Color plate;

  /// Words and the button on [hero].
  final Color heroText;

  static const HxBlocks day = HxBlocks(
    hero: Color(0xFFFFD84D),
    sleep: Color(0xFFDCD1FF),
    training: Color(0xFFFFD2B8),
    food: Color(0xFFC5F1D0),
    body: Color(0xFFC3E9FB),
    sand: Color(0xFFFFEDB3),
    plate: Color(0xFFFFFFFF),
  );

  static const HxBlocks night = HxBlocks(
    hero: Color(0xFFFFD84D),
    sleep: Color(0xFF33246E),
    training: Color(0xFF6E2C0C),
    food: Color(0xFF0F4A2A),
    body: Color(0xFF0A415C),
    sand: Color(0xFF4D3B08),
    plate: Color(0xFF140F2E),
  );

  static const HxBlocks inkDay = HxBlocks(
    hero: Color(0xFFFFF1D6),
    sleep: Color(0xFFDCE5FA),
    training: Color(0xFFFBE7CF),
    food: Color(0xFFDCF1E4),
    body: Color(0xFFE9E5F8),
    sand: Color(0xFFFFFFFF),
    plate: Color(0xFFFFFFFF),
  );

  static const HxBlocks inkNight = HxBlocks(
    hero: Color(0xFFF2E3BD),
    sleep: Color(0xFF1C2848),
    training: Color(0xFF3D2A10),
    food: Color(0xFF123222),
    body: Color(0xFF282244),
    sand: Color(0xFF151517),
    plate: Color(0xFF0B0B0C),
  );

  // Frost's tiles are glass with a breath of the area's colour; the hero and
  // the plate are solid, day and night.
  static const HxBlocks frostDay = HxBlocks(
    hero: Color(0xFFF4F7F6),
    sleep: Color(0x99DCE2F8),
    training: Color(0x99FCE2CF),
    food: Color(0x99DCF3E4),
    body: Color(0x99E7E2F8),
    sand: Color(0x8CFFFFFF),
    plate: Color(0xFFF4F7F6),
    heroText: Color(0xFF0D3533),
  );

  static const HxBlocks frostNight = HxBlocks(
    hero: Color(0xFFF4F7F6),
    sleep: Color(0x40647CD0),
    training: Color(0x33F07A2B),
    food: Color(0x264BD88A),
    body: Color(0x269A8CF0),
    sand: Color(0x1AFFFFFF),
    plate: Color(0xFF0D3533),
    heroText: Color(0xFF0D3533),
  );

  static HxBlocks of(HxDesign design, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    if (design == HxDesign.ink) return dark ? inkNight : inkDay;
    if (design == HxDesign.frost) return dark ? frostNight : frostDay;
    return dark ? night : day;
  }

  /// The usual [heroText]: [hero] is bright at night too.
  static const Color heroInk = Color(0xFF1C1600);

  Color fill(HxBlock block) => switch (block) {
    HxBlock.hero => hero,
    HxBlock.sleep => sleep,
    HxBlock.training => training,
    HxBlock.food => food,
    HxBlock.body => body,
    HxBlock.sand => sand,
  };
}

extension HxBlockContext on BuildContext {
  /// The tile tint for [block], or null when the design has no tinted cards.
  Color? hxBlock(HxBlock block) {
    if (!hxLook.tintedCards) return null;
    return HxBlocks.of(hxLook.design, hx.brightness).fill(block);
  }

  /// Bar tracks and outline borders on a tinted tile, null when the design
  /// has no tinted cards. The palette's own greys vanish on a tint.
  Color? get hxTrack =>
      hxLook.tintedCards ? hx.onSurface.withValues(alpha: 0.12) : null;

  /// [HxBlocks.plate] for this brightness, or null without tinted cards.
  Color? get hxPlate => hxLook.tintedCards
      ? HxBlocks.of(hxLook.design, hx.brightness).plate
      : null;
}
