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
  ///
  /// Pass [tint] when the text sits on a chip washed with its own colour at
  /// that opacity, and [on] when it does not sit on a plain card (a tile).
  Color hxInk(Color data, {double tint = 0, Color? on}) =>
      hxLook.design.isSimplified
      ? inkedOnPaper(data, hx, tint: tint, on: on)
      : data;
}

/// Darkens (or at night lightens) [data] toward ink until it reads on a card,
/// or on [on].
Color inkedOnPaper(Color data, HxColors hx, {double tint = 0, Color? on}) {
  double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  // A chip washes the card with its own colour before the text lands on it.
  final paper = Color.alphaBlend(
    data.withValues(alpha: tint),
    on ?? hx.surfaceContainer,
  );

  for (var step = 0; step <= 10; step++) {
    final c = Color.lerp(data, hx.onSurface, step / 10)!;
    if (contrast(c, paper) >= 4.5) return c;
  }
  return hx.onSurface;
}
