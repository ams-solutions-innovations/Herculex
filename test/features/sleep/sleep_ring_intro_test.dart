// The Sleep ring draws the night on the first open of each day, and the screen
// opens complete after that, with Reduce Motion on, and when stepping days.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/data/sleep_intro_store.dart';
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
  group('SleepIntroStore', () {
    test('plays until the day is marked, then again the next day', () async {
      final store = SleepIntroStore(await _prefs());
      expect(store.shouldPlayOn('2026-12-09'), isTrue);

      await store.markPlayed('2026-12-09');
      expect(store.shouldPlayOn('2026-12-09'), isFalse);
      expect(store.shouldPlayOn('2026-12-10'), isTrue);
    });
  });

  group('the Sleep page', () {
    testWidgets('draws the night on the first open of the day', (tester) async {
      final prefs = await _prefs();
      await pumpSleepPage(
        tester,
        prefs: prefs,
        record: _record,
        segments: _segments,
      );
      expect(_drawn(tester), lessThan(1));

      await tester.pumpAndSettle();
      expect(_drawn(tester), 1);
      expect(prefs.getString(SleepIntroStore.key), sleepPageIso);
    });

    testWidgets('opens complete once it has drawn today', (tester) async {
      final prefs = await _prefs({SleepIntroStore.key: sleepPageIso});
      await pumpSleepPage(
        tester,
        prefs: prefs,
        record: _record,
        segments: _segments,
      );
      expect(_drawn(tester), 1);
    });

    testWidgets('draws again the next day', (tester) async {
      final prefs = await _prefs({SleepIntroStore.key: '2026-12-08'});
      await pumpSleepPage(
        tester,
        prefs: prefs,
        record: _record,
        segments: _segments,
      );
      expect(_drawn(tester), lessThan(1));
      await tester.pumpAndSettle();
      expect(prefs.getString(SleepIntroStore.key), sleepPageIso);
    });

    testWidgets('Reduce Motion opens complete and keeps the day unspent', (
      tester,
    ) async {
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
      expect(prefs.getString(SleepIntroStore.key), isNull);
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
