part of '../health_service.dart';

/// How far back the sleep history import looks: HealthKit arrived with iOS 8
/// in September 2014. Health Connect keeps less and simply returns less.
final sleepHistoryFloor = DateTime(2014, 9, 1);

/// The sleep history is read this many days at a time, so no single read
/// returns years of watch stages at once.
const sleepHistoryChunkDays = 90;

/// Sleep stages that count as asleep. SLEEP_LIGHT is Apple's "Core" sleep,
/// the bulk of a watch's night; awake and in-bed time are not sleep.
const _asleepTypes = [
  HealthDataType.SLEEP_SESSION,
  HealthDataType.SLEEP_ASLEEP,
  HealthDataType.SLEEP_LIGHT,
  HealthDataType.SLEEP_DEEP,
  HealthDataType.SLEEP_REM,
];

/// What a night is read from. Awake time shapes the stages, not the total.
/// It shares the sleep permission, so nothing new is asked for.
const _sleepReadTypes = [..._asleepTypes, HealthDataType.SLEEP_AWAKE];

/// A total this much larger than the stored one is a night that was first
/// read before it was over.
const _grownNightHours = 0.05;

Map<String, double> _hoursByNight(Iterable<HealthDataPoint> points) =>
    sleepHoursByNight([
      for (final p in points)
        if (p.type != HealthDataType.SLEEP_AWAKE) (p.dateFrom, p.dateTo),
    ]);

SleepSample _sleepSample(HealthDataPoint p) => (
  from: p.dateFrom,
  to: p.dateTo,
  stage: switch (p.type) {
    HealthDataType.SLEEP_DEEP => SleepStage.deep,
    HealthDataType.SLEEP_REM => SleepStage.rem,
    HealthDataType.SLEEP_LIGHT => SleepStage.light,
    HealthDataType.SLEEP_AWAKE => SleepStage.awake,
    _ => null,
  },
  // iOS tells devices apart by id, Health Connect apps by name.
  source: '${p.sourceId}|${p.sourceName}',
);

/// Entered by the user. Entries made before [SleepKinds.manual] existed have
/// stages but, unlike anything imported, no times.
bool _isHandEntered(Map<String, double> night) =>
    night.containsKey(SleepKinds.manual) ||
    (!night.containsKey(SleepKinds.bedtime) &&
        SleepKinds.stages.any(night.containsKey));

/// Nights read from the health store: today's, and the earlier ones the daily
/// sync would otherwise miss unless the app was opened the next day.
extension HealthSleepNights on HealthService {
  /// Every night in the health store, for trends across all of them. Same
  /// rules as [backfillSleepNights]. Throws when the store fails.
  Future<int> importSleepHistory() =>
      _importSleepNights(from: sleepHistoryFloor);

  /// Fills in the [nights] nights before today and returns how many days it
  /// wrote. A total already stored is kept unless Health's has grown, bedtime,
  /// wake time and stages are added where missing, and a night entered by
  /// hand is not touched. Throws when the store fails.
  Future<int> backfillSleepNights({int nights = 30}) {
    final today = _clock.now().dateOnly;
    return _importSleepNights(
      from: today
          .addDays(-nights - 1)
          .add(const Duration(hours: sleepDayCutoffHour)),
    );
  }

  /// Throws [LocalDataWipedException], writing nothing, when the local data
  /// is wiped while it reads.
  Future<int> _importSleepNights({required DateTime from}) async {
    final generation = LocalWipeGeneration.current;
    final today = _clock.now().dateOnly;
    await _health.configure();
    // A night that crosses a read boundary comes back from both reads.
    final points = <String, HealthDataPoint>{};
    for (
      var start = from;
      start.isBefore(today);
      start = start.addDays(sleepHistoryChunkDays)
    ) {
      final end = start.addDays(sleepHistoryChunkDays);
      final chunk = await _health.getHealthDataFromTypes(
        types: _sleepReadTypes,
        startTime: start,
        endTime: end.isBefore(today) ? end : today,
      );
      for (final point in chunk) {
        points[point.uuid] = point;
      }
    }

    final todayIso = _formatDateIso(today);
    final byNight = _hoursByNight(points.values)
      ..removeWhere((dateIso, hours) => dateIso == todayIso || hours <= 0);
    if (byNight.isEmpty) return 0;
    final details = sleepNightDetails(points.values.map(_sleepSample));

    return _db.transaction(() async {
      LocalWipeGeneration.ensureUnchangedSince(generation);
      final stored = await _storedNights();
      var written = 0;
      for (final MapEntry(key: dateIso, value: hours) in byNight.entries) {
        final night = stored[dateIso] ?? const <String, double>{};
        if (_isHandEntered(night)) continue;
        final total = night[SleepKinds.hours];
        final detail = details[dateIso];
        final timed = night.containsKey(SleepKinds.bedtime);
        final grown =
            timed && total != null && hours > total + _grownNightHours;
        if (total == null || grown) {
          await _deleteMetric(dateIso, SleepKinds.hours);
          await _insertSample(dateIso, SleepKinds.hours, hours);
        } else if (timed || detail == null) {
          continue;
        }
        if (detail != null) await _writeNightDetail(dateIso, detail);
        written++;
      }
      return written;
    });
  }

