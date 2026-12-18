import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the day the Sleep ring last drew the night, so it draws on the
/// first open of each day and the screen opens instantly after that.
///
/// The key is on this device only: it is not in `SyncedPreferenceKeys`.
class SleepIntroStore {
  SleepIntroStore(this._prefs);

  static const key = 'sleep_ring_drawn_v1';

  final SharedPreferences _prefs;

  /// True until the ring has drawn on [dayIso].
  bool shouldPlayOn(String dayIso) => _prefs.getString(key) != dayIso;

  Future<void> markPlayed(String dayIso) => _prefs.setString(key, dayIso);
}
