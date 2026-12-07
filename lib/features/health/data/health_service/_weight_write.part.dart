part of '../health_service.dart';

/// The source Apple Health and Health Connect record for what Herculex writes:
/// its iOS bundle id and Android application id are both this.
const herculexHealthSourceId = 'com.ams.herculex';

/// Body weight logged in Herculex, mirrored to Apple Health / Health Connect.
extension HealthWeightWrite on HealthService {
  static const _types = [HealthDataType.WEIGHT];

  /// HealthKit answers only a WRITE check (anything that includes reading
  /// gets null); asking, READ_WRITE keeps the weigh-in import's read access.
  static const _check = [HealthDataAccess.WRITE];
  static const _request = [HealthDataAccess.READ_WRITE];

  /// Writes [kg] at [at]. Only for an account that connected Health itself
  /// ([hasOwnGrant]); asks for write access the first time if connecting
  /// predates it. Returns whether it was written; never throws.
  Future<bool> writeWeightToHealth({
    required double kg,
    required DateTime at,
  }) async {
    if (!hasOwnGrant) return false;
    try {
      await _health.configure();
      final allowed =
          await _health.hasPermissions(_types, permissions: _check) == true ||
          await _health.requestAuthorization(_types, permissions: _request);
      if (!allowed) return false;
      return await _health.writeHealthData(
        value: kg,
        type: HealthDataType.WEIGHT,
        startTime: at,
        endTime: at,
      );
    } catch (error) {
      debugPrint('Health weight write failed: $error');
      return false;
    }
  }
}
