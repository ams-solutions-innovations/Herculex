import 'package:shared_preferences/shared_preferences.dart';

/// Which parts of the Profile screen are open. Device-local layout state, not
/// profile data: it never syncs and is not part of the profile record.
class ProfileLayoutPrefs {
  static const bodyStatsOpenKey = 'herculex.profile.body_stats_open';
  static const bodyStatsMoreKey = 'herculex.profile.body_stats_more';

  final SharedPreferences _prefs;
  const ProfileLayoutPrefs(this._prefs);

  /// The Body Stats section itself. Open by default: it holds the fields the
  /// plan is built from, so a fresh install shows them.
  bool get bodyStatsOpen => _prefs.getBool(bodyStatsOpenKey) ?? true;

  /// "Show more" inside Body Stats (inseam, arm span, torso, waist).
  bool get bodyStatsShowMore => _prefs.getBool(bodyStatsMoreKey) ?? false;

  Future<void> setBodyStatsOpen(bool value) =>
      _prefs.setBool(bodyStatsOpenKey, value);

  Future<void> setBodyStatsShowMore(bool value) =>
      _prefs.setBool(bodyStatsMoreKey, value);
}
