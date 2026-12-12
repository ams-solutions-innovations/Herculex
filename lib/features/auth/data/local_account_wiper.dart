import 'package:drift/drift.dart' show GeneratedDatabase;
import 'package:herculex/data/local/local_data_wipe.dart';
import 'package:herculex/data/local/local_wipe_generation.dart';
import 'package:herculex/data/sync/preferences/syncing_shared_preferences.dart';
import 'package:herculex/features/auth/data/device_scoped_preferences.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_reconnect_prompt.dart';
import 'package:herculex/features/profile/data/local_profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Erases the person from this phone: SQLite tables, photo files, home-screen
/// widgets and SharedPreferences.
///
/// One routine for the three places that need it, so they cannot drift apart:
/// a different account signing in, Clear All Data, and account deletion.
///
/// Order matters. Preferences go **first**: the database holds the owner
/// marker (`sync_cursors`), and a process killed between the two steps with
/// the database wiped first would leave no owner and the old account's
/// preferences behind, which the next sign-in adopts as "data made before
/// signing in". With preferences first, the worst interruption leaves the old
/// owner marker, so the next sign-in simply wipes again.
class LocalAccountWiper {
  LocalAccountWiper({
    required GeneratedDatabase database,
    required SharedPreferences preferences,
    LocalProfileRepository? localProfileRepository,
  }) : _database = database,
       _preferences = preferences,
       _localProfileRepository = localProfileRepository;

  final GeneratedDatabase _database;
  final SharedPreferences _preferences;
  final LocalProfileRepository? _localProfileRepository;

  /// [keepDeviceScoped] is true for an account switch, which must leave the
  /// session cache and the device's look alone (see
  /// [DeviceScopedPreferenceKeys]). Clear All Data and deletion pass false:
  /// they sign out first and leave nothing behind.
  Future<void> wipe({required bool keepDeviceScoped}) async {
    // Before the preferences, not only before the tables: a background
    // import finishing in between must not set its once-only marks in the
    // next account's preferences (see LocalWipeGeneration).
    LocalWipeGeneration.advance();
    // The health permission stays with the phone, but the wipe forgets it was
    // given: the incoming account is asked to reconnect.
    final reconnectHealth =
        keepDeviceScoped &&
        ((_preferences.getBool(HealthGrantStore.syncKey) ?? false) ||
            (_preferences.getBool(HealthReconnectPrompt.key) ?? false));
    await _wipePreferences(keepDeviceScoped: keepDeviceScoped);
    if (reconnectHealth) {
      await _preferences.setBool(HealthReconnectPrompt.key, true);
    }

    // Tells the router, through the profile stream, that there is no profile
    // any more. Done before the database so nothing can still read A's.
    await _localProfileRepository?.clear();

    await wipeAllLocalUserData(_database);
  }

  Future<void> _wipePreferences({required bool keepDeviceScoped}) async {
    final prefs = _preferences;
    if (!keepDeviceScoped) {
      // `clear()` rather than a key list on purpose: an allowlist would
      // silently miss whatever preference the next feature adds, and
      // everything in here is either the user's own data or a setting that
      // should not outlive them.
      await prefs.clear();
      return;
    }
    // Keys written natively or by another isolate (notification actions, the
    // watch bridge) after this cache was loaded are not in `getKeys()` yet.
    await prefs.reload();
    bool keep(String key) => DeviceScopedPreferenceKeys.isDeviceScoped(key);
    if (prefs is SyncingSharedPreferences) {
      // Removes without the write hook: a removal reported to the preferences
      // bridge would become a tombstone pushed into the new account.
      await prefs.removeLocalWhere((key) => !keep(key));
      return;
    }
    for (final key in prefs.getKeys().toList()) {
      if (!keep(key)) await prefs.remove(key);
    }
  }
}
