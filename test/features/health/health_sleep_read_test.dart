import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/data/health_adapter.dart';
import 'package:herculex/features/health/data/health_service.dart';

import 'package:herculex/features/health/data/health_sync_marks.dart';
import 'package:herculex/features/sleep/data/sleep_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

/// The plugin on an iPhone: it has no sleep *session* type, and one type it
/// does not have fails the whole multi-type read.
class _IPhoneHealth extends Fake implements Health {
  _IPhoneHealth(this.points);

  final List<HealthDataPoint> points;

  /// Start of every read that asked for a sleep type.
  final List<DateTime> sleepReadsFrom = [];

  /// Reads starting before this fail, as a store sometimes does.
  DateTime? failReadsBefore;

  /// While set, sleep reads starting before Dec 6 wait for it: a slow
  /// history.
  Completer<void>? holdHistory;

  @override
  Future<void> configure() async {}

  @override
  bool isDataTypeAvailable(HealthDataType dataType) =>
      dataType != HealthDataType.SLEEP_SESSION;

  @override
  Future<List<HealthDataPoint>> getHealthDataFromTypes({
    required List<HealthDataType> types,
    Map<HealthDataType, HealthDataUnit>? preferredUnits,
    required DateTime startTime,
    required DateTime endTime,
    List<RecordingMethod> recordingMethodsToFilter = const [],
  }) async {
    for (final type in types) {
      if (!isDataTypeAvailable(type)) {
        throw HealthException(type, 'Not available on platform appleHealth');
      }
    }
    if (types.contains(HealthDataType.SLEEP_ASLEEP)) {
      sleepReadsFrom.add(startTime);
    }
    if (holdHistory case final hold?
        when types.contains(HealthDataType.SLEEP_ASLEEP) &&
            startTime.isBefore(DateTime(2026, 12, 6))) {
      await hold.future;
    }
    if (failReadsBefore case final limit? when startTime.isBefore(limit)) {
      throw HealthException(types.first, 'store unavailable');
    }
    return points
        .where(
          (p) =>
              types.contains(p.type) &&
              p.dateTo.isAfter(startTime) &&
              p.dateFrom.isBefore(endTime),
        )
        .toList();
  }

  @override
  Future<int?> getTotalStepsInInterval(
    DateTime startTime,
    DateTime endTime, {
    bool includeManualEntry = true,
  }) async => null;
}

HealthDataPoint _stage(HealthDataType type, DateTime from, DateTime to) =>
    HealthDataPoint(
      uuid: '${type.name}-${from.toIso8601String()}',
      value: NumericHealthValue(numericValue: to.difference(from).inMinutes),
      type: type,
      unit: HealthDataUnit.MINUTE,
      dateFrom: from,
      dateTo: to,
      sourcePlatform: HealthPlatformType.appleHealth,
      sourceDeviceId: 'watch',
      sourceId: 'com.apple.health',
      sourceName: 'Apple Watch',
    );

