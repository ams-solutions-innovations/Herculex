part of '../health_service.dart';

/// How far back the sleep history import looks: HealthKit arrived with iOS 8
/// in September 2014. Health Connect keeps less and simply returns less.
final sleepHistoryFloor = DateTime(2014, 9, 1);

/// The sleep history is read this many days at a time, so no single read
/// returns years of watch stages at once.
const sleepHistoryChunkDays = 90;

/// Earlier nights. The daily sync reads only the night just gone, so without
/// this a night shows up only if the app was opened the next day.
extension HealthSleepNights on HealthService {
  /// Every night in the health store, for trends across all of them. Same
  /// rules as [backfillSleepNights]. Throws when the store fails.
  Future<int> importSleepHistory() =>
      _importSleepNights(from: sleepHistoryFloor);

  /// Fills in the sleep of the [nights] nights before today and returns how
  /// many days it wrote. Days that already have a sleep total keep it: one
  /// entered by hand must not be replaced. Throws when the store fails.
  Future<int> backfillSleepNights({int nights = 30}) {
    final today = _clock.now().dateOnly;
    return _importSleepNights(
      from: today
          .addDays(-nights - 1)
          .add(const Duration(hours: sleepDayCutoffHour)),
    );
  }

  Future<int> _importSleepNights({required DateTime from}) async {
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
        types: HealthService._sleepTypes,
        startTime: start,
        endTime: end.isBefore(today) ? end : today,
      );
      for (final point in chunk) {
        points[point.uuid] = point;
      }
    }

    final todayIso = _formatDateIso(today);
    final byNight = sleepHoursByNight(
      points.values.map((p) => (p.dateFrom, p.dateTo)),
    )..removeWhere((dateIso, hours) => dateIso == todayIso || hours <= 0);
    if (byNight.isEmpty) return 0;

    return _db.transaction(() async {
      final existing =
          await (_db.select(_db.healthSamples)..where(
                (t) =>
                    t.kind.equals('sleep_hours') & t.dateIso.isIn(byNight.keys),
              ))
              .get();
      final have = {for (final s in existing) s.dateIso};
      final missing = {...byNight}
        ..removeWhere((dateIso, _) => have.contains(dateIso));
      for (final MapEntry(key: dateIso, value: hours) in missing.entries) {
        await _db
            .into(_db.healthSamples)
            .insert(
              HealthSamplesCompanion.insert(
                dateIso: dateIso,
                kind: 'sleep_hours',
                value: hours,
              ),
            );
      }
      return missing.length;
    });
  }
}
