import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

Future<HxSleepStages> _of(
  WidgetTester tester,
  Brightness brightness,
  HxDesign design,
) async {
  late HxSleepStages stages;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(brightness, AppColorTheme.classicBlue, design),
      themeAnimationDuration: Duration.zero,
      home: Builder(
        builder: (context) {
          stages = HxSleepStages.of(context);
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return stages;
}

List<Color> _colours(HxSleepStages s) => [s.deep, s.light, s.rem, s.awake];

void main() {
  testWidgets('standard keeps the canvas colours, day and night', (
    tester,
  ) async {
    for (final b in Brightness.values) {
      expect(_colours(await _of(tester, b, HxDesign.standard)), const [
        Color(0xFF5B3FE0),
        Color(0xFFA493FF),
        Color(0xFF5CD0FF),
        Color(0xFFFFB547),
      ]);
    }
  });

  testWidgets('sage has a day set and a night set', (tester) async {
    expect(_colours(await _of(tester, Brightness.light, HxDesign.sage)), const [
      Color(0xFF1F4D3A),
      Color(0xFF9DB8A3),
      Color(0xFF7FA36B),
      Color(0xFFE07A3F),
    ]);
    expect(_colours(await _of(tester, Brightness.dark, HxDesign.sage)), const [
      Color(0xFF9CC9AA),
      Color(0xFF5E7F6C),
      Color(0xFF8E84D8),
      Color(0xFFD9844F),
    ]);
  });

  test('the four stages are told apart in every set', () {
    for (final set in [
      HxSleepStages.standard,
      HxSleepStages.sageDay,
      HxSleepStages.sageNight,
    ]) {
      expect(_colours(set).toSet(), hasLength(4));
    }
  });
}
