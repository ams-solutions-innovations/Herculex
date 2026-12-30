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

  /// The colour of a number that is a warning. Day Sage prints it in ink: its
  /// orange is for bars and icons, and a darker one reads as brown.
  Color get hxWarningText => hxSwap(hx.warning, hxWarningInk);

  /// [status] as a colour for words and numbers: warning, and in day Sage the
  /// training orange, turn to ink. The other colours stay. Icons, bars and
  /// washes keep [status] itself.
  Color hxTextOn(Color status) {
    if (status == hx.warning) return hxWarningText;
    if (status != hx.domainTraining) return status;
    return hxSwap(status, (hx) => hx.isDark ? status : hx.onSurface);
  }

  /// The fill under words on a training tab or button. Day Sage's orange is
  /// too light for white text, so it takes the darker one; night takes the
  /// paler orange that goes under its dark words.
  Color get hxTrainingFill =>
      hxSwap(hx.domainTraining, (hx) => hx.macroFatText);

  /// What a plain card is filled with: see-through in Frost, else the card
  /// colour.
  Color get hxCardFill =>
      hxLook.frostedCards ? hx.glassFill : hx.surfaceContainerLowest;

  /// [sheen], a card's diagonal tint, as one solid colour with no tinted
  /// outline where surfaces are not frosted glass. Standard gets it back as
  /// it is. Pass [keepBorder] when the outline marks a selection.
  BoxDecoration hxFlat(BoxDecoration sheen, {bool keepBorder = false}) {
    final gradient = sheen.gradient;
    // A white box needs its line in an outlined design, and glass its rim.
    final line = hxLook.outlinedCards
        ? Border.all(color: hx.outlineVariant, width: 1.5)
        : hxLook.frostedCards
        ? Border.all(color: hx.glassBorder)
        : null;
    if (hxLook.useGlass) return sheen;
    if (gradient == null) {
      return line != null &&
              sheen.border == null &&
              sheen.color == hx.surfaceContainer
          ? sheen.copyWith(
              color: hxLook.frostedCards ? hx.glassFill : null,
              border: line,
            )
          : sheen;
    }
    var tint = gradient.colors.first;
    // A wash that fades out can start strong; spread solid it would swamp
    // the text.
    if (tint.a < 1 && tint.a > _flatTintMax) {
      tint = tint.withValues(alpha: _flatTintMax);
    }
    return BoxDecoration(
      color: Color.alphaBlend(tint, hxCardFill),
      shape: sheen.shape,
      borderRadius: sheen.borderRadius,
      border: keepBorder ? sheen.border : line,
      // Under glass a shadow shows through as a smudge.
      boxShadow: hxLook.frostedCards ? null : sheen.boxShadow,
    );
  }
}

const _flatTintMax = 0.14;

/// The Sage side of [HxSageSwap.hxWarningText], for a call that keeps its own
/// Standard colour: `context.hxSwap(Colors.orange, hxWarningInk)`.
Color hxWarningInk(HxColors hx) => hx.isDark ? hx.warning : hx.onSurface;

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
    // A see-through tile is read against what it lets through.
    on == null
        ? hx.surfaceContainer
        : Color.alphaBlend(on, hx.surfaceContainer),
  );

  for (var step = 0; step <= 10; step++) {
    final c = Color.lerp(data, hx.onSurface, step / 10)!;
    if (contrast(c, paper) >= 4.5) return c;
  }
  return hx.onSurface;
}
