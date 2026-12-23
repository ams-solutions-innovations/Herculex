import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/hx_colors.dart';
import 'package:herculex/design_system/tokens/hx_look.dart';

/// Lets a widget keep its Standard colour and take a palette colour in Sage.
///
/// Standard never goes through the palette here, so it cannot drift.
extension HxSageSwap on BuildContext {
  /// [standard] in Standard; `sage(hx)` in Sage.
  Color hxSwap(Color standard, Color Function(HxColors hx) sage) =>
      hxLook.design.isSimplified ? sage(hx) : standard;

  /// A category or data colour, darkened or lightened in Sage until it reads
  /// on a card.
  Color hxInk(Color data) =>
      hxLook.design.isSimplified ? inkedOnPaper(data, hx) : data;
}

/// Darkens (or at night lightens) [data] toward ink until it reads on a card.
Color inkedOnPaper(Color data, HxColors hx) {
  double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  for (var step = 0; step <= 10; step++) {
    final c = Color.lerp(data, hx.onSurface, step / 10)!;
    if (contrast(c, hx.surfaceContainer) >= 4.5) return c;
  }
  return hx.onSurface;
}
