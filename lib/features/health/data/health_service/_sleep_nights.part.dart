part of '../health_service.dart';

/// Earlier nights. The daily sync reads only the night just gone, so without
/// this a night shows up only if the app was opened the next day.
extension HealthSleepNights on HealthService {
  /// Fills in the sleep of the [nights] nights before today and returns how
  /// many days it wrote. Days that already have a sleep total keep it: one
  /// entered by hand must not be replaced. Throws when the store fails.
  Future<int> backfillSleepNights({int nights = 30}) async {
    final today = _clock.now().dateOnly;
    await _health.configure();
    final points = await _health.getHealthDataFromTypes(
      types: HealthService._sleepTypes,
      startTime: today
          .addDays(-nights - 1)
          .add(const Duration(hours: sleepDayCutoffHour)),
      endTime: today,
    );
    final todayIso = _formatDateIso(today);
    final byNight = sleepHoursByNight(points.map((p) => (p.dateFrom, p.dateTo)))
      ..removeWhere((dateIso, hours) => dateIso == todayIso || hours <= 0);
    if (byNight.isEmpty) return 0;

    return _db.transaction(() async {
      final existing =
          await (_db.select(_db.healthSamples)..where(
                (t) =>
                    t.kind.equals('sleep_hours') & t.dateIso.isIn(byNight.keys),
              ))
              .get();
      final missing = {
        ...byNight,
      }..removeWhere((dateIso, _) => existing.any((s) => s.dateIso == dateIso));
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
