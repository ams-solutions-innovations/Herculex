import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

// fixed-colour-start: doodle artwork palette

/// Swaps the colours the drawings are authored in for the current palette.
///
/// Day and night show the same character: cream paper, dark face and the day
/// spot colours. Only the line ink, clay and forest follow `context.hx`, and
/// at night the blob behind the figure is a white veil on whatever it sits on.
@immutable
class HxDoodleColors extends ColorMapper {
  const HxDoodleColors._(this._map, this._blob);

  factory HxDoodleColors.of(HxColors hx, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return HxDoodleColors._({
      0x1C2B22: hx.onSurface,
      0x1C2B21: dark ? const Color(0xFF101A14) : hx.onSurface,
      0xFBF7EF: dark ? const Color(0xFFF4F0E6) : hx.surfaceContainer,
      0xE07A3F: hx.domainTraining,
      0x1F4D3A: hx.primary,
      for (final e in _spot.entries) e.key: Color(0xFF000000 | e.value),
    }, dark ? const Color(0x26FFFFFF) : null);
  }

  final Map<int, Color> _map;

  /// The fill of an element named `blob`, or null to colour it like any other.
  final Color? _blob;

  /// Spot colours: authored key -> shown colour, the same day and night.
  static const Map<int, int> _spot = {
    0xCFE3C8: 0x9BE3AE, // blob mint
    0xEADFC8: 0xFFE08A, // blob sand
    0xD6E6E4: 0x97D9F7, // blob water
    0xF6E1D2: 0xFFB98F, // blob / skin peach
    0xE4E0EE: 0xC4B2FF, // blob lavender
    0xF2C46B: 0xF2C46B, // gold
    0xBFDCD8: 0xBFDCD8, // water fill
    0x8FC2BC: 0x8FC2BC, // drop
    0xE9D9C4: 0xE9D9C4, // robe
    0xA9A290: 0xA9A290, // steam, ground dashes
    0xC9A58C: 0xC9A58C, // pillow crease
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
  ) =>
      (id == 'blob' ? _blob : null) ??
      _map[color.toARGB32() & 0xFFFFFF] ??
      color;

  @override
  bool operator ==(Object other) =>
      other is HxDoodleColors &&
      other._blob == _blob &&
      mapEquals(other._map, _map);

  @override
  int get hashCode => Object.hash(
    _blob,
    Object.hashAll(_map.entries.expand((e) => [e.key, e.value])),
  );
}

// fixed-colour-end
