import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<(ProviderContainer, SharedPreferences)> _container(
  Map<String, Object> values,
) async {
  SharedPreferences.setMockInitialValues(values);
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(c.dispose);
  return (c, prefs);
}

void main() {
  tearDown(() {
    AppColors.design = HxDesign.standard;
    AppColors.colorTheme = AppColorTheme.classicBlue;
    AppColors.brightness = Brightness.dark;
  });

  test('reads sage from prefs and seeds AppColors.design', () async {
    final (c, _) = await _container({'app_design': 'sage'});
    expect(c.read(appDesignProvider), HxDesign.sage);
    expect(AppColors.design, HxDesign.sage);
  });

  test('unknown value falls back to standard', () async {
    final (c, _) = await _container({'app_design': 'frost'});
    expect(c.read(appDesignProvider), HxDesign.standard);
  });

  test('set persists and updates the shim', () async {
    final (c, prefs) = await _container({});
    AppColors.brightness = Brightness.light;
    c.read(appDesignProvider.notifier).set(HxDesign.sage);
    expect(prefs.getString('app_design'), 'sage');
    expect(AppColors.background, const Color(0xFFF3EDE1));
  });

  test('switching design keeps the stored colour theme', () async {
    final (c, _) = await _container({'app_color_theme': 'pinky'});
    AppColors.brightness = Brightness.light;
    c.read(appColorThemeProvider);
    c.read(appDesignProvider.notifier)
      ..set(HxDesign.sage)
      ..set(HxDesign.standard);
    expect(c.read(appColorThemeProvider), AppColorTheme.pinky);
    expect(AppColors.primary, HxColors.pinkyLight.primary);
  });

  test('app_design follows the account', () {
    expect(SyncedPreferenceKeys.isSynced('app_design'), isTrue);
  });
}
