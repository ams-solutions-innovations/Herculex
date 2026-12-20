// Someone awake at 00:30 is still in the same evening: the Sleep page keeps
// the outlook and Wind down, and never says "Good morning".

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/application/wake_alarm_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_day.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_summary_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_tonight_outlook_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_wake_alarm_card.dart';
import 'package:herculex/services/platform/alarm_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fixed_sleep_day.dart';
import '../../support/sleep_page_harness.dart';
import '../../support/sleep_report_fixture.dart';

class _ChangingDay extends SleepDayNotifier {
  @override
  SleepDay build() => sleepDayFor(ref.watch(clockProvider).now());

  void refresh() => ref.invalidateSelf();
}

TonightOutlook _outlook() => TonightOutlook(
  exposuresToday: const {},
  expected: const [],
  research: const [],
  suggestedBedtime: DateTime(2026, 12, 9, 23, 5),
  debtHours: 0,
  suggestions: const [],
);

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  /// The Sleep page of 2026-12-09's evening, read at [now].
  Future<ProviderContainer> pumpAt(
    WidgetTester tester,
    DateTime now, {
    required bool outlook,
    AlarmKind alarm = AlarmKind.none,
  }) {
    return pumpSleepPage(
      tester,
      prefs: prefs,
      record: SleepRecord.fromHours(dateIso: sleepPageIso, totalHours: 7),
      report: buildSleepReport(outlook: outlook ? _outlook() : null),
      overrides: [
        clockProvider.overrideWithValue(FakeClock(now)),
        fixedSleepDayAt(now),
        alarmKindProvider.overrideWith((ref) async => alarm),
      ],
    );
  }

  const last = 'Last night, Tue 8 to Wed 9 Dec';
  const tonight = 'Tonight, Wed 9 to Thu 10 Dec';

  void expectFirst(WidgetTester tester, {required bool tonightFirst}) {
    expect(find.text(tonightFirst ? tonight : last), findsOneWidget);
    expect(find.textContaining('Today,'), findsNothing);
    expect(find.byType(SleepSummaryCard), findsOneWidget);
    final lastY = tester.getTopLeft(find.text('Last night')).dy;
    final tonightY = tester.getTopLeft(find.text('Tonight')).dy;
    expect(tonightY, tonightFirst ? lessThan(lastY) : greaterThan(lastY));
  }

  for (final (time, tonightFirst) in [
    (DateTime(2026, 12, 9, 8), false),
    (DateTime(2026, 12, 9, 15), false),
    (DateTime(2026, 12, 9, 17, 59), false),
    (DateTime(2026, 12, 9, 18), true),
    (DateTime(2026, 12, 9, 19), true),
    (DateTime(2026, 12, 10, 0, 30), true),
  ]) {
    testWidgets('the header follows the first section at $time', (
      tester,
    ) async {
      await pumpAt(tester, time, outlook: time.hour != 8);
      expectFirst(tester, tonightFirst: tonightFirst);
    });
  }

  testWidgets('an open page switches at 18:00 without changing the wake date', (
    tester,
  ) async {
    final container = await pumpAt(
      tester,
      DateTime(2026, 12, 9, 17, 59),
      outlook: true,
    );
    expectFirst(tester, tonightFirst: false);
    final clock = container.read(clockProvider) as FakeClock;
    clock.advance(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expectFirst(tester, tonightFirst: true);
    expect(container.read(selectedSleepDateProvider), sleepPageDay);
  });

  testWidgets('18:00 slides Tonight in instead of cutting to it', (
    tester,
  ) async {
    final container = await pumpAt(
      tester,
      DateTime(2026, 12, 9, 17, 59),
      outlook: true,
    );
    (container.read(clockProvider) as FakeClock).advance(
      const Duration(minutes: 1),
    );
    await tester.pump(const Duration(minutes: 1));
    await tester.pump(const Duration(milliseconds: 50));
    final moving = tester.widgetList<FractionalTranslation>(
      find.byType(FractionalTranslation),
    );
    expect(
      moving.any((m) => m.translation.dx != 0),
      isTrue,
      reason: 'the page is still moving shortly after 18:00',
    );
    await tester.pumpAndSettle();
    expectFirst(tester, tonightFirst: true);
  });

  testWidgets(
    'switching sections cross-fades the lead without moving its top edge',
    (tester) async {
      await pumpAt(tester, DateTime(2026, 12, 9, 8), outlook: false);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tonight'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final windDown = find.text('Wind down').first;
      final top = tester.getTopLeft(windDown).dy;
      final transitions = tester.widgetList<FadeTransition>(
        find.ancestor(of: windDown, matching: find.byType(FadeTransition)),
      );
      expect(
        transitions.any((t) => t.opacity.value > 0 && t.opacity.value < 1),
        isTrue,
      );
      expect(find.text(last), findsOneWidget);
      expect(find.text(tonight), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(windDown).dy, closeTo(top, 1));
      expectFirst(tester, tonightFirst: true);
    },
  );

  testWidgets('Reduce Motion switches sections immediately', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpAt(tester, DateTime(2026, 12, 9, 8), outlook: false);
    await tester.tap(find.byTooltip('Tonight'));
    await tester.pump();
    expect(find.text(last), findsNothing);
    expectFirst(tester, tonightFirst: true);
  });

  testWidgets('18:00 does not pull someone out of an earlier night', (
    tester,
  ) async {
    final container = await pumpAt(
      tester,
      DateTime(2026, 12, 9, 17, 59),
      outlook: true,
    );
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    final shown = container.read(selectedSleepDateProvider);
    (container.read(clockProvider) as FakeClock).advance(
      const Duration(minutes: 1),
    );
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(container.read(selectedSleepDateProvider), shown);
    expect(find.text(tonight), findsNothing);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expectFirst(tester, tonightFirst: false);
  });

  testWidgets(
    'the alarm draft follows the night across swipes and resets on wake',
    (tester) async {
      final clock = FakeClock(DateTime(2026, 12, 10, 3, 59));
      final day = _ChangingDay();
      await pumpSleepPage(
        tester,
        prefs: prefs,
        overrides: [
          clockProvider.overrideWithValue(clock),
          sleepDayProvider.overrideWith(() => day),
          alarmKindProvider.overrideWith((ref) async => AlarmKind.alarm),
        ],
      );
      final alarm = find.byType(SleepWakeAlarmCard);
      final before = tester.state(alarm);
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(tester.state(alarm), same(before));
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(find.text(tonight), findsOneWidget);
      clock.advance(const Duration(minutes: 1));
      day.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Last night, Wed 9 to Thu 10 Dec'), findsOneWidget);
      expect(tester.state(alarm), isNot(same(before)));
    },
  );

  testWidgets('resume keeps a manual switch and catches a missed 18:00', (
    tester,
  ) async {
    final container = await pumpAt(
      tester,
      DateTime(2026, 12, 9, 17),
      outlook: false,
    );
    final clock = container.read(clockProvider) as FakeClock;
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expectFirst(tester, tonightFirst: true);
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    clock.advance(const Duration(hours: 2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expectFirst(tester, tonightFirst: true);
  });

  testWidgets('the date range fits between the arrows on a narrow phone', (
    tester,
  ) async {
    await pumpAt(tester, DateTime(2026, 12, 9, 19), outlook: false);
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpAndSettle();
    expect(find.text(tonight), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swiping back from Tonight visits last night before history', (
    tester,
  ) async {
    final container = await pumpAt(
      tester,
      DateTime(2026, 12, 9, 19),
      outlook: false,
    );
    Future<void> swipe(String header, double dx) async {
      await tester.drag(find.text(header), Offset(dx, 0));
      await tester.pumpAndSettle();
    }

    await swipe(tonight, 180);
    expectFirst(tester, tonightFirst: false);
    expect(container.read(selectedSleepDateProvider), sleepPageDay);
    await swipe(last, 180);
    expect(find.text('Tuesday, Dec 8'), findsOneWidget);
    expect(find.text('Wind down'), findsNothing);
    expect(find.text('How did you sleep?'), findsNothing);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expectFirst(tester, tonightFirst: false);
    await swipe(last, -180);
    expectFirst(tester, tonightFirst: true);
    await swipe(tonight, -180);
    expect(container.read(selectedSleepDateProvider), sleepPageDay);
  });

  testWidgets(
    'after midnight the saved answer stays editable, including history',
    (tester) async {
      final now = DateTime(2026, 12, 10, 3, 59);
      final container = await pumpAt(tester, now, outlook: true);
      final repo = container.read(sleepCheckInRepositoryProvider);
      const previous = '2026-12-08';
      await repo.saveMood(sleepPageIso, SleepMood.good, now);
      await repo.save(
        SleepCheckIn(
          dateIso: previous,
          mood: SleepMood.poor,
          savedAt: now,
          note: 'Late noise',
          feelings: const {MorningFeeling.groggy},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      await tester.tap(find.byTooltip('Last night'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous night'));
      await tester.pumpAndSettle();
      expect(find.text('How did you sleep?'), findsNothing);
      expect(find.text('Late noise'), findsOneWidget);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Late noise',
      );
      expect(find.text('Skip for today'), findsNothing);
      await tester.tap(find.text('Great').last);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(repo.forDate(previous)!.mood, SleepMood.great);
      expect(repo.forDate(previous)!.feelings, {MorningFeeling.groggy});
      expect(repo.forDate(sleepPageIso)!.mood, SleepMood.good);
      expect(container.read(selectedSleepDateProvider), DateTime(2026, 12, 8));
      expect(find.textContaining('You felt great'), findsOneWidget);
    },
  );

  testWidgets('a morning wake time can still be later the same day', (
    tester,
  ) async {
    await pumpAt(
      tester,
      DateTime(2026, 12, 9, 8),
      outlook: false,
      alarm: AlarmKind.alarm,
    );
    expect(
      find.text('Wake times count from now and can fall later today.'),
      findsOneWidget,
    );
    expect(find.text('WAKE UP'), findsOneWidget);
  });

  for (final hidden in [false, true]) {
    testWidgets(
      '19:00 keeps Wind down and alarm with a ${hidden ? "hidden" : "missing"} outlook',
      (tester) async {
        if (hidden) await prefs.setString('sleep_layout_v1', 'tonight:0');
        await pumpAt(
          tester,
          DateTime(2026, 12, 9, 19),
          outlook: hidden,
          alarm: AlarmKind.alarm,
        );
        expect(find.byType(SleepTonightOutlookCard), findsNothing);
        expect(find.text('Wind down'), findsOneWidget);
        expect(find.text('WAKE UP'), findsOneWidget);
        final button = find.widgetWithText(FilledButton, 'Wind down');
        final alarm = find.byType(SleepWakeAlarmCard);
        expect(tester.getSize(button).width, tester.getSize(alarm).width);
        expect(
          tester.getTopLeft(button).dy,
          lessThan(tester.getTopLeft(alarm).dy),
        );
      },
    );
  }

  group('after midnight, before the cut-off', () {
    for (final at in [
      DateTime(2026, 12, 10, 0, 1),
      DateTime(2026, 12, 10, 0, 30),
      DateTime(2026, 12, 10, 3, 59),
    ]) {
      testWidgets(
        'at ${at.hour}:${at.minute.toString().padLeft(2, '0')} the Tonight '
        'card and Wind down are there, and it is not morning',
        (tester) async {
          final container = await pumpAt(tester, at, outlook: true);

          expect(find.byType(SleepTonightOutlookCard), findsOneWidget);
          expect(find.text('Wind down'), findsOneWidget);
          expect(
            tester.getTopLeft(find.text('Wind down')).dy,
            lessThan(
              tester.getTopLeft(find.byType(SleepTonightOutlookCard)).dy,
            ),
          );
          expect(find.text('Aim for bed by 23:05'), findsOneWidget);
          expect(find.textContaining('Good morning'), findsNothing);
          // Still on the evening's date, not the new calendar one.
          expect(
            container.read(selectedSleepDateProvider),
            DateTime(2026, 12, 9),
          );
          expect(container.read(sleepDayProvider).isEvening, isTrue);
        },
      );
    }
  });

  group('from the cut-off', () {
    testWidgets('at 04:01 the morning page has no outlook', (tester) async {
      final container = await pumpAt(
        tester,
        DateTime(2026, 12, 10, 4, 1),
        outlook: false,
      );

      expect(container.read(sleepDayProvider).isMorning, isTrue);
      expect(find.byType(SleepTonightOutlookCard), findsNothing);
      expect(find.text('Wind down'), findsOneWidget);
      expect(find.textContaining('Good morning'), findsNothing);
    });
  });
}
