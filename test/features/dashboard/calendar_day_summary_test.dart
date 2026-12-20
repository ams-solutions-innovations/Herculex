import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/calendar_day_summary.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  group('CalendarDaySummary.mark', () {
    ScheduledWorkoutData schedule(String status) => ScheduledWorkoutData(
      id: 1,
      dateIso: '2026-11-25',
      status: status,
      orderIndex: 0,
      occurrenceIndex: 0,
    );

    CalendarDaySummary day(List<String> statuses) => CalendarDaySummary(
      date: DateTime(2026, 11, 25),
      dateIso: '2026-11-25',
      isToday: true,
      scheduled: [
        for (final s in statuses)
          CalendarScheduleEntry(schedule: schedule(s), title: 'Push A'),
      ],
      completedSessions: const [],
    );

    test('a skipped workout no longer marks the day as a workout day', () {
      final skipped = day([ScheduleStatus.skipped]);
      expect(skipped.hasOpen, isFalse);
      expect(skipped.isSkipped, isTrue);
      expect(skipped.mark, CalendarDayMark.skipped);
    });

    test('planned, moved and in-progress sessions are still to train', () {
      for (final status in [
        ScheduleStatus.planned,
        ScheduleStatus.moved,
        ScheduleStatus.inProgress,
      ]) {
        expect(day([status]).mark, CalendarDayMark.planned, reason: status);
      }
    });

    test('one skipped and one open session still leaves a workout', () {
      final mixed = day([ScheduleStatus.skipped, ScheduleStatus.planned]);
      expect(mixed.isSkipped, isFalse);
      expect(mixed.mark, CalendarDayMark.planned);
    });

    test('done wins, and an empty day is a rest day', () {
      expect(day([ScheduleStatus.done]).mark, CalendarDayMark.done);
      expect(day(const []).isRestDay, isTrue);
      expect(day(const []).mark, CalendarDayMark.none);
    });
  });

  group('weekCalendarSummaryProvider', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      db = await openTestDatabase();
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          // Wednesday 25 November 2026: the week runs Mon 23 → Sun 29.
          clockProvider.overrideWithValue(
            FakeClock(DateTime(2026, 11, 25, 10)),
          ),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<int> programDay(String name, {bool archived = false}) async {
      final programId = await db
          .into(db.programs)
          .insert(
            ProgramsCompanion.insert(
              name: 'Block',
              weeks: const Value(4),
              archived: Value(archived),
            ),
          );
      final weekId = await db
          .into(db.programWeeks)
          .insert(
            ProgramWeeksCompanion.insert(programId: programId, weekIndex: 0),
          );
      final dayId = await db
          .into(db.programDays)
          .insert(
            ProgramDaysCompanion.insert(
              programWeekId: weekId,
              dayOfWeek: 1,
              name: name,
            ),
          );
      return dayId;
    }

    Future<void> schedule(
      String dateIso,
      int? dayId, {
      String status = ScheduleStatus.planned,
      DateTime? deletedAt,
      String? oneOff,
    }) async {
      int? programId;
      if (dayId != null) {
        final day = await (db.select(
          db.programDays,
        )..where((d) => d.id.equals(dayId))).getSingle();
        final week = await (db.select(
          db.programWeeks,
        )..where((w) => w.id.equals(day.programWeekId))).getSingle();
        programId = week.programId;
      }
      await db
          .into(db.scheduledWorkouts)
          .insert(
            ScheduledWorkoutsCompanion.insert(
              dateIso: dateIso,
              programDayId: Value(dayId),
              programId: Value(programId),
              status: Value(status),
              deletedAt: Value(deletedAt),
              oneOffPlanJson: Value(
                oneOff == null ? null : jsonEncode({'name': oneOff}),
              ),
            ),
          );
    }

    Future<List<CalendarDaySummary>> readWeek() async {
      final sub = container.listen(
        weekCalendarSummaryProvider(DateTime(2026, 11, 25)),
        (_, _) {},
      );
      for (var i = 0; i < 100; i++) {
        final value = sub.read();
        if (value is AsyncData<List<CalendarDaySummary>>) return value.value;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      throw StateError('week summary never loaded');
    }

    test('the week starts on the first weekday the user chose', () async {
      // Default: Monday. Wed 25 Nov belongs to Mon 23 → Sun 29.
      expect((await readWeek()).first.date, DateTime(2026, 11, 23));

      // Sunday: the same Wednesday belongs to Sun 22 → Sat 28, and a workout
      // on the 22nd is now inside it.
      await container.read(firstWeekdayProvider.notifier).set(DateTime.sunday);
      final week = await readWeek();

      expect(week.map((d) => d.date.day), [22, 23, 24, 25, 26, 27, 28]);
      expect(week.map((d) => d.date.weekday).first, DateTime.sunday);
      expect(week.where((d) => d.isToday).single.date.day, 25);
    });

    test(
      'skipped, deleted and archived schedules never read as planned',
      () async {
        final push = await programDay('Push A');
        final legs = await programDay('Legs');
        final archived = await programDay('Old Upper', archived: true);
        final gone = await programDay('Removed Day');
        await (db.update(
          db.programDays,
        )..where((d) => d.id.equals(gone))).write(
          ProgramDaysCompanion(deletedAt: Value(DateTime(2026, 11, 1))),
        );

        await schedule('2026-11-23', push);
        await schedule('2026-11-25', legs, status: ScheduleStatus.skipped);
        await schedule('2026-11-26', push, deletedAt: DateTime(2026, 11, 20));
        await schedule('2026-11-27', archived);
        await schedule('2026-11-28', null, oneOff: 'Sprint session');
        await schedule('2026-11-29', gone);

        final week = await readWeek();
        expect(week, hasLength(7));
        final byDay = {for (final d in week) d.date.day: d};

        expect(byDay[23]!.mark, CalendarDayMark.planned);
        expect(byDay[23]!.scheduled.single.title, 'Push A');

        // Today, skipped: the reported bug — it used to show as a workout.
        expect(byDay[25]!.isToday, isTrue);
        expect(byDay[25]!.mark, CalendarDayMark.skipped);
        expect(byDay[25]!.hasOpen, isFalse);

        expect(byDay[26]!.isRestDay, isTrue, reason: 'deleted schedule');
        expect(byDay[27]!.isRestDay, isTrue, reason: 'archived program');
        expect(byDay[28]!.scheduled.single.title, 'Sprint session');
        expect(byDay[29]!.isRestDay, isTrue, reason: 'deleted program day');
      },
    );

    test('skipping updates the summary live', () async {
      final push = await programDay('Push A');
      await schedule('2026-11-25', push);
      var week = await readWeek();
      expect(week.firstWhere((d) => d.isToday).mark, CalendarDayMark.planned);

      await (db.update(db.scheduledWorkouts)).write(
        const ScheduledWorkoutsCompanion(status: Value(ScheduleStatus.skipped)),
      );
      for (var i = 0; i < 100; i++) {
        week = await readWeek();
        if (week.firstWhere((d) => d.isToday).mark == CalendarDayMark.skipped) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(week.firstWhere((d) => d.isToday).mark, CalendarDayMark.skipped);
    });
  });
}
