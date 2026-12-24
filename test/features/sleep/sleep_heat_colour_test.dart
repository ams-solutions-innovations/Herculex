import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_calendar.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_week_strip.dart';

void main() {
  testWidgets('every step stays apart when the calendar thins it to a wash', (
    tester,
  ) async {
    for (final design in HxDesign.values) {
      for (final brightness in Brightness.values) {
        late List<Color> washes;
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.buildTheme(
              brightness,
              AppColorTheme.classicBlue,
              design,
            ),
            home: Builder(
              builder: (context) {
                // The month calendar replaces the alpha, so steps must differ
                // by colour, not by alpha.
                washes = [
                  for (final heat in SleepHeat.values)
                    sleepHeatColor(context, heat).withValues(alpha: 0.28),
                ];
                return const SizedBox();
              },
            ),
          ),
        );

        expect(washes.toSet(), hasLength(4), reason: '$design $brightness');
      }
    }
  });
}
