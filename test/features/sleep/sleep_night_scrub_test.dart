// Pointing at the night: dragging along the timeline names the moment and
// lights it on the ring, and tapping a stage tile brings that stage forward.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/domain/night_heart_series.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/night_scrub.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_ring.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_stage_tiles.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sleep_page_harness.dart';

final _bed = DateTime(2026, 12, 8, 23);
final _wake = DateTime(2026, 12, 9, 7);

SleepSegment _segment(SleepStage stage, int fromMin, int toMin) => (
  stage: stage,
  from: _bed.add(Duration(minutes: fromMin)),
  to: _bed.add(Duration(minutes: toMin)),
);

final _segments = [
  _segment(SleepStage.light, 0, 60),
  _segment(SleepStage.deep, 60, 150),
  _segment(SleepStage.light, 150, 360),
  _segment(SleepStage.rem, 360, 480),
];

final _night = StagedNight(from: _bed, to: _wake, segments: _segments);

final _record = SleepRecord(
  dateIso: sleepPageIso,
  totalHours: 8,
  bedtime: _bed,
  wakeTime: _wake,
  stages: const SleepStageBreakdown(
    deepMinutes: 90,
    remMinutes: 120,
    lightMinutes: 270,
    awakeMinutes: 0,
  ),
);

SleepRingPainter _ring(WidgetTester tester) => tester
    .widgetList<CustomPaint>(
      find.descendant(
        of: find.byType(SleepRing),
        matching: find.byType(CustomPaint),
      ),
    )
    .map((c) => c.painter)
    .whereType<SleepRingPainter>()
    .single;

/// Where a fraction of the night sits on the timeline.
Offset _on(WidgetTester tester, double fraction) {
  final box = tester.getRect(
    find.byKey(const ValueKey('sleep-timeline-scrub')),
  );
  const labelWidth = 44.0;
  return Offset(
    box.left + labelWidth + (box.width - labelWidth) * fraction,
    box.center.dy,
  );
}

Future<void> _pump(
  WidgetTester tester, {
  bool reduceMotion = false,
  List<Override> overrides = const [],
}) async {
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  SharedPreferences.setMockInitialValues({});
  await pumpSleepPage(
    tester,
    prefs: await SharedPreferences.getInstance(),
    record: _record,
    segments: _segments,
    overrides: overrides,
  );
  await tester.pumpAndSettle();
}

void main() {
  group('pointing at the night (pure)', () {
    test('a fraction maps to a time and back', () {
      final at = nightTimeAt(_night, 0.25);
      expect(at, DateTime(2026, 12, 9, 1));
      expect(nightFractionOf(_night, at), 0.25);
    });

    test('times outside the night are clamped to it', () {
      expect(nightTimeAt(_night, -1), _bed);
      expect(nightTimeAt(_night, 2), _wake);
      expect(
        nightFractionOf(_night, _bed.subtract(const Duration(hours: 1))),
        0,
      );
    });

    test('the stretch under a moment, and none in a gap', () {
      expect(
        segmentAt(_night, DateTime(2026, 12, 9, 1))?.stage,
        SleepStage.deep,
      );
      expect(segmentAt(_night, _bed)?.stage, SleepStage.light);
      expect(segmentAt(_night, _wake), isNull);

      final gappy = StagedNight(
        from: _bed,
        to: _wake,
        segments: [
          _segment(SleepStage.light, 0, 60),
          _segment(SleepStage.rem, 90, 120),
        ],
      );
      expect(segmentAt(gappy, _bed.add(const Duration(minutes: 75))), isNull);
    });
  });

  group('the timeline', () {
    testWidgets('adds the heart rate once the store has answered', (
      tester,
    ) async {
      var reads = 0;
      await _pump(
        tester,
        overrides: [
          nightHeartRateProvider((from: _bed, to: _wake)).overrideWith((
            ref,
          ) async {
            reads++;
            return NightHeartSeries([
              (at: DateTime(2026, 12, 9, 1), bpm: 48.2),
            ]);
          }),
        ],
      );
      expect(reads, 0, reason: 'nothing is read until the first touch');

      final hold = await tester.startGesture(_on(tester, 0.25));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('01:00 · Deep · HR 48'), findsOneWidget);
      expect(reads, 1);

      await hold.moveTo(_on(tester, 0.9));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('06:12 · REM'), findsOneWidget);
      await hold.up();
    });

    testWidgets('names the moment under a finger and lights it on the ring', (
      tester,
    ) async {
      await _pump(tester);
      expect(_ring(tester).scrubAt, isNull);

      final hold = await tester.startGesture(_on(tester, 0.25));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('01:00 · Deep'), findsOneWidget);
      expect(_ring(tester).scrubAt, DateTime(2026, 12, 9, 1));

      await hold.up();
      await tester.pump();
      expect(find.text('01:00 · Deep'), findsNothing);
      expect(_ring(tester).scrubAt, isNull);
    });

    testWidgets('a haptic marks each stretch the finger enters', (
      tester,
    ) async {
      await _pump(tester);
      var haptics = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') haptics++;
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final hold = await tester.startGesture(_on(tester, 0.05));
      await tester.pump(const Duration(milliseconds: 200));
      expect(haptics, 1);

      // Still in the light stretch: no snap. Into deep: one.
      await hold.moveTo(_on(tester, 0.1));
      await tester.pump();
      expect(haptics, 1);
      await hold.moveTo(_on(tester, 0.25));
      await tester.pump();
      expect(haptics, 2);
      await hold.up();
    });
  });

  group('the stage tiles', () {
    Future<void> tapDeepTile(WidgetTester tester) => tester.tap(
      find.descendant(
        of: find.byType(SleepStageTiles),
        matching: find.text('Deep'),
      ),
    );

    testWidgets('a tap brings that stage forward on the ring, then lets go', (
      tester,
    ) async {
      await _pump(tester);
      expect(_ring(tester).pulse, 0);

      await tapDeepTile(tester);
      // The first frame starts the clock; the second is 300 ms into it.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_ring(tester).pulseStage, SleepStage.deep);
      expect(_ring(tester).pulse, greaterThan(0));

      await tester.pumpAndSettle();
      expect(_ring(tester).pulse, 0);
    });

    testWidgets('with Reduce Motion nothing pulses', (tester) async {
      await _pump(tester, reduceMotion: true);
      await tapDeepTile(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(_ring(tester).pulse, 0);
    });
  });
}
