// Data layer repository for sleep queries, telemetry streams, and manual logging.

import 'package:drift/drift.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/data/night_biometrics_store.dart';
import 'package:herculex/features/sleep/data/sleep_tags_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_kinds.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// Repository coordinating local database queries for sleep metrics stored in [HealthSamples].
class SleepRepository {
  final AppDatabase _db;
  final Clock _clock;
  final NightBiometricsStore _vitals;
  final SleepTagsRepository? _tags;

  SleepRepository(
    this._db,
    this._clock, {
    NightBiometricsStore? vitals,
    SleepTagsRepository? tags,
  }) : _vitals = vitals ?? NightBiometricsStore(_db),
       _tags = tags;

  /// Retrieves a [SleepRecord] for a specific calendar day in `YYYY-MM-DD` format.
  ///
  /// Returns null if no sleep data has been recorded for that date.
  Future<SleepRecord?> getSleepForDate(String dateIso) async {
    final samples = await (_db.select(
      _db.healthSamples,
    )..where((t) => t.dateIso.equals(dateIso))).get();
    return _buildRecordFromSamples(dateIso, samples);
  }

  /// Watches the current calendar day's sleep record as a live stream.
  Stream<SleepRecord?> watchTodaySleep() {
    final todayIso = _formatDateIso(_clock.now());
    return watchSleepForDate(todayIso);
  }

  /// Watches any specified calendar day's sleep record.
  Stream<SleepRecord?> watchSleepForDate(String dateIso) {
    return (_db.select(_db.healthSamples)
          ..where((t) => t.dateIso.equals(dateIso)))
        .watch()
        .map((samples) => _buildRecordFromSamples(dateIso, samples));
  }

  /// The night's recorded stages in time order, live. Empty when no source
  /// recorded any, or the night was entered by hand.
  Stream<List<SleepSegment>> watchSegments(String dateIso) {
    final stages = SleepStage.values.asNameMap();
    return (_db.select(_db.sleepSegments)
          ..where((t) => t.dateIso.equals(dateIso))
          ..orderBy([(t) => OrderingTerm.asc(t.startAt)]))
        .watch()
        .map(
          (rows) => [
            for (final r in rows)
              if (stages[r.stage] case final stage?)
                (stage: stage, from: r.startAt, to: r.endAt),
          ],
        );
  }

  /// The recorded stages of the newest [nights] nights, newest night first,
  /// each in time order. A night with no recorded stages is left out.
  Future<List<List<SleepSegment>>> recentNightSegments(int nights) async {
    final stages = SleepStage.values.asNameMap();
    final cutoffIso = _formatDateIso(_clock.now().addDays(-nights));
    final rows =
        await (_db.select(_db.sleepSegments)
              ..where((t) => t.dateIso.isBiggerOrEqualValue(cutoffIso))
              ..orderBy([(t) => OrderingTerm.asc(t.startAt)]))
            .get();
    final byNight = <String, List<SleepSegment>>{};
    for (final r in rows) {
      final stage = stages[r.stage];
      if (stage == null) continue;
      (byNight[r.dateIso] ??= []).add((
        stage: stage,
        from: r.startAt,
        to: r.endAt,
      ));
    }
    final newestFirst = byNight.keys.toList()..sort((a, b) => b.compareTo(a));
    return [for (final k in newestFirst.take(nights)) byNight[k]!];
  }

  /// Retrieves a list of historical [SleepRecord] entries spanning the past [days] days.
  ///
  /// Sorted in descending order (most recent day first).
  Future<List<SleepRecord>> getSleepHistory(int days) async =>
      _recordsFrom(await _historyQuery(days).get());

  /// [getSleepHistory], again every time a night is written.
  Stream<List<SleepRecord>> watchSleepHistory(int days) =>
      _historyQuery(days).watch().map(_recordsFrom);

  /// The day's step count, by `dateIso`, for every day on or after [fromIso]
  /// that has one.
  Future<Map<String, double>> stepsByDate(String fromIso) async {
    final rows =
        await (_db.select(_db.healthSamples)..where(
              (t) =>
                  t.kind.equals('steps') &
                  t.dateIso.isBiggerOrEqualValue(fromIso),
            ))
            .get();
    return {for (final r in rows) r.dateIso: r.value};
  }

  /// Every health sample, again on every write.
  Stream<List<HealthSampleData>> watchSamples() =>
      _db.select(_db.healthSamples).watch();

  SimpleSelectStatement<$HealthSamplesTable, HealthSampleData> _historyQuery(
    int days,
  ) {
    final cutoffIso = _formatDateIso(_clock.now().addDays(-days));
    return _db.select(_db.healthSamples)
      ..where((t) => t.dateIso.isBiggerOrEqualValue(cutoffIso));
  }

  List<SleepRecord> _recordsFrom(List<HealthSampleData> samples) {
    final byDate = <String, List<HealthSampleData>>{};
    for (final s in samples) {
      byDate.putIfAbsent(s.dateIso, () => []).add(s);
    }

    final records = <SleepRecord>[];
    for (final entry in byDate.entries) {
      final record = _buildRecordFromSamples(entry.key, entry.value);
      if (record != null) {
        records.add(record);
      }
    }

    records.sort((a, b) => b.dateIso.compareTo(a.dateIso));
    return records;
  }

