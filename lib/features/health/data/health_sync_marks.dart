import 'package:shared_preferences/shared_preferences.dart';

/// What the health sync has already done on this device, so a once-only job
/// stays once-only across launches. Wiping local data clears it with the
/// rest of the preferences, and the job runs again.
class HealthSyncMarks {
  // v2: nights carry bedtime, wake time and stages, so the history is read
  // once more.
  static const _sleepHistoryKey = 'health_sleep_history_imported_v2';
  static const _nightVitalsBackfillKey = 'health_night_vitals_backfilled_v1';

  HealthSyncMarks(SharedPreferences? prefs) : _read = (() => prefs);

  /// Reads preferences only when a mark is checked or set; see
  /// `HealthGrantStore.lazy` for why.
  HealthSyncMarks.lazy(SharedPreferences Function() read) : _read = read;

  /// Remembers nothing: every launch starts as if nothing were done.
  const HealthSyncMarks.none() : _read = null;

  final SharedPreferences? Function()? _read;

  /// Whether every night in the health store has been imported once.
  bool get sleepHistoryImported =>
      _read?.call()?.getBool(_sleepHistoryKey) ?? false;

  Future<void> markSleepHistoryImported() async {
    await _read?.call()?.setBool(_sleepHistoryKey, true);
  }

  /// Whether the vitals of the stored nights have been read once, far back.
  bool get nightVitalsBackfilled =>
      _read?.call()?.getBool(_nightVitalsBackfillKey) ?? false;

  Future<void> markNightVitalsBackfilled() async {
    await _read?.call()?.setBool(_nightVitalsBackfillKey, true);
  }
}
