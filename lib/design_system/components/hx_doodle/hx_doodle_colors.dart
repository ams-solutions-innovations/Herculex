import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Swaps the colours the drawings are authored in for the current palette. Ink, paper, clay and forest follow `context.hx`; blobs and spot
/// colours come from [_spot] (day value, night value).
@immutable
class HxDoodleColors extends ColorMapper {
  const HxDoodleColors._(this._map);

  factory HxDoodleColors.of(HxColors hx, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return HxDoodleColors._({
      0x1C2B22: hx.onSurface,
      0x1C2B21: hx.onSurface,
      0xFBF7EF: dark ? hx.surfaceVariant : hx.surfaceContainer,
      0xE07A3F: hx.domainTraining,
      0x1F4D3A: hx.primary,
      for (final e in _spot.entries)
        e.key: Color(0xFF000000 | (dark ? e.value.$2 : e.value.$1)),
    });
  }

  final Map<int, Color> _map;

  /// Spot colours: authored key -> (day, night). Night fills stay dark so the
  /// light night ink reads on them.
  static const Map<int, (int, int)> _spot = {
    0xCFE3C8: (0x9BE3AE, 0x178048), // blob mint
    0xEADFC8: (0xFFE08A, 0x8A6B10), // blob sand
    0xD6E6E4: (0x97D9F7, 0x0F719C), // blob water
    0xF6E1D2: (0xFFB98F, 0xB24E16), // blob / skin peach
    0xE4E0EE: (0xC4B2FF, 0x5A43B8), // blob lavender
    0xF2C46B: (0xF2C46B, 0x7A5F25), // gold
    0xBFDCD8: (0xBFDCD8, 0x3F6A66), // water fill
    0x8FC2BC: (0x8FC2BC, 0x3F6A66), // drop
    0xE9D9C4: (0xE9D9C4, 0x3E5A49), // robe
    0xA9A290: (0xA9A290, 0x7C8A7E), // steam, ground dashes
    0xC9A58C: (0xC9A58C, 0x8A6E5C), // pillow crease
  };

  /// Every colour a drawing may use (0xRRGGBB).
  static final Set<int> dayKeys = {
    0x1C2B22,
    // Detail ink: lines that lie on a light fill (face, hair, cup lines).
    0x1C2B21,
    0xFBF7EF,
    0xE07A3F,
    0x1F4D3A,
    ..._spot.keys,
  };

  /// Keys that are filled areas (ink must read on them).
  static const Set<int> fillKeys = {
    0xFBF7EF,
    0xCFE3C8,
    0xEADFC8,
    0xD6E6E4,
    0xF6E1D2,
    0xE4E0EE,
    0xF2C46B,
    0xBFDCD8,
    0x8FC2BC,
    0xE9D9C4,
  };

  /// The mapped colour for a day key.
  Color? operator [](int dayKey) => _map[dayKey];

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) => _map[color.toARGB32() & 0xFFFFFF] ?? color;

  @override
  bool operator ==(Object other) =>
      other is HxDoodleColors && mapEquals(other._map, _map);

  @override
  int get hashCode =>
      Object.hashAll(_map.entries.expand((e) => [e.key, e.value]));
}