  /// Today's hours, and the times and stages that go with them.
  Future<({HealthRead<double> hours, SleepNightDetail? detail})> _readTonight(
    DateTime midnight,
    DateTime endTime,
  ) async {
    try {
      final data = await _health.getHealthDataFromTypes(
        types: _sleepReadTypes,
        startTime: midnight.subtract(const Duration(hours: 14)),
        endTime: endTime,
      );
      final todayIso = _formatDateIso(midnight);
      final hours = _hoursByNight(data)[todayIso];
      if (hours == null || hours <= 0) {
        return (
          hours: HealthRead<double>.empty(
            readAt: endTime,
            dataTypes: _typeNames(_sleepReadTypes),
          ),
          detail: null,
        );
      }
      return (
        hours: HealthRead<double>.available(
          value: hours,
          readAt: endTime,
          dataTypes: _typeNames(_sleepReadTypes),
        ),
        detail: sleepNightDetails(data.map(_sleepSample))[todayIso],
      );
    } catch (error) {
      return (
        hours: _failedRead<double>(error, _sleepReadTypes, endTime),
        detail: null,
      );
    }
  }

  /// Today's night follows the health store, unless it was entered by hand.
  Future<void> _persistTonight(
    String todayIso,
    HealthRead<double> hours,
    SleepNightDetail? detail,
  ) async {
    final night = (await _storedNights(todayIso))[todayIso];
    if (night != null && _isHandEntered(night)) return;
    await _applyMetricRead(todayIso, SleepKinds.hours, hours);
    if (hours.status == HealthReadStatus.empty) {
      await _clearNightDetail(todayIso);
    } else if (detail != null) {
      await _writeNightDetail(todayIso, detail);
    }
  }

  /// Stored sleep samples as `dateIso → kind → value`, for one day or all.
  Future<Map<String, Map<String, double>>> _storedNights([
    String? dateIso,
  ]) async {
    final query = _db.select(_db.healthSamples)
      ..where((t) => t.kind.isIn(SleepKinds.all));
    if (dateIso != null) query.where((t) => t.dateIso.equals(dateIso));
    final nights = <String, Map<String, double>>{};
    for (final s in await query.get()) {
      (nights[s.dateIso] ??= {})[s.kind] = s.value;
    }
    return nights;
  }

  Future<void> _insertSample(String dateIso, String kind, double value) => _db
      .into(_db.healthSamples)
      .insert(
        HealthSamplesCompanion.insert(
          dateIso: dateIso,
          kind: kind,
          value: value,
        ),
      );

  Future<void> _clearNightDetail(String dateIso) async {
    await (_db.delete(_db.healthSamples)..where(
          (t) => t.dateIso.equals(dateIso) & t.kind.isIn(SleepKinds.detail),
        ))
        .go();
    await (_db.delete(
      _db.sleepSegments,
    )..where((t) => t.dateIso.equals(dateIso))).go();
  }

  Future<void> _writeNightDetail(
    String dateIso,
    SleepNightDetail detail,
  ) async {
    await _clearNightDetail(dateIso);
    final values = {
      SleepKinds.bedtime: detail.bedtime.millisecondsSinceEpoch.toDouble(),
      SleepKinds.wakeTime: detail.wakeTime.millisecondsSinceEpoch.toDouble(),
      SleepKinds.deep: ?detail.hoursOf(SleepStage.deep),
      SleepKinds.rem: ?detail.hoursOf(SleepStage.rem),
      SleepKinds.light: ?detail.hoursOf(SleepStage.light),
      SleepKinds.awake: ?detail.hoursOf(SleepStage.awake),
    };
    await _db.batch((batch) {
      batch.insertAll(_db.healthSamples, [
        for (final MapEntry(key: kind, :value) in values.entries)
          HealthSamplesCompanion.insert(
            dateIso: dateIso,
            kind: kind,
            value: value,
          ),
      ]);
      batch.insertAll(_db.sleepSegments, [
        for (final s in detail.segments)
          SleepSegmentsCompanion.insert(
            dateIso: dateIso,
            stage: s.stage.name,
            startAt: s.from,
            endAt: s.to,
          ),
      ]);
    });
  }
}
