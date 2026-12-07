part of '../health_service.dart';

/// Every weigh-in, for the bodyweight import (the daily sync keeps only the
/// newest one).
extension HealthWeightReads on HealthService {
  /// Whether the account using the app said yes to health access itself.
  /// [checkHasPermissions] asks the phone, and Health Connect's answer outlives
  /// an account switch; this is forgotten on one.
  bool get hasOwnGrant => _grants.granted;

  Future<void> rememberGrant() => _grants.remember(true);

  Future<HealthRead<List<HealthWeightSample>>> readWeightSamples({
    int days = 7,
  }) async {
    final now = _clock.now();
    const types = [HealthDataType.WEIGHT];
    try {
      await _health.configure();
      final data = await _health.getHealthDataFromTypes(
        types: types,
        startTime: now.addDays(-days),
        endTime: now.add(const Duration(minutes: 15)),
      );
      final samples = [
        for (final point in data)
          // Herculex's own weigh-ins are already in its log. HealthKit names
          // the writing app in the source id, Health Connect in the name.
          if (point.sourceId != herculexHealthSourceId &&
              point.sourceName != herculexHealthSourceId)
            if (_numericValue(point) case final kg?)
              HealthWeightSample(at: point.dateFrom, kg: kg),
      ];
      if (samples.isEmpty) {
        return HealthRead<List<HealthWeightSample>>.empty(
          readAt: now,
          dataTypes: _typeNames(types),
        );
      }
      return HealthRead<List<HealthWeightSample>>.available(
        value: samples,
        readAt: now,
        dataTypes: _typeNames(types),
      );
    } catch (error) {
      return _failedRead<List<HealthWeightSample>>(error, types, now);
    }
  }
}
