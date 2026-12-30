part of '../hx_colors.dart';

// Simplified · Frost. One palette per brightness; the colour theme is ignored.
// A teal ground with glass cards on it: pale by day, deep by night. The dark
// teal is the anchor, the one orange is for effort.
//
// Cards take [glassFill] over the ground; [surfaceContainer] and
// [surfaceContainerLowest] are the same glass as a solid colour, for sheets
// and for boxes that must hide what is behind them. Text reaches 4.5:1 on the
// bare ground and on glass over it (test/design_system/frost_palette_test.dart).

const HxColors _frostDay = HxColors(
  brightness: Brightness.light,
  gradientTop: Color(0xFF86A7A3),
  gradientMid: Color(0xFFB4CAC7),
  gradientBottom: Color(0xFFDCE5E3),
  background: Color(0xFFDCE5E3),
  primary: Color(0xFF0D3533),
  primaryText: Color(0xFF0A2B29),
  primaryContainer: Color(0xFFEEF4F3),
  onPrimary: Color(0xFFFFFFFF),
  onSurface: Color(0xFF06201F),
  onSurfaceVariant: Color(0xFF0D3533),
  secondary: Color(0xFF123836),
  tertiary: Color(0xFF173E3C),
  surfaceContainer: Color(0xFFDFE9E7),
  surfaceContainerLowest: Color(0xFFDFE9E7),
  surfaceVariant: Color(0xFFC8DAD7),
  outline: Color(0xFF6D8E8A),
  outlineVariant: Color(0xFFACC3BF),
  domainTraining: Color(0xFFF07A2B),
  domainNutrition: Color(0xFF12613A),
  domainFasting: Color(0xFF0B5B54),
  domainRecovery: Color(0xFF3A3A96),
  macroKcal: Color(0xFF06201F),
  macroProtein: Color(0xFF1C558F),
  macroCarbs: Color(0xFF23804C),
  macroFat: Color(0xFFF07A2B),
  macroFatText: Color(0xFF7D3600),
  success: Color(0xFF0F5732),
  warning: Color(0xFF8F3A00),
  blendsStatus: false,
  danger: Color(0xFF941B15),
  glassFill: Color(0x8CFFFFFF),
  glassBorder: Color(0xB3FFFFFF),
  quickAdd: Color(0xFFF07A2B),
);

const HxColors _frostNight = HxColors(
  brightness: Brightness.dark,
  gradientTop: Color(0xFF21484A),
  gradientMid: Color(0xFF17333A),
  gradientBottom: Color(0xFF0E1F27),
  background: Color(0xFF132C31),
  primary: Color(0xFFD9EFEA),
  primaryText: Color(0xFFE4F4F0),
  primaryContainer: Color(0xFF2F5654),
  onPrimary: Color(0xFF0D3533),
  onSurface: Color(0xFFF4F7F6),
  onSurfaceVariant: Color(0xFFDCE7E5),
  secondary: Color(0xFFCDDDDA),
  tertiary: Color(0xFFC0D3D0),
  surfaceContainer: Color(0xFF1F3F42),
  surfaceContainerLowest: Color(0xFF1F3F42),
  surfaceVariant: Color(0xFF2B4D50),
  outline: Color(0xFF527573),
  outlineVariant: Color(0xFF365A5C),
  domainTraining: Color(0xFFFF9A52),
  domainNutrition: Color(0xFF8DE8B4),
  domainFasting: Color(0xFF6FE0D2),
  domainRecovery: Color(0xFFC9CDFF),
  macroKcal: Color(0xFFF4F7F6),
  macroProtein: Color(0xFFABCDFF),
  macroCarbs: Color(0xFF8DE8B4),
  macroFat: Color(0xFFFF9A52),
  macroFatText: Color(0xFFFFBC88),
  success: Color(0xFF8DE8B4),
  warning: Color(0xFFFFD27A),
  blendsStatus: true,
  danger: Color(0xFFFFBDB1),
  glassFill: Color(0x1AFFFFFF),
  glassBorder: Color(0x38FFFFFF),
  quickAdd: Color(0xFFF07A2B),
);

/// A Simplified design's palette; null in Standard, where the colour theme
/// picks.
HxColors? _simplified(HxDesign design, bool isDark) => switch (design) {
  HxDesign.standard => null,
  HxDesign.sage => isDark ? _sageNight : _sageDay,
  HxDesign.ink => isDark ? _inkNight : _inkDay,
  HxDesign.frost => isDark ? _frostNight : _frostDay,
};
