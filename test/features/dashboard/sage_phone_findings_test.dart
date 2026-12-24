import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';

import '../../support/card_harness.dart';

const _bigDay = LiveMacrosGrid(
  totals: DailyTotals(kcal: 10250, proteinG: 80, carbsG: 100, fatG: 40),
  targets: MacroTargets(kcal: 12000, proteinG: 160, carbsG: 220, fatG: 70),
);

void main() {
  group('the calorie target', () {
    // Home is 390 or 360 px wide with 24 px of padding on each side.
    for (final width in [342.0, 312.0]) {
      for (final scale in [1.0, 1.3]) {
        for (final b in Brightness.values) {
          testWidgets('shows whole in Sage, $width px, $scale, $b', (t) async {
            await pumpCard(
              t,
              _bigDay,
              brightness: b,
              width: width,
              textScale: scale,
            );
            final p = t.renderObject<RenderParagraph>(find.text('/ 12000'));
            expect(p.didExceedMaxLines, isFalse);
            expect(t.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('keeps its unit in Standard', (t) async {
      await pumpCard(t, _bigDay, design: HxDesign.standard);
      expect(find.text('/ 12000 kcal'), findsOneWidget);
    });
  });
}
