import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_ring.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_summary_card.dart';

import '../../support/card_harness.dart';
import '../../support/sage_sleep_fixtures.dart';

const _track = Color(0xFF112233);
const _plate = Color(0xFF445566);

SleepRingPainter _painter({Color? plate}) => SleepRingPainter(
  picture: const UntimedNight(),
  goalFraction: 0,
  track: _track,
  tick: _track,
  plate: plate,
);

Future<void> _paint(WidgetTester t, SleepRingPainter painter) => t.pumpWidget(
  Center(
    child: CustomPaint(
      key: const ValueKey('ring'),
      size: const Size.square(260),
      painter: painter,
    ),
  ),
);

Finder _inRing(Finder matching) =>
    find.descendant(of: find.byType(SleepRing), matching: matching);

SleepRingPainter _shownPainter(WidgetTester t) => t
    .widgetList<CustomPaint>(_inRing(find.byType(CustomPaint)))
    .map((p) => p.painter)
    .whereType<SleepRingPainter>()
    .single;

void main() {
  setUpAll(loadAppFonts);

  testWidgets('without a plate the ring reaches the edge of its square', (
    t,
  ) async {
    await _paint(t, _painter());

    expect(
      find.byKey(const ValueKey('ring')),
      paints..arc(
        rect: Rect.fromCircle(center: const Offset(130, 130), radius: 120),
        color: _track,
      ),
    );
    expect(
      find.byKey(const ValueKey('ring')),
      isNot(paints..circle(color: _plate)),
    );
  });

  testWidgets('a plate fills the square and the ring sits inside it', (
    t,
  ) async {
    await _paint(t, _painter(plate: _plate));

    expect(
      find.byKey(const ValueKey('ring')),
      paints
        ..circle(x: 130, y: 130, radius: 130, color: _plate)
        ..arc(
          rect: Rect.fromCircle(
            center: const Offset(130, 130),
            radius: 120 - SleepRingPainter.plateRim,
          ),
          color: _track,
        ),
    );
  });

  test('a new plate repaints the ring', () {
    expect(_painter(plate: _plate).shouldRepaint(_painter()), isTrue);
    expect(
      _painter(plate: _plate).shouldRepaint(_painter(plate: _plate)),
      isFalse,
    );
  });

  for (final brightness in Brightness.values) {
    testWidgets('sage ${brightness.name}: plate, figure and track colours', (
      t,
    ) async {
      await pumpSageSleep(t, brightness: brightness);

      final context = t.element(find.byType(SleepRing));
      expect(_shownPainter(t).plate, context.hxPlate);
      expect(_shownPainter(t).track, context.hxTrack);
      final doodle = t.widget<HxDoodle>(_inRing(find.byType(HxDoodle)));
      expect(doodle.id, HxDoodleId.sleep);
      expect(doodle.size, 72);
      expect(_inRing(find.byIcon(Icons.bedtime_rounded)), findsNothing);
      final pill = t.widget<Container>(
        _inRing(
          find.ancestor(
            of: find.textContaining('Score'),
            matching: find.byType(Container),
          ),
        ),
      );
      expect((pill.decoration! as BoxDecoration).color, context.hxTrack);
    });
  }

  testWidgets('standard keeps the moon icon and no plate', (t) async {
    await pumpSageSleep(t, design: HxDesign.standard);

    expect(_shownPainter(t).plate, isNull);
    expect(_inRing(find.byIcon(Icons.bedtime_rounded)), findsOneWidget);
    expect(_inRing(find.byType(HxDoodle)), findsNothing);
  });

  testWidgets('at 360 px the middle is full size and inside the ring', (
    t,
  ) async {
    await pumpSageSleep(t, size: const Size(360, 9000));

    final centre = t.getCenter(find.byType(SleepRing));
    final inner =
        t.getSize(find.byType(SleepRing)).width / 2 -
        SleepRingPainter.plateRim -
        SleepRingPainter.stroke;
    final parts = [
      _inRing(find.byType(HxDoodle)),
      _inRing(find.byType(Text)).at(0),
      _inRing(find.byType(Text)).at(1),
      _inRing(find.byType(Text)).at(2),
    ];
    for (final part in parts) {
      final rect = t.getRect(part);
      // Nothing shrunk to fit.
      expect(rect.width, closeTo(t.getSize(part).width, 0.5), reason: '$part');
      for (final corner in [
        rect.topLeft,
        rect.topRight,
        rect.bottomLeft,
        rect.bottomRight,
      ]) {
        final off = corner - centre;
        expect(
          math.sqrt(off.dx * off.dx + off.dy * off.dy),
          lessThanOrEqualTo(inner),
          reason: '$part $rect',
        );
      }
    }
  });

  testWidgets('at 390 px the score pill does not touch the ring', (t) async {
    await pumpSageSleep(t);

    final centre = t.getCenter(find.byType(SleepRing));
    final inner =
        t.getSize(find.byType(SleepRing)).width / 2 -
        SleepRingPainter.plateRim -
        SleepRingPainter.stroke;
    final pill = t.getRect(
      _inRing(
        find.ancestor(
          of: find.textContaining('Score'),
          matching: find.byType(Container),
        ),
      ),
    );
    // A pill's furthest points lie on the round ends.
    final end = pill.height / 2;
    for (final x in [pill.left + end, pill.right - end]) {
      expect(
        (Offset(x, pill.center.dy) - centre).distance + end,
        lessThanOrEqualTo(inner),
      );
    }
  });

  testWidgets('with large text the figure shrinks and nothing overflows', (
    t,
  ) async {
    // The card alone: the lifting chart further down the page already
    // overflows at this size, in Standard too.
    await pumpSageSleep(
      t,
      size: const Size(360, 9000),
      textScale: 2,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SleepSummaryCard(
            record: sageRecord,
            picture: nightPictureFor(sageRecord, sageSegments),
            score: const SleepRecoveryScore(
              score: 98,
              category: SleepRecoveryCategory.optimal,
              title: 'Well recovered',
              description: '',
            ),
            usualScore: 94,
            goalHours: 8,
            headline: 'Your night was close to your usual.',
            use24h: true,
            takeIntro: () => false,
          ),
        ),
      ),
    );

    expect(t.widget<HxDoodle>(_inRing(find.byType(HxDoodle))).size, 40);
    expect(t.takeException(), isNull);
  });
}
