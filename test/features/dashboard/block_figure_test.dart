import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/features/dashboard/presentation/widgets/block_figure.dart';

import '../../support/card_harness.dart';

const _figure = BlockFigure(
  doodle: HxDoodleId.steps,
  label: 'STEPS TODAY',
  value: '12,420',
  hint: 'of 9,000 steps',
  progress: 0.7,
  progressColor: Color(0xFF123456),
  action: Icon(Icons.chevron_right),
);

void main() {
  for (final width in [148.0, 342.0]) {
    testWidgets('shows label, value, hint, bar and action at $width', (
      t,
    ) async {
      await pumpCard(t, _figure, width: width);
      expect(find.text('STEPS TODAY'), findsOneWidget);
      expect(find.text('12,420'), findsOneWidget);
      expect(find.text('of 9,000 steps'), findsOneWidget);
      expect(find.byType(HxDoodle), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      final bar = t.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 0.7);
    });
  }

  testWidgets('no bar without progress', (t) async {
    await pumpCard(
      t,
      const BlockFigure(doodle: HxDoodleId.sleep, label: 'SLEEP', value: '—'),
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('the drawing shrinks above text scale 1.3', (t) async {
    double size() => t.widget<HxDoodle>(find.byType(HxDoodle)).size;
    await pumpCard(t, _figure, width: 148);
    expect(size(), 52);
    await pumpCard(t, _figure);
    expect(size(), 64);
    await pumpCard(t, _figure, textScale: 1.4);
    expect(size(), 40);
  });

  testWidgets('fits every slot at text scale 2', (t) async {
    // Inner heights: a pill stack (76), a trend stack (138) and a card stack
    // (184), each less the card's own padding, and a slot that sizes itself.
    for (final width in [124.0, 156.0, 302.0]) {
      for (final height in [44.0, 52.0, 114.0, 152.0, null]) {
        for (final scale in [1.0, 2.0]) {
          await pumpCard(
            t,
            _figure,
            width: width,
            height: height,
            textScale: scale,
          );
          expect(t.takeException(), isNull, reason: '$width x $height @$scale');
          expect(find.text('12,420'), findsOneWidget);
        }
      }
    }
  });

  testWidgets('a pill stack keeps the number readable', (t) async {
    await pumpCard(t, _figure, width: 302, height: 44);
    expect(t.getRect(find.text('12,420')).height, greaterThan(16));
  });
}
