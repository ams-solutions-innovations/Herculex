import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/measurements/presentation/widgets/measurement_trend_chart.dart';
import 'package:intl/intl.dart';

void main() {
  for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
    testWidgets(
      'year-end trend labels have room at $width px and $scale text',
      (tester) async {
        final fmt = DateFormat('yyyy-MM-dd');
        final rows = [
          for (var i = 0; i < 14; i++)
            BodyMeasurementData(
              id: i,
              dateIso: fmt.format(DateTime(2026, 12, 19 + i)),
              metric: 'bodyweight',
              value: 95 - i / 5,
            ),
        ];
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.buildTheme(
              Brightness.dark,
              AppColorTheme.classicBlue,
              HxDesign.frost,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width - 48,
                child: MeasurementTrendChart(rows: rows, unit: 'kg'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('19 Dec'), scale == 1 ? findsOneWidget : findsNothing);
        expect(find.text('1 Jan'), findsOneWidget);
        expect(find.text('31 Dec'), findsNothing);
        final labels = find.byWidgetPredicate(
          (w) => w is Text && RegExp(r'^\d+ (Dec|Jan)$').hasMatch(w.data ?? ''),
        );
        final rects = [
          for (var i = 0; i < labels.evaluate().length; i++)
            tester.getRect(labels.at(i)),
        ]..sort((a, b) => a.left.compareTo(b.left));
        for (var i = 1; i < rects.length; i++) {
          expect(rects[i - 1].right, lessThan(rects[i].left));
        }
      },
    );
  }
}
