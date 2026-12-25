import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/preferences/syncing_shared_preferences.dart';
import 'package:herculex/features/auth/data/device_scoped_preferences.dart';
import 'package:herculex/features/auth/data/local_account_wiper.dart';
import 'package:herculex/features/profile/data/local_profile_repository.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

/// The one routine that erases a person from this phone: used when a
/// different account signs in, by Clear All Data and by account deletion.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUp(() async {
    db = await openTestDatabase();
  });

  tearDown(() async {
    try {
      await db.close();
    } on Object {
      // Already closed by the test that needed a failing database.
    }
  });

  /// Everything a previous account can leave in SharedPreferences, plus the
  /// device-scoped keys that must outlive a switch.
  const profileA = Profile(
    goal: FitnessGoal.maintenance,
    activityLevel: ActivityLevel.active,
    weightKg: 95,
    heightCm: 168,
    ageYears: 41,
  );

  final accountKeys = <String, Object>{
    LocalProfileRepository.prefsKey: profileA.encode(),
    'goals_goal_weight_kg': '85',
    'diet_active_plan': '{}',
    'supplements_config_v1': '[]',
    'herculex_labs_v1_reports': '[]',
    'herculex.dream_physique_summary': '{}',
    'herculex.buddies.profiles': '[]',
    'gamification_xp_ledger': '[]',
    'herculex_calendar_ids': '[]',
    'app_color_theme': 'classicBlue',
    'dashboard_layout': 'x',
    'notification_settings': 'x',
    'theme_night_bedtime': 1380,
  };

  const deviceKeys = <String, Object>{
    'herculex.auth_session': '{"uid":"user-b"}',
    'theme_mode': 'dark',
    'theme_auto_night': true,
    'theme_night_zone': 'Europe/Ljubljana',
    'widget_appearance_theme_mode': 'dark',
    'widget_appearance_color_theme': 'classicBlue',
    'widget_appearance_transparency': 80,
    'widget_appearance_shape': 'pill',
  };

  Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  group('what survives a switch', () {
    test('exactly the device-scoped keys, nothing else', () async {
      final prefs = await prefsWith({...accountKeys, ...deviceKeys});
      final wiper = LocalAccountWiper(database: db, preferences: prefs);

      await wiper.wipe(keepDeviceScoped: true);

      expect(prefs.getKeys(), deviceKeys.keys.toSet());
      for (final entry in deviceKeys.entries) {
        expect(prefs.get(entry.key), entry.value, reason: entry.key);
      }
    });

    test('the survivor list is the eight keys the founder approved', () {
      // A new device-level key must be added here on purpose: this test is
      // the review gate for the allowlist.
      expect(
        DeviceScopedPreferenceKeys.exact,
        unorderedEquals(<String>{
          'herculex.auth_session',
          'theme_mode',
          'theme_auto_night',
          'theme_night_zone',
          'widget_appearance_theme_mode',
          'widget_appearance_color_theme',
          'widget_appearance_transparency',
          'widget_appearance_shape',
        }),
      );
      expect(DeviceScopedPreferenceKeys.isDeviceScoped('theme_mode'), isTrue);
      expect(
        DeviceScopedPreferenceKeys.isDeviceScoped(
          LocalProfileRepository.prefsKey,
        ),
        isFalse,
      );
    });

    test('synced keys are never device-scoped', () {
      // A key that follows the account must not survive into the next one.
      for (final key in accountKeys.keys) {
        expect(
          DeviceScopedPreferenceKeys.isDeviceScoped(key),
          isFalse,
          reason: key,
        );
      }
    });
  });

  group('Clear All Data and deletion', () {
    test('keepDeviceScoped: false empties the store completely', () async {
      final prefs = await prefsWith({...accountKeys, ...deviceKeys});
      final wiper = LocalAccountWiper(database: db, preferences: prefs);

      await wiper.wipe(keepDeviceScoped: false);

      expect(prefs.getKeys(), isEmpty);
    });
  });

  group('the profile stream', () {
    test('emits null so the router stops showing the old profile', () async {
      final prefs = await prefsWith({...accountKeys, ...deviceKeys});
      final repo = LocalProfileRepository(prefs);
      addTearDown(repo.dispose);
      final seen = <Object?>[];
      final sub = repo.watch().listen(seen.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(seen.last, isNotNull, reason: 'precondition: A has a profile');

      await LocalAccountWiper(
        database: db,
        preferences: prefs,
        localProfileRepository: repo,
      ).wipe(keepDeviceScoped: true);
      await pumpEventQueue();

      expect(seen.last, isNull);
      expect(repo.currentProfile, isNull);
    });
  });

  group('writing to the cloud', () {
    test('removing keys never reaches the sync hook', () async {
      // A tombstone for a removed key would be pushed into the new account's
      // cloud by the preferences bridge.
      final inner = await prefsWith({...accountKeys, ...deviceKeys});
      final prefs = SyncingSharedPreferences(inner);
      final writes = <String>[];
      prefs.onLocalWrite = (key, _) => writes.add(key);

      await LocalAccountWiper(
        database: db,
        preferences: prefs,
      ).wipe(keepDeviceScoped: true);

      expect(writes, isEmpty);
      expect(prefs.getKeys(), deviceKeys.keys.toSet());
    });
  });

  group('interrupted wipe', () {
    test('preferences are gone before the database is touched', () async {
      // The database holds the owner marker. If the process died between the
      // two steps with the database wiped first, the marker would be gone
      // while the old account's preferences were still on the phone, and the
      // next sign-in would adopt them as "data made before signing in".
      final prefs = await prefsWith({...accountKeys, ...deviceKeys});
      await db.close();
      final wiper = LocalAccountWiper(database: db, preferences: prefs);

      await expectLater(
        wiper.wipe(keepDeviceScoped: true),
        throwsA(anything),
        reason: 'a closed database makes the database step fail',
      );

      expect(prefs.getKeys(), deviceKeys.keys.toSet());
    });
  });

  group('keys written behind the cache', () {
    test('a key another isolate wrote is still wiped', () async {
      // Notification actions and the Wear bridge write preferences natively,
      // after this isolate's cache was loaded. `getKeys()` alone would not
      // see them, and they would survive into the next account.
      final prefs = await prefsWith({'theme_mode': 'dark'});
      SharedPreferences.setMockInitialValues({
        'theme_mode': 'dark',
        LocalProfileRepository.prefsKey: profileA.encode(),
        'pending_fasting_actions': '[]',
      });

      await LocalAccountWiper(
        database: db,
        preferences: prefs,
      ).wipe(keepDeviceScoped: true);

      // What is really in the store, not this isolate's stale cache.
      await prefs.reload();
      expect(prefs.getKeys(), {'theme_mode'});
    });
  });
}
