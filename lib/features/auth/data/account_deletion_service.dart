import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/auth/data/auth_repository.dart';
import 'package:herculex/features/auth/data/local_account_wiper.dart';
import 'package:herculex/features/profile/data/local_profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Delete my account" and "Clear All Data", start to finish.
///
/// Three stores hold the user: the Supabase project (the account row and, by
/// cascade, every synced table), the local Drift database (+ photo files), and
/// `SharedPreferences` — which is where the profile, unit preferences,
/// dashboard layout, meal slots and supplement checklist live.
///
/// For account deletion, the remote delete goes first because it is the only
/// step that can fail in a way the user must hear about; if it does, the
/// device is left untouched and they can retry.
class AccountDeletionService {
  AccountDeletionService({
    required AuthRepository authRepository,
    required AppDatabase database,
    required SharedPreferences preferences,
    LocalProfileRepository? localProfileRepository,
    void Function()? restartScope,
  }) : _authRepository = authRepository,
       _database = database,
       _preferences = preferences,
       _localProfileRepository = localProfileRepository,
       _restartScope = restartScope;

  final AuthRepository _authRepository;
  final AppDatabase _database;
  final SharedPreferences _preferences;
  final LocalProfileRepository? _localProfileRepository;

  /// Rebuilds the app's provider scope once the stores are wiped. The wipe also
  /// erases the owner marker, so the next sign-in is "adopted" rather than
  /// "switched", and nothing else would reset the providers that still hold
  /// the previous account's preferences in memory (and would save them back
  /// the first time the next person edits one field).
  final void Function()? _restartScope;

  /// Throws if the backend refuses the deletion, leaving local data intact.
  Future<void> deleteAccountAndWipeDevice() async {
    // Point of no return. Also signs out, which stops `SyncService` — so
    // nothing tries to push the deletes made below into an account that no
    // longer exists.
    await _authRepository.deleteAccount();
    await _wipeLocalStores();
  }

  /// Wipes every local user store (SQLite tables, photos, home-screen widgets,
  /// and `SharedPreferences`) while leaving any cloud account untouched.
  ///
  /// If a cloud session is currently active, signs out locally first so
  /// `SyncService` stops before the local tables are cleared (preventing both
  /// race pushes and background pulls repopulating the wiped device).
  Future<void> clearAllLocalDataOnly() async {
    if (_authRepository.currentSession != null) {
      await _authRepository.signOut();
    }
    await _wipeLocalStores();
  }

  /// Signed out by the time this runs, so there is no session cache to keep:
  /// everything goes, device-scoped keys included.
  Future<void> _wipeLocalStores() async {
    await LocalAccountWiper(
      database: _database,
      preferences: _preferences,
      localProfileRepository: _localProfileRepository,
    ).wipe(keepDeviceScoped: false);
    _restartScope?.call();
  }
}
