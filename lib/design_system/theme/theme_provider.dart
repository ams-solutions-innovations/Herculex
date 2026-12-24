import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/services/platform/widget_appearance.dart';
import 'package:herculex/services/platform/widget_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

final themeModeProvider = StateNotifierProvider<ThemeNotifier, ThemeMode>((
  ref,
) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final saved = prefs.getString(ThemeNotifier.prefsKey) ?? 'system';
  final initial = switch (saved) {
    'dark' => ThemeMode.dark,
    'light' => ThemeMode.light,
    _ => ThemeMode.system,
  };

  // `main()` already resolved the brightness (including the platform value for
  // `system`) before the first frame, so only an explicit mode overrides it.
  _applyBrightness(initial);

  return ThemeNotifier(initial, prefs);
});

void _applyBrightness(ThemeMode mode) {
  AppColors.brightness = switch (mode) {
    ThemeMode.light => Brightness.light,
    ThemeMode.dark => Brightness.dark,
    ThemeMode.system => PlatformDispatcher.instance.platformBrightness,
  };
}

class ThemeNotifier extends StateNotifier<ThemeMode> {
  ThemeNotifier(super.initial, this._prefs);

  /// Public so the device-scoped allowlist names the same key: light/dark is
  /// a property of the phone, not of whoever is signed in.
  static const prefsKey = 'theme_mode';

  final SharedPreferences _prefs;

  void set(ThemeMode mode) {
    state = mode;
    _prefs.setString(prefsKey, switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      _ => 'system',
    });

    _applyBrightness(mode);
  }
}

final appColorThemeProvider =
    StateNotifierProvider<AppColorThemeNotifier, AppColorTheme>((ref) {
      final prefs = ref.watch(sharedPreferencesProvider);
      final saved = prefs.getString('app_color_theme') ?? 'classicBlue';
      final initial = AppColorTheme.values.firstWhere(
        (t) => t.name == saved,
        orElse: () => AppColorTheme.classicBlue,
      );

      AppColors.colorTheme = initial;

      return AppColorThemeNotifier(initial, prefs);
    });

class AppColorThemeNotifier extends StateNotifier<AppColorTheme> {
  AppColorThemeNotifier(super.initial, this._prefs);
  final SharedPreferences _prefs;

  void set(AppColorTheme theme) {
    state = theme;
    _prefs.setString('app_color_theme', theme.name);
    AppColors.colorTheme = theme;
  }
}

/// Standard or a Simplified design. Follows the account (`app_design` is a
/// synced key); an unknown or missing value means Standard. The stored
/// colour theme is left alone, so it comes back when Standard is chosen.
final appDesignProvider = StateNotifierProvider<AppDesignNotifier, HxDesign>((
  ref,
) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final initial = HxDesign.fromStored(
    prefs.getString(AppDesignNotifier.prefsKey),
  );
  AppColors.design = initial;
  return AppDesignNotifier(initial, prefs);
});

class AppDesignNotifier extends StateNotifier<HxDesign> {
  AppDesignNotifier(super.initial, this._prefs);

  static const prefsKey = 'app_design';

  final SharedPreferences _prefs;

  void set(HxDesign design) {
    state = design;
    _prefs.setString(prefsKey, design.name);
    AppColors.design = design;
  }
}

/// Calm motion: fades only, for someone who wants a Simplified design to hold
/// still. Follows the account, like the design itself.
final calmMotionProvider = StateNotifierProvider<CalmMotionNotifier, bool>((
  ref,
) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return CalmMotionNotifier(
    prefs.getBool(CalmMotionNotifier.prefsKey) ?? false,
    prefs,
  );
});

class CalmMotionNotifier extends StateNotifier<bool> {
  CalmMotionNotifier(super.initial, this._prefs);

  static const prefsKey = 'calm_motion';

  final SharedPreferences _prefs;

  void set(bool calm) {
    state = calm;
    _prefs.setBool(prefsKey, calm);
  }
}

/// The Drawings switch: off leaves a Simplified design without its figures.
/// Follows the account, like the design itself.
final showDrawingsProvider = StateNotifierProvider<ShowDrawingsNotifier, bool>((
  ref,
) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return ShowDrawingsNotifier(
    prefs.getBool(ShowDrawingsNotifier.prefsKey) ?? true,
    prefs,
  );
});

class ShowDrawingsNotifier extends StateNotifier<bool> {
  ShowDrawingsNotifier(super.initial, this._prefs);

  static const prefsKey = 'show_drawings';

  final SharedPreferences _prefs;

  void set(bool show) {
    state = show;
    _prefs.setBool(prefsKey, show);
  }
}

/// Keeps the Android home-screen widgets on the app's colour theme and on the
/// user's Widgets settings (light/dark, transparency, shape). Until the user
/// picks a widget theme mode, the widgets follow the app's own.
final widgetThemeSyncControllerProvider = Provider<void>((ref) {
  final appMode = ref.watch(themeModeProvider);
  final appTheme = ref.watch(appColorThemeProvider);
  final appearance = ref.watch(widgetAppearanceProvider);
  final theme = appearance.colorTheme ?? appTheme;
  // An explicit widget colour theme stays a Standard palette.
  final design = appearance.colorTheme == null
      ? ref.watch(appDesignProvider)
      : HxDesign.standard;
  WidgetSyncService().syncTheme(
    mode: appearance.resolvedMode(appMode),
    dark: HxColors.of(Brightness.dark, theme, design),
    light: HxColors.of(Brightness.light, theme, design),
    transparency: appearance.transparency,
    shape: appearance.shape,
  );
});
