import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/app_theme_key.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

void main() {
  test('appThemeKey changes when only the design changes', () {
    final a = appThemeKey(
      ThemeMode.system,
      Brightness.light,
      AppColorTheme.classicBlue,
      HxDesign.standard,
    );
    final b = appThemeKey(
      ThemeMode.system,
      Brightness.light,
      AppColorTheme.classicBlue,
      HxDesign.sage,
    );
    expect(a, isNot(b));
    expect(a, 'system_light_classicBlue_standard');
  });
}
