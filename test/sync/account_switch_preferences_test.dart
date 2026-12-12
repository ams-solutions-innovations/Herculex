import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/preferences/pref_value_codec.dart';
import 'package:herculex/data/sync/preferences/synced_preferences_bridge.dart';
import 'package:herculex/data/sync/preferences/syncing_shared_preferences.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/data/local_account_wiper.dart';
import 'package:herculex/features/profile/data/local_profile_repository.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_sync_backend_service.dart';

/// P4 / problem 1 — the reproduction from the investigation (2026-12-01),
/// now driven through the production [AccountSessionCoordinator]: the real
/// `SyncService`, `SyncingSharedPreferences`, `SyncedPreferencesBridge` and
/// `LocalAccountWiper`, with the production key registry. Only the network
/// is faked.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const userA = 'user-a';
  const userB = 'user-b';
  const profileKey = LocalProfileRepository.prefsKey;
  const profileAData = Profile(
    goal: FitnessGoal.maintenance,
    activityLevel: ActivityLevel.active,
    weightKg: 95,
    heightCm: 168,
    ageYears: 41,
  );
  final profileA = profileAData.encode();

  late AppDatabase db;
  late FakeSyncBackendService backend;
  late SyncService sync;
  late SyncingSharedPreferences prefs;
  late LocalProfileRepository profileRepo;
  late SyncedPreferencesBridge bridge;
  late AccountSessionCoordinator coordinator;
  late List<AccountSessionState> states;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    backend = FakeSyncBackendService();
    prefs = SyncingSharedPreferences(await SharedPreferences.getInstance());
    profileRepo = LocalProfileRepository(prefs);
    sync = SyncService(
      db: db,
      backend: backend,
      wipeLocalUserData: () => LocalAccountWiper(
        database: db,
        preferences: prefs,
        localProfileRepository: profileRepo,
      ).wipe(keepDeviceScoped: true),
    );
    bridge = SyncedPreferencesBridge(
      db: db,
      prefs: prefs,
      isSynced: SyncedPreferenceKeys.isSynced,
      onRemoteChange: (keys) {
        if (keys.contains(profileKey)) profileRepo.reloadFromStorage();
      },
    );
    states = [];
    coordinator = AccountSessionCoordinator(
      sync: sync,
      bridge: bridge,
      hasLocalProfile: () => profileRepo.currentProfile != null,
      onState: states.add,
    );
  });

  tearDown(() async {
    coordinator.dispose();
    profileRepo.dispose();
    bridge.dispose();
    await sync.dispose();
    backend.close();
    await db.close();
  });

  Future<void> settle() async {
    for (var i = 0; i < 3; i++) {
      await pumpEventQueue();
      await bridge.flush();
    }
  }

  /// What `authSessionProvider` emitting a session does in the app. Where the
  /// phone asks about another account's data, the answer is "keep separate".
  Future<void> signIn(String uid) async {
    await coordinator.onSessionChanged(uid);
    if (states.last.phase == AccountPhase.choosingData) {
      await coordinator.discardLocalData();
    }
    for (var i = 0; i < 300; i++) {
      if (states.last.phase == AccountPhase.ready) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(states.last.phase, AccountPhase.ready);
    await settle();
    await sync.pushOnce();
  }

  /// What sign-out does: the session goes null; local data stays.
  Future<void> signOut() => coordinator.onSessionChanged(null);

  Iterable<Map<String, dynamic>> prefRowsPushedFor(String uid) => backend
      .upsertCalls
      .where((c) => c.$1 == 'user_preferences')
      .map((c) => c.$2)
      .where((row) => row['user_id'] == uid);

  /// Account A onboards and syncs its profile; then signs out.
  Future<void> accountAOnboardsThenSignsOut() async {
    await signIn(userA);
    await prefs.setString(profileKey, profileA);
    await prefs.setString('goals_goal_weight_kg', '85');
    await settle();
    await sync.pushOnce();
    expect(
      prefRowsPushedFor(userA).map((r) => r['pref_key']),
      contains(profileKey),
      reason: 'precondition: A\'s profile reached A\'s cloud account',
    );
    await signOut();
    backend.upsertCalls.clear();
  }

  group('account switch: a NEW account B after A signs out', () {
    test("A's synced profile is not uploaded into B's cloud account", () async {
      await accountAOnboardsThenSignsOut();

      await signIn(userB); // B is brand new: no cloud rows at all

      final leaked = prefRowsPushedFor(userB)
          .map(
            (r) =>
                '${r['pref_key']} = '
                '${PrefValueCodec.decode(r['value_json'] as String)}',
          )
          .toList();
      expect(
        leaked,
        isEmpty,
        reason: "B's cloud received A's synced preferences",
      );
    });

    test(
      "A's profile does not remain the local profile once B signs in",
      () async {
        await accountAOnboardsThenSignsOut();

        await signIn(userB);

        // The router's only gate (router.dart:261) is "a local profile
        // exists". If A's is still here, B skips onboarding.
        expect(
          prefs.getString(profileKey),
          isNull,
          reason: "B is shown A's profile and skips onboarding",
        );
      },
    );
  });

  group('account switch: an EXISTING account B', () {
    test(
      "B's cloud profile replaces A's, and A's other keys are gone",
      () async {
        await accountAOnboardsThenSignsOut();
        final profileB = const Profile(
          goal: FitnessGoal.maintenance,
          activityLevel: ActivityLevel.lightlyActive,
          weightKg: 60,
          heightCm: 170,
          ageYears: 29,
        ).encode();
        backend.seedRemoteRow('user_preferences', {
          'id': SyncedPreferencesBridge.syncUuidFor(userB, profileKey),
          'user_id': userB,
          'pref_key': profileKey,
          'value_json': PrefValueCodec.encode(profileB),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
          'deleted_at': null,
        });

        await signIn(userB);

        expect(prefs.getString(profileKey), profileB);
        // B's own profile row is not overwritten...
        expect(
          prefRowsPushedFor(userB).map((r) => r['pref_key']),
          isNot(contains(profileKey)),
        );
        // ...and a synced key B's account has never set is not A's value
        // seeded into B's account (it used to be: the same leak, narrower).
        expect(
          prefRowsPushedFor(userB).map((r) => r['pref_key']),
          isNot(contains('goals_goal_weight_kg')),
        );
        expect(prefs.getString('goals_goal_weight_kg'), isNull);
      },
    );
  });
}
