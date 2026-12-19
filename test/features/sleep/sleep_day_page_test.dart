// Someone awake at 00:30 is still in the same evening: the Sleep page keeps
// the outlook and Wind down, and never says "Good morning".

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/application/wake_alarm_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_tonight_outlook_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_wake_alarm_card.dart';
import 'package:herculex/services/platform/alarm_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fixed_sleep_day.dart';
import '../../support/sleep_page_harness.dart';
import '../../support/sleep_report_fixture.dart';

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
