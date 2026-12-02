import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, on this device, that the user granted health access.
///
/// HealthKit never reveals whether read access was granted (Apple's privacy
/// rule: `hasPermissions` answers null), so on an iPhone the grant the user
/// gave in the permission sheet is the only signal there is. Without this
/// the app forgot it on every launch and showed Apple Health as "Not
/// connected" with auto-sync off.
class HealthGrantStore {
  static const _key = 'health_access_granted_v1';

  /// Null only where no preferences exist (tests that don't care): then
  /// nothing is remembered.
  final SharedPreferences? _prefs;

  const HealthGrantStore(this._prefs);

  bool get granted => _prefs?.getBool(_key) ?? false;

  Future<void> remember(bool granted) async {
    await _prefs?.setBool(_key, granted);
  }
}
