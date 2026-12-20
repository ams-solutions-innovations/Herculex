import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

void main() {
  test('sage theme uses Sage palette, fonts and card radius', () {
    final t = AppTheme.buildTheme(
      Brightness.light,
      AppColorTheme.pinky,
      HxDesign.sage,
    );
    expect(t.extension<HxColors>()!.background, const Color(0xFFF3EDE1));
    expect(t.extension<HxLook>()!.design, HxDesign.sage);
    expect(t.textTheme.displayLarge!.fontFamily, 'Outfit');
    expect(t.textTheme.bodyMedium!.fontFamily, 'Inter');
    expect(t.colorScheme.primary, const Color(0xFF1F4D3A));
  });

  test('standard theme is unchanged', () {
    final t = AppTheme.buildTheme(Brightness.dark, AppColorTheme.vividGreen);
    expect(t.extension<HxLook>(), same(HxLook.standard));
    expect(t.textTheme.displayLarge!.fontFamily, 'SpaceGrotesk');
    expect(t.textTheme.bodyMedium!.fontFamily, 'Manrope');
    expect(t.extension<HxColors>(), same(HxColors.vividGreenDark));
  });
}
