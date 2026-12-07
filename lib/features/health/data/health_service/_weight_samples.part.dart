part of '../health_service.dart';

/// Every weigh-in, for the bodyweight import (the daily sync keeps only the
/// newest one).
extension HealthWeightReads on HealthService {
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
