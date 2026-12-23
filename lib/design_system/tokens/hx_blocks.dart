import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/hx_colors.dart';
import 'package:herculex/design_system/tokens/hx_look.dart';

/// What a tinted tile is about. Colour means area, never state.
enum HxBlock { hero, sleep, training, food, body, sand }

/// The Sage tile tints. Ink and captions reach 4.5:1 on all of them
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
  });

  final Color hero;
  final Color sleep;
  final Color training;
  final Color food;
  final Color body;
  final Color sand;

  /// The inset a chart or ring sits on, inside a tile.
  final Color plate;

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

  /// Text on [hero], which is bright yellow at night too.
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
    return (hx.isDark ? HxBlocks.night : HxBlocks.day).fill(block);
  }

  /// Bar tracks and outline borders on a tinted tile, null when the design
  /// has no tinted cards. The palette's own greys vanish on a tint.
  Color? get hxTrack =>
      hxLook.tintedCards ? hx.onSurface.withValues(alpha: 0.12) : null;

  /// [HxBlocks.plate] for this brightness, or null without tinted cards.
  Color? get hxPlate => hxLook.tintedCards
      ? (hx.isDark ? HxBlocks.night : HxBlocks.day).plate
      : null;
}