void main() {
  late AppDatabase db;

  setUp(() async => db = await openTestDatabase());
  tearDown(() => db.close());

  test('reads a night an Apple Watch recorded on an iPhone', () async {
    // Core ("light") sleep is most of what a watch records.
    final night = [
      _stage(
        HealthDataType.SLEEP_LIGHT,
        DateTime(2026, 12, 6, 23),
        DateTime(2026, 12, 7, 2),
      ),
      _stage(
        HealthDataType.SLEEP_DEEP,
        DateTime(2026, 12, 7, 2),
        DateTime(2026, 12, 7, 3),
      ),
      _stage(
        HealthDataType.SLEEP_AWAKE,
        DateTime(2026, 12, 7, 3),
        DateTime(2026, 12, 7, 3, 30),
      ),
      _stage(
        HealthDataType.SLEEP_REM,
        DateTime(2026, 12, 7, 3, 30),
        DateTime(2026, 12, 7, 5),
      ),
    ];
    final service = HealthService(
      db,
      FakeClock(DateTime(2026, 12, 7, 12)),
      health: PluginHealthAdapter(health: _IPhoneHealth(night)),
    );

    final read = await service.runDailySync();

    expect(read.sleepHours.isAvailable, isTrue, reason: '${read.sleepHours}');
    expect(read.sleepHours.value, 5.5, reason: 'awake time is not sleep');
    final stored = await db.select(db.healthSamples).get();
    expect(stored.where((s) => s.kind == 'sleep_hours').map((s) => s.value), [
      5.5,
    ]);
  });

  group('past nights', () {
    final clock = FakeClock(DateTime(2026, 12, 7, 12));
    late _IPhoneHealth health;
    late HealthService service;

    // Core sleep 23:00–07:00 ending on Dec 4, 5, 6 and 7.
    List<HealthDataPoint> fourNights() => [
      for (var day = 4; day <= 7; day++)
        _stage(
          HealthDataType.SLEEP_LIGHT,
          DateTime(2026, 12, day - 1, 23),
          DateTime(2026, 12, day, 7),
        ),
    ];

    Future<Map<String, double>> sleepRows() async => {
      for (final s in await db.select(db.healthSamples).get())
        if (s.kind == 'sleep_hours') s.dateIso: s.value,
    };

    late SharedPreferences prefs;

    HealthService serviceAt(DateTime now) => HealthService(
      db,
      FakeClock(now),
      health: PluginHealthAdapter(health: health),
      marks: HealthSyncMarks(prefs),
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      clock.set(DateTime(2026, 12, 7, 12));
      health = _IPhoneHealth(fourNights());
      service = serviceAt(clock.now());
    });

    test('past nights are imported, not only last night', () async {
      await service.runDailySync();
      await service.pastSleepImport;
      expect(await sleepRows(), {
        '2026-12-04': 8.0,
        '2026-12-05': 8.0,
        '2026-12-06': 8.0,
        '2026-12-07': 8.0,
      });
    });

    test('a night entered by hand is not overwritten', () async {
      await SleepRepository(
        db,
        clock,
      ).saveManualSleep(dateIso: '2026-12-05', totalHours: 6.0);
      await service.runDailySync();
      await service.pastSleepImport;
      expect((await sleepRows())['2026-12-05'], 6.0);
    });

    test('past nights are read once a day', () async {
      await service.runDailySync();
      await service.pastSleepImport;
      final reads = health.sleepReadsFrom.length;
      await service.runDailySync();
      await service.pastSleepImport;
      expect(health.sleepReadsFrom, hasLength(reads + 1), reason: 'today only');
    });

    test('the first sync imports every night in Health, years back', () async {
      health.points.add(
        _stage(
          HealthDataType.SLEEP_LIGHT,
          DateTime(2019, 3, 9, 23),
          DateTime(2019, 3, 10, 7),
        ),
      );
      await service.runDailySync();
      await service.pastSleepImport;
      expect((await sleepRows())['2019-03-10'], 8.0);
      expect(
        health.sleepReadsFrom.reduce((a, b) => a.isBefore(b) ? a : b),
        sleepHistoryFloor,
      );
    });

    test('a night across two history reads is counted once', () async {
      final boundary = sleepHistoryFloor.addDays(sleepHistoryChunkDays * 40);
      health.points.add(
        _stage(
          HealthDataType.SLEEP_LIGHT,
          boundary.subtract(const Duration(hours: 2)),
          boundary.add(const Duration(hours: 6)),
        ),
      );
      await service.runDailySync();
      await service.pastSleepImport;
      final night =
          '${boundary.year}-${boundary.month.toString().padLeft(2, '0')}-'
          '${boundary.day.toString().padLeft(2, '0')}';
      expect((await sleepRows())[night], 8.0);
    });

    test(
      'once the history is in, later days read only the last 30 nights',
      () async {
        await service.runDailySync();
        await service.pastSleepImport;
        health.sleepReadsFrom.clear();

        final later = serviceAt(DateTime(2026, 12, 8, 9));
        await later.runDailySync();
        await later.pastSleepImport;
        expect(
          health.sleepReadsFrom.every(
            (d) => !d.isBefore(DateTime(2026, 11, 6)),
          ),
          isTrue,
          reason: '${health.sleepReadsFrom}',
        );
      },
    );

    test('a failed history import is tried again on the next sync', () async {
      health.failReadsBefore = DateTime(2026, 12, 6);
      await service.runDailySync();
      await service.pastSleepImport;
      health.failReadsBefore = null;
      health.sleepReadsFrom.clear();

      final retry = serviceAt(DateTime(2026, 12, 7, 13));
      await retry.runDailySync();
      await retry.pastSleepImport;
      expect(health.sleepReadsFrom, contains(sleepHistoryFloor));
    });

    test('a failing backfill does not fail the daily sync', () async {
      health.failReadsBefore = DateTime(2026, 12, 6);
      final read = await service.runDailySync();
      await service.pastSleepImport;
      await service.pastSleepImport;
      expect(read.sleepHours.isAvailable, isTrue);
      expect(await sleepRows(), {'2026-12-07': 8.0});
    });

    test("today's sleep does not wait for the history", () async {
      health.holdHistory = Completer<void>();
      final read = await service.runDailySync();
      expect(read.sleepHours.value, 8.0);
      expect(await sleepRows(), {'2026-12-07': 8.0});

      health.holdHistory!.complete();
      await service.pastSleepImport;
      expect((await sleepRows())['2026-12-05'], 8.0);
    });

    Future<SleepRecord?> night(String dateIso) =>
        SleepRepository(db, clock).getSleepForDate(dateIso);

    Future<List<SleepSegmentData>> segments(String dateIso) => (db.select(
      db.sleepSegments,
    )..where((t) => t.dateIso.equals(dateIso))).get();

    Future<void> sync(HealthService s) async {
      await s.runDailySync();
      await s.pastSleepImport;
    }

    // 23:00 light, 02:00 deep, 03:00 awake, 03:30 REM until 06:30.
    List<HealthDataPoint> staged(int day) => [
      _stage(
        HealthDataType.SLEEP_LIGHT,
        DateTime(2026, 12, day - 1, 23),
        DateTime(2026, 12, day, 2),
      ),
      _stage(
        HealthDataType.SLEEP_DEEP,
        DateTime(2026, 12, day, 2),
        DateTime(2026, 12, day, 3),
      ),
      _stage(
        HealthDataType.SLEEP_AWAKE,
        DateTime(2026, 12, day, 3),
        DateTime(2026, 12, day, 3, 30),
      ),
      _stage(
        HealthDataType.SLEEP_REM,
        DateTime(2026, 12, day, 3, 30),
        DateTime(2026, 12, day, 6, 30),
      ),
    ];

    test('past nights and today keep their times and stages', () async {
      health.points
        ..clear()
        ..addAll([...staged(5), ...staged(7)]);
      await sync(service);

      for (final day in ['2026-12-05', '2026-12-07']) {
        final record = (await night(day))!;
        final dayOfMonth = int.parse(day.substring(8));
        expect(record.totalHours, 7.0, reason: day);
        expect(record.bedtime, DateTime(2026, 12, dayOfMonth - 1, 23));
        expect(record.wakeTime, DateTime(2026, 12, dayOfMonth, 6, 30));
        expect(record.stages!.deepMinutes, 60);
        expect(record.stages!.remMinutes, 180);
        expect(record.stages!.lightMinutes, 180);
        expect(record.stages!.awakeMinutes, 30);
        expect((await segments(day)).map((s) => s.stage), [
          'light',
          'deep',
          'awake',
          'rem',
        ]);
      }
    });

    test(
      'nights imported without times get them, keeping their hours',
      () async {
        await db
            .into(db.healthSamples)
            .insert(
              HealthSamplesCompanion.insert(
                dateIso: '2026-12-05',
                kind: 'sleep_hours',
                value: 7.9,
              ),
            );
        await sync(service);

        final record = (await night('2026-12-05'))!;
        expect(record.totalHours, 7.9);
        expect(record.wakeTime, DateTime(2026, 12, 5, 7));
      },
    );

    test('a hand-entered night gets nothing from Health', () async {
      health.points
        ..clear()
        ..addAll([...staged(5), ...staged(7)]);
      final repo = SleepRepository(db, clock);
      await repo.saveManualSleep(dateIso: '2026-12-05', totalHours: 6);
      await repo.saveManualSleep(
        dateIso: '2026-12-07',
        totalHours: 6,
        deepHours: 1,
      );
      await sync(service);

      for (final day in ['2026-12-05', '2026-12-07']) {
        final record = (await night(day))!;
        expect(record.totalHours, 6, reason: day);
        expect(record.wakeTime, isNull, reason: day);
        expect(await segments(day), isEmpty, reason: day);
      }
    });

    test("today's hand entry survives a day Health has no sleep for", () async {
      health.points.clear();
      await SleepRepository(
        db,
        clock,
      ).saveManualSleep(dateIso: '2026-12-07', totalHours: 6);
      await sync(service);

      expect((await night('2026-12-07'))!.totalHours, 6);
    });

    test('a night stored while still asleep is completed later', () async {
      health.points
        ..clear()
        ..addAll(staged(7).take(2));
      await sync(serviceAt(DateTime(2026, 12, 7, 3)));
      expect((await night('2026-12-07'))!.wakeTime, DateTime(2026, 12, 7, 3));

      health.points
        ..clear()
        ..addAll(staged(7));
      // The next day: only the backfill looks at last night again.
      await sync(serviceAt(DateTime(2026, 12, 8, 12)));

      final record = (await night('2026-12-07'))!;
      expect(record.totalHours, 7.0);
      expect(record.wakeTime, DateTime(2026, 12, 7, 6, 30));
      expect(await segments('2026-12-07'), hasLength(4));
    });

    test('deleting a night removes its stages too', () async {
      health.points
        ..clear()
        ..addAll(staged(5));
      await sync(service);

      await SleepRepository(db, clock).deleteSleepForDate('2026-12-05');

      expect(await night('2026-12-05'), isNull);
      expect(await segments('2026-12-05'), isEmpty);
    });
  });
}
