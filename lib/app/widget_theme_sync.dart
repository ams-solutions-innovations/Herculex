import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/night_switch.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/settings/application/night_mode_providers.dart';
import 'package:herculex/services/platform/widget_appearance.dart';
import 'package:herculex/services/platform/widget_sync_service.dart';

/// Keeps the Android home-screen widgets on the app's colour theme and on the
/// user's Widgets settings (light/dark, transparency, shape). Until the user
/// picks a widget theme mode, the widgets follow the app's own, Auto night
/// included.
final widgetThemeSyncControllerProvider = Provider<void>((ref) {
  final appTheme = ref.watch(appColorThemeProvider);
  final appearance = ref.watch(widgetAppearanceProvider);
  final appDesign = ref.watch(appDesignProvider);
  var appMode = ref.watch(themeModeProvider);
  if (ref.watch(autoNightProvider) && appDesign == HxDesign.sage) {
    appMode = ref.watch(appliedNightProvider)
        ? ThemeMode.dark
        : ThemeMode.light;
  }
  final theme = appearance.colorTheme ?? appTheme;
  // An explicit widget colour theme stays a Standard palette.
  final design = appearance.colorTheme == null ? appDesign : HxDesign.standard;
  WidgetSyncService().syncTheme(
    mode: appearance.resolvedMode(appMode),
    dark: HxColors.of(Brightness.dark, theme, design),
    light: HxColors.of(Brightness.light, theme, design),
    transparency: appearance.transparency,
    shape: appearance.shape,
  );
});
