import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/hx_colors.dart';
import 'package:herculex/design_system/tokens/hx_design.dart';

/// The colours the Apple Watch draws with, one set per choice it offers, taken
/// from the phone's night palettes: the watch face is always black. All of
/// them travel, so the watch can change colour without the phone.
Map<String, Map<String, int>> watchPalettes() => {
  for (final theme in AppColorTheme.values)
    theme.name: _palette(HxColors.of(Brightness.dark, theme)),
  HxDesign.sage.name: _palette(
    HxColors.of(Brightness.dark, AppColorTheme.classicBlue, HxDesign.sage),
    // Sage water is teal on the watch; its protein green is the accent.
    water: HxColors.of(
      Brightness.dark,
      AppColorTheme.classicBlue,
      HxDesign.sage,
    ).domainFasting,
  ),
};

/// Which of [watchPalettes] the phone itself is wearing.
String watchPhoneColours(AppColorTheme theme, HxDesign design) =>
    design.isSimplified ? design.name : theme.name;

int _rgb(Color colour) => colour.toARGB32() & 0xFFFFFF;

/// Text on the accent: the theme's own, except white on an accent too light to
/// carry it on a screen this small.
Color _ink(HxColors c) =>
    c.primary.computeLuminance() > 0.3 && c.onPrimary.computeLuminance() > 0.5
    ? Color.lerp(c.primary, Colors.black, 0.9)!
    : c.onPrimary;

Map<String, int> _palette(HxColors c, {Color? water}) => {
  'hero': _rgb(c.primary),
  'ink': _rgb(_ink(c)),
  // Behind white text: selected rows and buttons.
  'deep': _rgb(Color.lerp(c.primary, Colors.black, 0.4)!),
  'card': _rgb(c.surfaceContainer),
  'button': _rgb(c.surfaceVariant),
  'line': _rgb(c.outline),
  'edge': _rgb(c.outlineVariant),
  'sub': _rgb(c.onSurfaceVariant),
  'muted': _rgb(c.secondary),
  'rep': _rgb(c.macroProtein),
  'food': _rgb(c.domainNutrition),
  'ready': _rgb(c.domainRecovery),
  'fast': _rgb(c.domainFasting),
  'water': _rgb(water ?? c.macroProtein),
};
