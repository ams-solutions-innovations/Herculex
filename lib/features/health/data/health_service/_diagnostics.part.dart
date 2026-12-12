part of '../health_service.dart';

/// What the phone's health store really answers, sample by sample, for the
/// rule check screen.
extension HealthDiagnostics on HealthService {
  /// Every resting heart rate sample of the last [hours], with its source.
  Future<List<String>> describeRestingHeartRate({int hours = 48}) async {
    final now = _clock.now();
    try {
      await _health.configure();
      final samples = await _health.getHealthDataFromTypes(
        types: const [HealthDataType.RESTING_HEART_RATE],
        startTime: now.subtract(Duration(hours: hours)),
        endTime: now,
      );
      final vitals = await hasNightVitalsAccess();
      return [
        'Night vitals access: ${vitals ? 'yes' : 'no'}',
        '${samples.length} resting heart rate samples in the last $hours h',
        for (final s in samples)
          '${s.dateFrom} to ${s.dateTo}: '
              '${_numericValue(s)?.round() ?? '?'} bpm (${s.sourceName})',
      ];
    } catch (error) {
      return ['Resting heart rate read failed: $error'];
    }
  }
}
