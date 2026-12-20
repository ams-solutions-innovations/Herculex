import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_calendar.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_calendar_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sleep_page_harness.dart';

void main() {
  group('calendar maths', () {
    test('heat steps follow the share of the goal', () {
      expect(SleepHeat.of(8, 8), SleepHeat.met);
      expect(SleepHeat.of(9, 8), SleepHeat.met);
      expect(SleepHeat.of(7, 8), SleepHeat.near);
      expect(SleepHeat.of(6, 8), SleepHeat.low);
      expect(SleepHeat.of(5, 8), SleepHeat.short);
      expect(SleepHeat.of(5, 0), SleepHeat.met);
    });

    test('a week runs Monday to Sunday around any day in it', () {
      final days = weekDaysOf(DateTime(2026, 12, 9));
      expect(days.first, DateTime(2026, 12, 7));
      expect(days.last, DateTime(2026, 12, 13));
      expect(weekDaysOf(DateTime(2026, 12, 13)).first, DateTime(2026, 12, 7));
    });

    test('a week can start on a Sunday instead', () {
      final days = weekDaysOf(
        DateTime(2026, 12, 9),
        firstWeekday: DateTime.sunday,
      );
      expect(days.first, DateTime(2026, 12, 6));
      expect(days.last, DateTime(2026, 12, 12));
      // A Sunday is the first day of its own week.
      expect(
        weekDaysOf(DateTime(2026, 12, 13), firstWeekday: DateTime.sunday).first,
        DateTime(2026, 12, 13),
      );
    });

    test('a Sunday-first month grid has the blanks of a Sunday start', () {
      // 1 Dec 2026 is a Tuesday: two blanks (Sun, Mon) rather than one.
      final grid = monthGridOf(
        DateTime(2026, 12),
        firstWeekday: DateTime.sunday,
      );
      expect(grid.first.take(2), [null, null]);
      expect(grid.first[2], DateTime(2026, 12, 1));
      expect(grid.every((w) => w.length == 7), isTrue);
      expect(grid.expand((w) => w).whereType<DateTime>(), hasLength(31));
    });

    test('a month grid is whole weeks with blanks outside the month', () {
      final grid = monthGridOf(DateTime(2026, 12));
      // 1 Dec 2026 is a Tuesday.
      expect(grid.first.first, isNull);
      expect(grid.first[1], DateTime(2026, 12, 1));
      expect(grid.last.whereType<DateTime>().last, DateTime(2026, 12, 31));
      expect(grid.every((w) => w.length == 7), isTrue);
    });

    test('shifting a week never passes the newest night', () {
      final latest = DateTime(2026, 12, 9);
      expect(
        shiftWeeks(DateTime(2026, 12, 7), 1, latest: latest),
        DateTime(2026, 12, 9),
      );
      expect(
        shiftWeeks(DateTime(2026, 12, 9), -1, latest: latest),
        DateTime(2026, 12, 2),
      );
    });
  });

  group('on the Sleep page', () {
    late SharedPreferences prefs;
    final history = [
      const SleepRecord(dateIso: '2026-12-09', totalHours: 8.2),
      const SleepRecord(dateIso: '2026-12-08', totalHours: 5.0),
      const SleepRecord(dateIso: '2026-12-07', totalHours: 6.2),
      const SleepRecord(dateIso: '2026-12-03', totalHours: 7.4),
    ];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    Future<ProviderContainer> open(WidgetTester tester) => pumpSleepPage(
      tester,
      prefs: prefs,
      history: history,
      overrides: [
        sleepHistoryProvider(
          SleepCalendarSheet.historyDays,
        ).overrideWith((ref) => Stream.value(history)),
      ],
    );

    Color? dotColor(WidgetTester tester, String iso) {
      final box = tester.widget<Container>(
        find.byKey(ValueKey('sleep-dot-$iso')),
      );
      return (box.decoration as BoxDecoration).color;
    }

    testWidgets('the strip shows the week with a dot per night', (
      tester,
    ) async {
      await open(tester);
      expect(find.byKey(const ValueKey('sleep-week-strip')), findsOneWidget);
      // 8.2 h meets the 8 h goal, 5 h is far under, no record has no fill.
      expect(dotColor(tester, '2026-12-09'), isNotNull);
      expect(dotColor(tester, '2026-12-08'), isNotNull);
      expect(
        dotColor(tester, '2026-12-08'),
        isNot(dotColor(tester, '2026-12-09')),
      );
      expect(dotColor(tester, '2026-12-10'), isNull);
    });

    testWidgets('tapping a night opens it and tapping the newest returns', (
      tester,
    ) async {
      final container = await open(tester);
      await tester.tap(find.byKey(const ValueKey('sleep-dot-2026-12-07')));
      await tester.pumpAndSettle();
      expect(container.read(selectedSleepDateProvider).day, 7);

      await tester.tap(find.byKey(const ValueKey('sleep-dot-2026-12-09')));
      await tester.pumpAndSettle();
      expect(container.read(selectedSleepDateProvider).day, 9);
    });

    testWidgets('nights after the newest cannot be opened', (tester) async {
      final container = await open(tester);
      await tester.tap(find.byKey(const ValueKey('sleep-dot-2026-12-11')));
      await tester.pumpAndSettle();
      expect(container.read(selectedSleepDateProvider).day, 9);
    });

    testWidgets('swiping the strip back moves a week', (tester) async {
      final container = await open(tester);
      await tester.fling(
        find.byKey(const ValueKey('sleep-week-strip')),
        const Offset(400, 0),
        1500,
      );
      await tester.pumpAndSettle();
      expect(container.read(selectedSleepDateProvider), DateTime(2026, 12, 2));
    });

    testWidgets('the date opens a month heat map and a day opens its night', (
      tester,
    ) async {
      final container = await open(tester);
      await tester.tap(find.byKey(const ValueKey('sleep-open-calendar')));
      await tester.pumpAndSettle();
      expect(find.text('Sleep calendar'), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('4 nights · average 6.7 h'), findsOneWidget);
      expect(find.text('Goal met'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('sleep-calendar-2026-12-03')));
      await tester.pumpAndSettle();
      expect(find.text('Sleep calendar'), findsNothing);
      expect(container.read(selectedSleepDateProvider), DateTime(2026, 12, 3));
    });

    testWidgets('Sunday weeks: the strip starts on the Sunday', (tester) async {
      await prefs.setInt(FirstWeekdayNotifier.prefsKey, DateTime.sunday);
      await open(tester);

      final sunday = tester.getTopLeft(
        find.byKey(const ValueKey('sleep-dot-2026-12-06')),
      );
      final monday = tester.getTopLeft(
        find.byKey(const ValueKey('sleep-dot-2026-12-07')),
      );
      expect(sunday.dx, lessThan(monday.dx));
    });

    testWidgets('Monday weeks: the strip ends on the Sunday', (tester) async {
      await open(tester);

      final sunday = tester.getTopLeft(
        find.byKey(const ValueKey('sleep-dot-2026-12-13')),
      );
      final monday = tester.getTopLeft(
        find.byKey(const ValueKey('sleep-dot-2026-12-07')),
      );
      expect(sunday.dx, greaterThan(monday.dx));
    });

    testWidgets('the month calendar follows the first weekday too', (
      tester,
    ) async {
      await prefs.setInt(FirstWeekdayNotifier.prefsKey, DateTime.sunday);
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('sleep-open-calendar')));
      await tester.pumpAndSettle();

      final sunday = tester.getTopLeft(
        find.byKey(const ValueKey('sleep-calendar-2026-12-06')),
      );
      final monday = tester.getTopLeft(
        find.byKey(const ValueKey('sleep-calendar-2026-12-07')),
      );
      expect(sunday.dx, lessThan(monday.dx));
      // The header row starts with the Sunday S, so it sits left of the M.
      // Look inside the sheet only: the strip behind it has letters too.
      Finder inSheet(String letter) => find.descendant(
        of: find.byType(SleepCalendarSheet),
        matching: find.text(letter),
      );
      final leftmostS = tester.getTopLeft(inSheet('S').first).dx;
      expect(leftmostS, lessThan(tester.getTopLeft(inSheet('M')).dx));
    });

    testWidgets('the calendar steps back a month but not past the newest', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('sleep-open-calendar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sleep-calendar-previous')));
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('No nights recorded this month.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sleep-calendar-next')));
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      final next = tester.widget<IconButton>(
        find.byKey(const ValueKey('sleep-calendar-next')),
      );
      expect(next.onPressed, isNull);
    });
  });
}
