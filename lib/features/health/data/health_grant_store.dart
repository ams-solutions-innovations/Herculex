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

  HealthGrantStore(SharedPreferences? prefs) : _read = (() => prefs);

  /// Reads preferences only when the grant is checked or changed. Building a
  /// HealthService (which the workout repository does, through the energy
  /// service) must not require preferences: much of the app and its tests
  /// construct one without ever touching health permissions.
  HealthGrantStore.lazy(SharedPreferences Function() read) : _read = read;

  /// Remembers nothing.
  const HealthGrantStore.none() : _read = null;

  final SharedPreferences? Function()? _read;

  bool get granted => _read?.call()?.getBool(_key) ?? false;

  Future<void> remember(bool granted) async {
    await _read?.call()?.setBool(_key, granted);
  }
}
