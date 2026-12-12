import 'package:drift/drift.dart' show Value;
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
import 'package:herculex/features/auth/data/local_reference_rewriter.dart';
import 'package:herculex/features/profile/data/local_profile_repository.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sync/fake_sync_backend_service.dart';

/// What happens when the phone holds data that is not the signing-in
/// account's: nothing until the person says, then exactly what they said.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const userA = 'user-a';
  const userB = 'user-b';
  const profileKey = LocalProfileRepository.prefsKey;
  const profileA = Profile(
    goal: FitnessGoal.maintenance,
    activityLevel: ActivityLevel.active,
    weightKg: 95,
    heightCm: 168,
    ageYears: 41,
  );
  const profileB = Profile(
    goal: FitnessGoal.maintenance,
    activityLevel: ActivityLevel.lightlyActive,
    weightKg: 60,
    heightCm: 170,
    ageYears: 29,
  );
  const day = '2026-12-10';

  late AppDatabase db;
  late FakeSyncBackendService backend;
  late SyncingSharedPreferences prefs;
  late LocalProfileRepository profileRepo;
  late SyncedPreferencesBridge bridge;
  late SyncService sync;
  late AccountSessionCoordinator coordinator;
  late List<AccountSessionState> states;
  late int restarts;
  late int wipes;
  var failMove = false;

  AccountSessionCoordinator newCoordinator({
    bool withRestart = false,
    bool asks = true,
  }) => AccountSessionCoordinator(
    sync: sync,
    bridge: bridge,
    hasLocalProfile: () => profileRepo.currentProfile != null,
    onState: states.add,
    firstPullTimeout: const Duration(milliseconds: 150),
    restartScope: withRestart ? () => restarts++ : null,
    asksAboutLocalData: asks,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    backend = FakeSyncBackendService();
    prefs = SyncingSharedPreferences(await SharedPreferences.getInstance());
    profileRepo = LocalProfileRepository(prefs);
    states = [];
    restarts = 0;
    wipes = 0;
    failMove = false;
    bridge = SyncedPreferencesBridge(
      db: db,
      prefs: prefs,
      isSynced: SyncedPreferenceKeys.isSynced,
      onRemoteChange: (keys) {
        if (keys.contains(profileKey)) profileRepo.reloadFromStorage();
      },
    );
    final rewriter = LocalReferenceRewriter(
      preferences: prefs,
      documentsDirectory: () async => null,
    );
    sync = SyncService(
      db: db,
      backend: backend,
      wipeLocalUserData: () async {
        wipes++;
        await LocalAccountWiper(
          database: db,
          preferences: prefs,
          localProfileRepository: profileRepo,
        ).wipe(keepDeviceScoped: true);
      },
      rewriteOutsideDatabase: (movedIds) async {
        if (failMove) throw StateError('disk full');
        await rewriter.rewrite(movedIds);
      },
    );
    coordinator = newCoordinator();
  });

  tearDown(() async {
    coordinator.dispose();
    bridge.dispose();
    await sync.dispose();
    backend.close();
    profileRepo.dispose();
    await db.close();
  });

  Future<void> until(bool Function() condition, {String? why}) async {
    for (var i = 0; i < 400 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(condition(), isTrue, reason: why ?? 'timed out waiting');
  }

  AccountPhase phase() => states.last.phase;

  List<Map<String, dynamic>> cloud(String table, String uid) => [
    for (final row in backend.remoteRows[table] ?? const [])
      if (row['user_id'] == uid) Map<String, dynamic>.of(row),
  ];

  Future<void> logWater(int ml) => db
      .into(db.dailySummaries)
      .insert(DailySummariesCompanion.insert(dateIso: day, waterMl: Value(ml)));

  Future<List<DailySummaryData>> summaries() =>
      db.select(db.dailySummaries).get();

  void seedCloudProfile(String uid, Profile profile) {
    backend.seedRemoteRow('user_preferences', {
      'id': SyncedPreferencesBridge.syncUuidFor(uid, profileKey),
      'user_id': uid,
      'pref_key': profileKey,
      'value_json': PrefValueCodec.encode(profile.encode()),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'deleted_at': null,
    });
  }

  /// A onboards, logs water, syncs and signs out: data stays on the phone.
  Future<void> accountAUsesThePhone() async {
    await coordinator.onSessionChanged(userA);
    await until(() => phase() == AccountPhase.ready);
    await prefs.setString(profileKey, profileA.encode());
    await prefs.setString('goals_goal_weight_kg', '85');
    await logWater(500);
    await bridge.flush();
    await sync.pushOnce();
    expect(cloud('daily_summaries', userA), hasLength(1));
    await coordinator.onSessionChanged(null);
    states.clear();
    backend.upsertCalls.clear();
  }

  Future<void> signInB() async {
    await coordinator.onSessionChanged(userB);
    expect(phase(), AccountPhase.choosingData);
  }

  Future<void> settled() async {
    await until(() => phase() == AccountPhase.ready);
    await until(() => sync.initialPullDone);
    await bridge.flush();
    await sync.pushOnce();
  }

  group("another account's data is on the phone", () {
    test('it asks, and starts and writes nothing until answered', () async {
      await accountAUsesThePhone();

      await signInB();

      expect(states.last.uid, userB);
      expect(states.last.localData, LocalOwnershipState.otherAccountData);
      expect(wipes, 0);
      expect(backend.upsertCalls, isEmpty);
      expect(prefs.onLocalWrite, isNull);
      expect(profileRepo.currentProfile?.weightKg, 95);
      expect(await summaries(), hasLength(1));
    });

    test('cancel (sign out) leaves it for the account that made it', () async {
      await accountAUsesThePhone();
      await signInB();

      await coordinator.onSessionChanged(null);
      await coordinator.onSessionChanged(userA);

      expect(phase(), AccountPhase.ready);
      expect(wipes, 0);
      expect(prefs.getString('goals_goal_weight_kg'), '85');
      expect(await summaries(), hasLength(1));
    });

    test('move: B gets the rows, A’s cloud is left as it was', () async {
      await accountAUsesThePhone();
      final beforeA = cloud('daily_summaries', userA);
      final beforeAPrefs = cloud('user_preferences', userA);
      await signInB();

      await coordinator.moveLocalData();
      await settled();

      expect(wipes, 0);
      expect(cloud('daily_summaries', userB).single['water_ml'], 500);
      expect(
        cloud('user_preferences', userB).map((r) => r['pref_key']),
        containsAll(<String>[profileKey, 'goals_goal_weight_kg']),
      );
      expect(cloud('daily_summaries', userA), beforeA);
      expect(cloud('user_preferences', userA), beforeAPrefs);
      expect(profileRepo.currentProfile?.weightKg, 95);
    });

    test('move: the phone’s profile beats the one in B’s cloud', () async {
      await accountAUsesThePhone();
      seedCloudProfile(userB, profileB);
      await signInB();

      await coordinator.moveLocalData();
      await settled();

      expect(profileRepo.currentProfile?.weightKg, 95);
      final row = cloud(
        'user_preferences',
        userB,
      ).singleWhere((r) => r['pref_key'] == profileKey);
      expect(
        PrefValueCodec.decode(row['value_json'] as String),
        profileA.encode(),
      );
    });

    test('move: a day B already has keeps B’s record', () async {
      await accountAUsesThePhone();
      backend.seedRemoteRow('daily_summaries', {
        'id': 'b-day',
        'user_id': userB,
        'date_iso': day,
        'water_ml': 2000,
        'weigh_in_kg': null,
        'notes': null,
        'deleted_at': null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      await signInB();

      await coordinator.moveLocalData();
      await settled();

      final local = (await summaries()).single;
      expect(local.waterMl, 2000);
      expect(local.syncUuid, 'b-day');
      expect(cloud('daily_summaries', userB).single['water_ml'], 2000);
      expect(sync.state.lastError, isNull);
    });

    test('keep separate: the phone is cleared and loads B', () async {
      await accountAUsesThePhone();
      seedCloudProfile(userB, profileB);
      await signInB();

      await coordinator.discardLocalData();
      await until(() => phase() == AccountPhase.ready);

      expect(wipes, 1);
      expect(profileRepo.currentProfile?.weightKg, 60);
      expect(await summaries(), isEmpty);
      expect(prefs.getString('goals_goal_weight_kg'), isNull);
    });

    test('the answer asks for a fresh provider scope', () async {
      coordinator.dispose();
      coordinator = newCoordinator(withRestart: true);
      await coordinator.onSessionChanged(userA);
      await until(() => phase() == AccountPhase.ready);
      await logWater(500);
      await coordinator.onSessionChanged(null);
      await signInB();

      await coordinator.moveLocalData();

      expect(restarts, 1);
      expect(phase(), AccountPhase.claiming);
    });

    test('a move that fails asks again on retry, with nothing lost', () async {
      await accountAUsesThePhone();
      await signInB();
      failMove = true;

      await coordinator.moveLocalData();
      expect(phase(), AccountPhase.failed);

      failMove = false;
      await coordinator.retry();
      expect(phase(), AccountPhase.choosingData);
      expect(await summaries(), hasLength(1));
    });

    test('an answer is ignored unless the question is open', () async {
      await accountAUsesThePhone();

      await coordinator.discardLocalData();
      await coordinator.moveLocalData();

      expect(wipes, 0);
      expect(states, isEmpty);
    });
  });

  group('data that never belonged to an account', () {
    Future<void> useWithoutAnAccount() async {
      await prefs.setString(profileKey, profileA.encode());
      await prefs.setString('goals_goal_weight_kg', '85');
      await logWater(500);
    }

    test('it asks', () async {
      await useWithoutAnAccount();

      await coordinator.onSessionChanged(userA);

      expect(phase(), AccountPhase.choosingData);
      expect(states.last.localData, LocalOwnershipState.unclaimedData);
    });

    test('move puts it in the account, settings included', () async {
      await useWithoutAnAccount();
      await coordinator.onSessionChanged(userA);

      await coordinator.moveLocalData();
      await settled();

      expect(cloud('daily_summaries', userA).single['water_ml'], 500);
      expect(
        cloud('user_preferences', userA).map((r) => r['pref_key']),
        containsAll(<String>[profileKey, 'goals_goal_weight_kg']),
      );
    });

    test('delete removes it and uploads none of it', () async {
      await useWithoutAnAccount();
      await coordinator.onSessionChanged(userA);

      await coordinator.discardLocalData();
      await until(() => phase() == AccountPhase.ready);
      await bridge.flush();
      await sync.pushOnce();

      expect(await summaries(), isEmpty);
      expect(prefs.getString(profileKey), isNull);
      expect(backend.upsertCalls, isEmpty);
    });
  });

  test('a phone with nothing on it is not asked', () async {
    await coordinator.onSessionChanged(userA);
    await until(() => phase() == AccountPhase.ready);
    await coordinator.onSessionChanged(null);

    await coordinator.onSessionChanged(userB);
    await until(() => phase() == AccountPhase.ready);

    expect(
      states.map((s) => s.phase),
      isNot(contains(AccountPhase.choosingData)),
    );
  });

  test('where nothing is asked (web) it claims as before', () async {
    coordinator.dispose();
    coordinator = newCoordinator(asks: false);
    await accountAUsesThePhone();

    await coordinator.onSessionChanged(userB);
    await until(() => phase() == AccountPhase.ready);

    expect(wipes, 1);
    expect(
      states.map((s) => s.phase),
      isNot(contains(AccountPhase.choosingData)),
    );
  });
}
