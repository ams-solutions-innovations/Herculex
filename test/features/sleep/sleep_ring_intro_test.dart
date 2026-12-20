// The ring draws once per visit, including when a retained tab becomes active.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/shell/sleep_tab_view.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_ring.dart';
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
    });

    testWidgets('stepping to another day does not draw the ring again', (
      tester,
    ) async {
      final prefs = await _prefs();
      await pumpSleepPage(
        tester,
        prefs: prefs,
        record: _record,
        segments: _segments,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pump();
      expect(_drawn(tester), 1);
    });
  });
}
