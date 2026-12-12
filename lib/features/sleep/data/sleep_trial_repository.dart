import 'dart:convert';

import 'package:herculex/features/sleep/domain/intelligence/sleep_trial.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The one "try it for 10 nights" trial, kept on this phone. The key is not in
/// `SyncedPreferenceKeys`, so a trial never follows the account: it belongs to
/// the nights this phone's owner is living through.
class SleepTrialRepository {
  const SleepTrialRepository(this._prefs);

  static const prefsKey = 'sleep_trial_v1';

  final SharedPreferences _prefs;

  /// The stored trial, or null when there is none or it cannot be read.
  SleepTrial? current() {
    final raw = _prefs.get(prefsKey);
    if (raw is! String) return null;
    try {
      return SleepTrial.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  Future<void> save(SleepTrial trial) =>
      _prefs.setString(prefsKey, jsonEncode(trial.toJson()));

  Future<void> clear() => _prefs.remove(prefsKey);
}
