import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The `ValueKey` that rebuilds the app when any part of the look changes:
/// light/dark mode, the effective brightness, the colour theme or the design.
/// The rebuild exists for the `AppColors` shim and goes with it (UI rework
/// Phase 9).
String appThemeKey(
  ThemeMode mode,
  Brightness effective,
  AppColorTheme theme,
  HxDesign design,
) => '${mode.name}_${effective.name}_${theme.name}_${design.name}';