  /// Persists a manual or synchronized sleep session for [dateIso].
  ///
  /// Atomically updates or inserts matching rows in [HealthSamples].
  Future<void> saveManualSleep({
    required String dateIso,
    required double totalHours,
    DateTime? bedtime,
    DateTime? wakeTime,
    double? deepHours,
    double? remHours,
    double? lightHours,
    double? awakeHours,
    double? restingHr,
  }) async {
    await _db.transaction(() async {
      await _upsertSample(dateIso, SleepKinds.hours, totalHours);
      // So the health sync leaves the night alone, and no recorded stages
      // contradict what the user says it was.
      await _upsertSample(dateIso, SleepKinds.manual, 1);
      await _deleteSegments(dateIso);

      if (deepHours != null) {
        await _upsertSample(dateIso, 'sleep_deep', deepHours);
      }
      if (remHours != null) {
        await _upsertSample(dateIso, 'sleep_rem', remHours);
      }
      if (lightHours != null) {
        await _upsertSample(dateIso, 'sleep_light', lightHours);
      }
      if (awakeHours != null) {
        await _upsertSample(dateIso, 'sleep_awake', awakeHours);
      }
      if (restingHr != null) {
        await _upsertSample(dateIso, 'resting_hr', restingHr);
      }
      if (bedtime != null) {
        await _upsertSample(
          dateIso,
          'sleep_bedtime_epoch_ms',
          bedtime.millisecondsSinceEpoch.toDouble(),
        );
      }
      if (wakeTime != null) {
        await _upsertSample(
          dateIso,
          'sleep_waketime_epoch_ms',
          wakeTime.millisecondsSinceEpoch.toDouble(),
        );
      }
    });
  }

  /// Deletes everything kept about the night of [dateIso]: its sleep samples
  /// and stages, its vitals and its evening tags.
  Future<void> deleteSleepForDate(String dateIso) async {
    await _db.transaction(() async {
      // Remove health-derived explanations, not just the source samples.
      final start = DateTime.parse(dateIso);
      final affected =
          await (_db.select(_db.workoutSessions)..where(
                (s) =>
                    s.startedAt.isBiggerOrEqualValue(start) &
                    s.startedAt.isSmallerThanValue(
                      // Later reports may also have used this night's value
                      // in their preceding 28-day sleep baseline.
                      DateTime(start.year, start.month, start.day + 29),
                    ),
              ))
              .get();
      await (_db.delete(
        _db.workoutReports,
      )..where((r) => r.sessionId.isIn(affected.map((s) => s.id)))).go();
      await (_db.delete(_db.healthSamples)..where(
            (t) => t.dateIso.equals(dateIso) & t.kind.isIn(SleepKinds.all),
          ))
          .go();
      await _deleteSegments(dateIso);
      await _vitals.deleteFor(dateIso);
    });
    // Tags live in preferences, which a rollback cannot bring back, so they go
    // only once the night is really gone.
    await _tags?.deleteFor(dateIso);
  }

  Future<void> _deleteSegments(String dateIso) => (_db.delete(
    _db.sleepSegments,
  )..where((t) => t.dateIso.equals(dateIso))).go();

  Future<void> _upsertSample(String dateIso, String kind, double value) async {
    await (_db.delete(
      _db.healthSamples,
    )..where((t) => t.dateIso.equals(dateIso) & t.kind.equals(kind))).go();

    await _db
        .into(_db.healthSamples)
        .insert(
          HealthSamplesCompanion.insert(
            dateIso: dateIso,
            kind: kind,
            value: value,
          ),
        );
  }

  SleepRecord? _buildRecordFromSamples(
    String dateIso,
    List<HealthSampleData> samples,
  ) {
    if (samples.isEmpty) {
      return null;
    }

    double? totalHours;
    double? deepHours;
    double? remHours;
    double? lightHours;
    double? awakeHours;
    double? restingHr;
    DateTime? bedtime;
    DateTime? wakeTime;
    var isManual = false;

    for (final s in samples) {
      switch (s.kind) {
        case SleepKinds.manual:
          isManual = true;
          break;
        case 'sleep_hours':
          totalHours = s.value;
          break;
        case 'sleep_deep':
          deepHours = s.value;
          break;
        case 'sleep_rem':
          remHours = s.value;
          break;
        case 'sleep_light':
          lightHours = s.value;
          break;
        case 'sleep_awake':
          awakeHours = s.value;
          break;
        case 'resting_hr':
          restingHr = s.value;
          break;
        case 'sleep_bedtime_epoch_ms':
          bedtime = DateTime.fromMillisecondsSinceEpoch(s.value.round());
          break;
        case 'sleep_waketime_epoch_ms':
          wakeTime = DateTime.fromMillisecondsSinceEpoch(s.value.round());
          break;
      }
    }

    // If sleep_hours is not explicitly present, attempt sum of stages
    if (totalHours == null) {
      final stageSum =
          (deepHours ?? 0.0) + (remHours ?? 0.0) + (lightHours ?? 0.0);
      if (stageSum > 0.0) {
        totalHours = stageSum;
      }
    }

    if (totalHours == null || totalHours <= 0.0) {
      return null;
    }

    return SleepRecord.fromSamples(
      dateIso: dateIso,
      totalHours: totalHours,
      bedtime: bedtime,
      wakeTime: wakeTime,
      deepHours: deepHours,
      remHours: remHours,
      lightHours: lightHours,
      awakeHours: awakeHours,
      restingHr: restingHr,
      isManual: isManual,
    );
  }

  static String _formatDateIso(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
