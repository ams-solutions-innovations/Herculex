part of '../hx_colors.dart';

// Simplified · Sage. One palette per brightness; the colour theme is ignored.
// "Colour blocks": a near-white page with white cards and saturated accents by
// day, near-black with bright accents at night. The tinted tiles are HxBlocks.
// Every text token reaches 4.5:1 on the page, on a card
// (test/design_system/sage_palette_test.dart) and on every tile
// (test/design_system/hx_blocks_test.dart).

const HxColors _sageDay = HxColors(
  brightness: Brightness.light,
  gradientTop: Color(0xFFF6F7F3),
  gradientMid: Color(0xFFF6F7F3),
  gradientBottom: Color(0xFFF6F7F3),
  background: Color(0xFFF6F7F3),
  primary: Color(0xFF0B6B4B),
  primaryText: Color(0xFF0B6B4B),
  primaryContainer: Color(0xFFC5F1D0),
  onPrimary: Color(0xFFFFFFFF),
  onSurface: Color(0xFF101A14),
  onSurfaceVariant: Color(0xFF3B4A40),
  secondary: Color(0xFF47564C),
  tertiary: Color(0xFF66726A),
  surfaceContainer: Color(0xFFFFFFFF),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceVariant: Color(0xFFE9ECE5),
  outline: Color(0xFFCBD1C6),
  outlineVariant: Color(0xFFE2E6DD),
  domainTraining: Color(0xFFF25C05),
  domainNutrition: Color(0xFF0D6B34),
  domainFasting: Color(0xFF0B6E66),
  domainRecovery: Color(0xFF4C2FB0),
  macroKcal: Color(0xFF101A14),
  macroProtein: Color(0xFF0B6B4B),
  macroCarbs: Color(0xFFD49A00),
  macroFat: Color(0xFFF25C05),
  macroFatText: Color(0xFFA84300),
  success: Color(0xFF0D6B34),
  // A clear orange for bars, rings and icons; numbers beside it are ink
  // (context.hxWarningText).
  warning: Color(0xFFC9430C),
  blendsStatus: false,
  danger: Color(0xFFB3261E),
  glassFill: Color(0xFFFFFFFF),
  glassBorder: Color(0x00000000),
  quickAdd: Color(0xFFF25C05),
);

const HxColors _sageNight = HxColors(
  brightness: Brightness.dark,
  gradientTop: Color(0xFF0B0E0D),
  gradientMid: Color(0xFF0B0E0D),
  gradientBottom: Color(0xFF0B0E0D),
  background: Color(0xFF0B0E0D),
  primary: Color(0xFF4BE3A0),
  primaryText: Color(0xFF6FEBB4),
  primaryContainer: Color(0xFF0F4A2A),
  onPrimary: Color(0xFF06130C),
  onSurface: Color(0xFFF6F8F5),
  onSurfaceVariant: Color(0xFFC3D0C8),
  secondary: Color(0xFFB4C3BA),
  tertiary: Color(0xFF7C8981),
  surfaceContainer: Color(0xFF171D1A),
  surfaceContainerLowest: Color(0xFF171D1A),
  surfaceVariant: Color(0xFF222A26),
  outline: Color(0xFF37423C),
  outlineVariant: Color(0xFF2A332E),
  domainTraining: Color(0xFFFF8A3D),
  domainNutrition: Color(0xFF8DF0AE),
  domainFasting: Color(0xFF5FE0D0),
  domainRecovery: Color(0xFFD0C2FF),
  macroKcal: Color(0xFFF6F8F5),
  macroProtein: Color(0xFF4BE3A0),
  macroCarbs: Color(0xFFFFD166),
  macroFat: Color(0xFFFF8A3D),
  macroFatText: Color(0xFFFFA766),
  success: Color(0xFF8DF0AE),
  warning: Color(0xFFFFD166),
  danger: Color(0xFFFF9A8A),
  glassFill: Color(0xFF171D1A),
  glassBorder: Color(0x00000000),
  quickAdd: Color(0xFFFF8A3D),
);
