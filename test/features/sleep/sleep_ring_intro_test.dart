// Each new visit, selected night and Last night / Tonight switch draws once.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/shell/sleep_tab_view.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_ring.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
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

/// How much of the night the ring has drawn so far.
double _drawn(WidgetTester tester) => tester
    .widgetList<CustomPaint>(
      find.descendant(
        of: find.byType(SleepRing),
        matching: find.byType(CustomPaint),
      ),
    )
    .map((c) => c.painter)
    .whereType<SleepRingPainter>()
    .single
    .progress;

Future<SharedPreferences> _prefs([Map<String, Object> seed = const {}]) async {
  SharedPreferences.setMockInitialValues(seed);
  return SharedPreferences.getInstance();
}

void main() {
  group('the Sleep page', () {
    testWidgets('an inactive tab waits for each visit and ignores rebuilds', (
      tester,
    ) async {
      final container = await pumpSleepPage(
        tester,
        home: const SleepTabView(),
        prefs: await _prefs({'sleep_ring_drawn_v1': sleepPageIso}),
        record: _record,
        segments: _segments,
      );
      expect(_drawn(tester), 1);
      final tabs = container.read(mainTabIndexProvider.notifier);
      for (var visit = 0; visit < 2; visit++) {
        tabs.state = MainTab.sleep.index;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(_drawn(tester), inExclusiveRange(0, 1));
        await tester.pumpAndSettle();
        container.invalidate(sleepLayoutProvider);
        await tester.pump();
        expect(_drawn(tester), 1);
        tabs.state = MainTab.train.index;
        await tester.pump();
      }
    });

    testWidgets('scrolling off screen and back does not spend another intro', (
      tester,
    ) async {
      await pumpSleepPage(
        tester,
        prefs: await _prefs(),
        record: _record,
        segments: _segments,
      );
      expect(_drawn(tester), lessThan(1));
      tester.view.physicalSize = const Size(390, 700);
      await tester.pumpAndSettle();
      final scroll = find.byType(CustomScrollView).first;
      await tester.drag(scroll, const Offset(0, -1800));
      await tester.pumpAndSettle();
      expect(find.byType(SleepRing), findsNothing);
      await tester.drag(scroll, const Offset(0, 2000));
      await tester.pump();
      expect(_drawn(tester), 1);
    });

    testWidgets(
      'a slow history read waits for the selected night before drawing',
      (tester) async {
        final previous = StreamController<SleepRecord?>();
        addTearDown(previous.close);
        await pumpSleepPage(
          tester,
          prefs: await _prefs(),
          record: _record,
          segments: _segments,
          overrides: [
            selectedSleepRecordProvider.overrideWith(
              (ref) => ref.watch(selectedSleepDateProvider) == sleepPageDay
                  ? Stream.value(_record)
                  : previous.stream,
            ),
          ],
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Previous night'));
        await tester.pumpAndSettle();
        expect(find.byType(SleepRing), findsNothing);
        previous.add(
          SleepRecord.fromHours(dateIso: '2026-12-08', totalHours: 7),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50)); // card mounts
        await tester.pump(const Duration(milliseconds: 150));
        expect(_drawn(tester), inExclusiveRange(0, 1));
        await tester.pumpAndSettle();
        expect(_drawn(tester), 1);
      },
    );

    testWidgets('Reduce Motion opens complete', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final prefs = await _prefs();
      await pumpSleepPage(
        tester,
        prefs: prefs,
        record: _record,
        segments: _segments,
      );
      expect(_drawn(tester), 1);
      await tester.tap(find.byTooltip('Previous night'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today'));
      await tester.pump();
      expect(_drawn(tester), 1);
    });

    testWidgets('swiping to a night and tapping Today both replay the ring', (
      tester,
    ) async {
      await pumpSleepPage(
        tester,
        prefs: await _prefs(),
        record: _record,
        segments: _segments,
        overrides: [
          selectedSleepRecordProvider.overrideWith((ref) {
            final day = ref.watch(selectedSleepDateProvider);
            return Stream.value(
              day == sleepPageDay
                  ? _record
                  : SleepRecord.fromHours(dateIso: '2026-12-08', totalHours: 7),
            );
          }),
        ],
      );
      await tester.pumpAndSettle();
      expect(_drawn(tester), 1);

      await tester.drag(find.byType(SleepRing), const Offset(200, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50)); // card mounts
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Tuesday, Dec 8'), findsOneWidget);
      expect(_drawn(tester), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(_drawn(tester), 1);

      await tester.tap(find.text('Today'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50)); // card mounts
      await tester.pump(const Duration(milliseconds: 400));
      expect(_drawn(tester), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(_drawn(tester), 1);
    });

    testWidgets(
      'the 18:00 slide and the return to Last night replay on the same wake date',
      (tester) async {
        final clock = FakeClock(DateTime(2026, 12, 9, 17, 59));
        await pumpSleepPage(
          tester,
          prefs: await _prefs(),
          record: _record,
          segments: _segments,
          overrides: [clockProvider.overrideWithValue(clock)],
        );
        await tester.pumpAndSettle();
        expect(_drawn(tester), 1);
        clock.advance(const Duration(minutes: 1));
        await tester.pump(const Duration(minutes: 1));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byTooltip('Last night'), findsOneWidget);
        expect(_drawn(tester), inExclusiveRange(0, 1));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Last night'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(_drawn(tester), inExclusiveRange(0, 1));
        await tester.pumpAndSettle();
        expect(_drawn(tester), 1);
      },
    );
  });
}
