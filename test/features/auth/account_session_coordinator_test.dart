import 'dart:async';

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

import '../../sync/fake_sync_backend_service.dart';

/// The order in which a new session is brought up, with the real sync
/// service, preferences bridge and wipe; only the network is faked.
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

  late AppDatabase db;
  late FakeSyncBackendService backend;
  late SyncingSharedPreferences prefs;
  late LocalProfileRepository profileRepo;
  late SyncedPreferencesBridge bridge;
  late SyncService sync;
  late List<AccountSessionState> states;
  late int restarts;
  var failWipe = false;
  late List<Profile?> profileAtReady;

  AccountSessionCoordinator newCoordinator({
    Duration? timeout = const Duration(milliseconds: 150),
    Duration probeTimeout = const Duration(milliseconds: 100),
    bool withRestart = false,
    SyncService? service,
    bool asks = true,
  }) => AccountSessionCoordinator(
    sync: service ?? sync,
    bridge: bridge,
    hasCloudProfile: (uid) => backend.hasPreference(profileKey, userId: uid),
    probeTimeout: probeTimeout,
    hasLocalProfile: () => profileRepo.currentProfile != null,
    onState: (state) {
      states.add(state);
      if (state.phase == AccountPhase.ready) {
        profileAtReady.add(profileRepo.currentProfile);
      }
    },
    firstPullTimeout: timeout,
    restartScope: withRestart ? () => restarts++ : null,
    asksAboutLocalData: asks,
  );

  late AccountSessionCoordinator coordinator;

  SyncService newSync() => SyncService(
    db: db,
    backend: backend,
    wipeLocalUserData: () async {
      if (failWipe) throw StateError('disk full');
      await LocalAccountWiper(
        database: db,
        preferences: prefs,
        localProfileRepository: profileRepo,
      ).wipe(keepDeviceScoped: true);
    },
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      // Present before any session, and must survive every switch.
      'theme_mode': 'dark',
    });
    db = AppDatabase.forTesting(NativeDatabase.memory());
    backend = FakeSyncBackendService();
    prefs = SyncingSharedPreferences(await SharedPreferences.getInstance());
    profileRepo = LocalProfileRepository(prefs);
    states = [];
    profileAtReady = [];
    failWipe = false;
    restarts = 0;
    bridge = SyncedPreferencesBridge(
      db: db,
      prefs: prefs,
      isSynced: SyncedPreferenceKeys.isSynced,
      onRemoteChange: (keys) {
        if (keys.contains(profileKey)) profileRepo.reloadFromStorage();
      },
    );
    sync = newSync();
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

  Iterable<Map<String, dynamic>> pushedPrefs(String uid) => backend.upsertCalls
      .where((c) => c.$1 == 'user_preferences')
      .map((c) => c.$2)
      .where((row) => row['user_id'] == uid);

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

  /// No connection: neither the pull nor the "has it a profile?" question gets
  /// an answer.
  void goOffline() {
    backend.failPulls = true;
    backend.failProbe = true;
  }

  /// B signs in on a phone that still holds A's data and keeps the two apart:
  /// the answer that clears the phone. (The question itself, and the other
  /// answer, are in account_data_choice_test.dart.)
  Future<void> signInBKeepingSeparate() async {
    await coordinator.onSessionChanged(userB);
    expect(states.last.phase, AccountPhase.choosingData);
    await coordinator.discardLocalData();
  }

  /// A signs up, onboards, syncs, and signs out: data stays on the phone.
  Future<void> accountAOnboardsThenSignsOut() async {
    await coordinator.onSessionChanged(userA);
    await until(() => phase() == AccountPhase.ready);
    await prefs.setString(profileKey, profileA.encode());
    await prefs.setString('goals_goal_weight_kg', '85');
    await bridge.flush();
    await sync.pushOnce();
    expect(
      pushedPrefs(userA).map((r) => r['pref_key']),
      contains(profileKey),
      reason: "precondition: A's profile reached A's cloud account",
    );
    await coordinator.onSessionChanged(null);
    backend.upsertCalls.clear();
  }

  group('a NEW account B after A signs out', () {
    test("A's synced preferences never reach B's cloud account", () async {
      await accountAOnboardsThenSignsOut();

      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ready);
      await bridge.flush();
      await sync.pushOnce();

      expect(pushedPrefs(userB), isEmpty);
    });

    test('A has no profile on the phone, so B is sent to onboarding', () async {
      await accountAOnboardsThenSignsOut();

      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ready);

      expect(profileRepo.currentProfile, isNull);
      expect(prefs.getString(profileKey), isNull);
      expect(prefs.getString('goals_goal_weight_kg'), isNull);
    });

    test('theme_mode survives, nothing else does', () async {
      await accountAOnboardsThenSignsOut();

      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ready);

      expect(prefs.getKeys(), {'theme_mode'});
    });

    test('nothing is decided until the claim and wipe have finished', () async {
      await accountAOnboardsThenSignsOut();
      states.clear();

      final future = coordinator.onSessionChanged(userB);
      // Synchronously, before any await: the router must already see that B
      // is being claimed, never "signed out with A's profile".
      expect(states.single.phase, AccountPhase.claiming);
      expect(states.single.uid, userB);
      await future;
    });
  });

  group('an EXISTING account B after A signs out', () {
    test("B's cloud profile is loaded before the app opens", () async {
      await accountAOnboardsThenSignsOut();
      seedCloudProfile(userB, profileB);

      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ready);

      expect(profileRepo.currentProfile?.weightKg, 60);
    });

    test("A's values are not seeded into B's account", () async {
      await accountAOnboardsThenSignsOut();
      seedCloudProfile(userB, profileB);

      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ready);
      await bridge.flush();
      await sync.pushOnce();

      expect(
        pushedPrefs(userB).map((r) => r['pref_key']),
        isNot(contains('goals_goal_weight_kg')),
      );
      expect(prefs.getString('goals_goal_weight_kg'), isNull);
    });
  });

  group('ghost mode: the first pull cannot finish', () {
    test('after the wait B enters with no profile from anyone', () async {
      await accountAOnboardsThenSignsOut();
      seedCloudProfile(userB, profileB);
      goOffline();

      await signInBKeepingSeparate();
      expect(phase(), AccountPhase.restoring);
      await until(() => phase() == AccountPhase.ghost);

      expect(profileRepo.currentProfile, isNull);
      expect(prefs.getKeys(), {'theme_mode'});
      expect(pushedPrefs(userB), isEmpty);
    });

    test('a cloud profile loads when the pull finally completes', () async {
      await accountAOnboardsThenSignsOut();
      seedCloudProfile(userB, profileB);
      goOffline();
      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);

      backend.failPulls = false;
      await sync.pullAll();
      await until(() => phase() == AccountPhase.ready);

      expect(profileRepo.currentProfile?.weightKg, 60);
    });

    test('no cloud profile: ready, with none, so onboarding follows', () async {
      await accountAOnboardsThenSignsOut();
      goOffline();
      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);

      backend.failPulls = false;
      await sync.pullAll();
      await until(() => phase() == AccountPhase.ready);

      expect(profileRepo.currentProfile, isNull);
    });

    test('what B sets in ghost mode is B’s and syncs afterwards', () async {
      await accountAOnboardsThenSignsOut();
      goOffline();
      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);

      await prefs.setString('goals_goal_weight_kg', '70');
      await bridge.flush();
      backend.failPulls = false;
      await sync.pullAll();
      await until(() => phase() == AccountPhase.ready);
      await bridge.flush();
      await sync.pushOnce();

      final pushed = {
        for (final row in pushedPrefs(userB))
          row['pref_key']: PrefValueCodec.decode(row['value_json'] as String),
      };
      expect(pushed, {'goals_goal_weight_kg': '70'});
    });

    test(
      'without a timeout (web) it keeps restoring and never ghosts',
      () async {
        coordinator.dispose();
        coordinator = newCoordinator(timeout: null, asks: false);
        await coordinator.onSessionChanged(userA);
        await until(() => phase() == AccountPhase.ready);
        await prefs.setString(profileKey, profileA.encode());
        await coordinator.onSessionChanged(null);

        backend.failPulls = true;
        await coordinator.onSessionChanged(userB);
        await Future<void>.delayed(const Duration(milliseconds: 400));

        expect(phase(), AccountPhase.restoring);
        expect(states.map((s) => s.phase), isNot(contains(AccountPhase.ghost)));
      },
    );

    test('the app killed in ghost mode comes back to ghost mode', () async {
      await accountAOnboardsThenSignsOut();
      seedCloudProfile(userB, profileB);
      goOffline();
      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);
      coordinator.dispose();
      await sync.stop();

      // A relaunch: same database, same preferences, a fresh coordinator.
      // B already owns the phone, but has no profile and never pulled one.
      sync = newSync();
      coordinator = newCoordinator(service: sync);
      states.clear();
      await coordinator.onSessionChanged(userB);

      expect(
        states.map((s) => s.phase),
        isNot(contains(AccountPhase.ready)),
        reason: 'must not route to onboarding and overwrite the cloud profile',
      );
      await until(() => phase() == AccountPhase.ghost);
    });
  });

  group('a new account: asking the server instead of waiting', () {
    test('no profile there: ready at once, so onboarding follows', () async {
      await accountAOnboardsThenSignsOut();
      backend.failPulls = true; // the pull alone would never tell

      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ready);

      expect(profileRepo.currentProfile, isNull);
      expect(states.map((s) => s.phase), isNot(contains(AccountPhase.ghost)));
      expect(prefs.onLocalWrite, isNull, reason: 'the pull is still out');
    });

    test('it has one there: keeps waiting for it', () async {
      await accountAOnboardsThenSignsOut();
      states.clear();
      seedCloudProfile(userB, profileB);
      backend.failPulls = true;

      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);

      expect(states.map((s) => s.phase), isNot(contains(AccountPhase.ready)));
    });

    test('a deleted profile row does not count as one', () async {
      await accountAOnboardsThenSignsOut();
      backend.seedRemoteRow('user_preferences', {
        'id': SyncedPreferencesBridge.syncUuidFor(userB, profileKey),
        'user_id': userB,
        'pref_key': profileKey,
        'value_json': PrefValueCodec.encode(profileB.encode()),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'deleted_at': DateTime.now().toUtc().toIso8601String(),
      });
      backend.failPulls = true;

      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ready);
    });

    test('the server cannot answer: keeps waiting', () async {
      await accountAOnboardsThenSignsOut();
      states.clear();
      backend.failPulls = true;
      backend.failProbe = true;

      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);

      expect(states.map((s) => s.phase), isNot(contains(AccountPhase.ready)));
    });

    test('an answer later than the probe timeout is ignored', () async {
      await accountAOnboardsThenSignsOut();
      backend.failPulls = true;
      final answer = Completer<void>();
      backend.probeGate = answer.future;

      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);
      answer.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(phase(), AccountPhase.ghost);
    });

    test(
      'an answer for an account that has since left changes nothing',
      () async {
        await accountAOnboardsThenSignsOut();
        backend.failPulls = true;
        final answer = Completer<void>();
        backend.probeGate = answer.future;
        coordinator.dispose();
        coordinator = newCoordinator(probeTimeout: const Duration(seconds: 5));

        await signInBKeepingSeparate();
        await coordinator.onSessionChanged(null);
        answer.complete();
        await Future<void>.delayed(const Duration(milliseconds: 100));

        expect(phase(), AccountPhase.signedOut);
      },
    );

    test('a phone that has its profile does not ask', () async {
      await accountAOnboardsThenSignsOut();
      backend.failProbe = true;
      backend.failPulls = true;
      states.clear();

      await coordinator.onSessionChanged(userA);

      expect(phase(), AccountPhase.ready);
    });
  });

  group('from ghost mode, by hand', () {
    test('set up as new: ready with no profile, for onboarding', () async {
      await accountAOnboardsThenSignsOut();
      backend.failPulls = true;
      backend.failProbe = true;
      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);

      coordinator.setUpAsNew();

      expect(phase(), AccountPhase.ready);
      expect(profileRepo.currentProfile, isNull);
      expect(prefs.onLocalWrite, isNull, reason: 'the pull is still out');
    });

    test("a cloud profile that arrives afterwards wins", () async {
      await accountAOnboardsThenSignsOut();
      seedCloudProfile(userB, profileB);
      backend.failPulls = true;
      backend.failProbe = true;
      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);
      coordinator.setUpAsNew();
      await prefs.setString(profileKey, profileA.encode()); // onboarding

      backend.failPulls = false;
      await sync.pullAll();
      await until(() => profileRepo.currentProfile?.weightKg == 60);
    });

    test('set up as new does nothing in any other phase', () async {
      await accountAOnboardsThenSignsOut();

      coordinator.setUpAsNew();

      expect(phase(), AccountPhase.signedOut);
    });

    test('retry starts the wait over and takes what has arrived', () async {
      await accountAOnboardsThenSignsOut();
      seedCloudProfile(userB, profileB);
      backend.failPulls = true;
      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);

      backend.failPulls = false;
      await coordinator.retry();
      await until(() => phase() == AccountPhase.ready);

      expect(profileRepo.currentProfile?.weightKg, 60);
    });
  });

  group('the same account again', () {
    test('uses what is on the phone, even with no connection', () async {
      await accountAOnboardsThenSignsOut();
      backend.failPulls = true;
      states.clear();

      await coordinator.onSessionChanged(userA);

      expect(phase(), AccountPhase.ready);
      expect(states.map((s) => s.phase), isNot(contains(AccountPhase.ghost)));
      expect(profileRepo.currentProfile?.weightKg, 95);
    });
  });

  group('state restart after a switch', () {
    test(
      'asks for a fresh provider scope and brings nothing up itself',
      () async {
        coordinator.dispose();
        coordinator = newCoordinator(withRestart: true);
        await coordinator.onSessionChanged(userA);
        await until(() => phase() == AccountPhase.ready);
        await prefs.setString(profileKey, profileA.encode());
        await coordinator.onSessionChanged(null);

        await signInBKeepingSeparate();

        expect(restarts, 1);
        expect(phase(), AccountPhase.claiming);
        expect(sync.initialPullDone, isFalse);
        expect(prefs.getKeys(), {'theme_mode'});
      },
    );

    test('is not requested for the same or a first account', () async {
      coordinator.dispose();
      coordinator = newCoordinator(withRestart: true);

      await coordinator.onSessionChanged(userA);
      await until(() => phase() == AccountPhase.ready);
      await coordinator.onSessionChanged(null);
      await coordinator.onSessionChanged(userA);

      expect(restarts, 0);
    });
  });

  group('preferences edited before the account has answered', () {
    test('are not mirrored while waiting, and are while ready', () async {
      await accountAOnboardsThenSignsOut();
      goOffline();

      await signInBKeepingSeparate();
      expect(prefs.onLocalWrite, isNull, reason: 'restoring');
      await until(() => phase() == AccountPhase.ghost);
      expect(prefs.onLocalWrite, isNull, reason: 'ghost');

      backend.failPulls = false;
      await sync.pullAll();
      await until(() => phase() == AccountPhase.ready);
      expect(prefs.onLocalWrite, isNotNull, reason: 'ready');
    });

    test("never replace the account's own value for the same key", () async {
      // Sync ids are deterministic per account and key and local wins while a
      // push is pending, so a mirrored ghost-mode edit would overwrite the
      // account's real value (a whole supplement list, goals, meal slots).
      await accountAOnboardsThenSignsOut();
      backend.seedRemoteRow('user_preferences', {
        'id': SyncedPreferencesBridge.syncUuidFor(
          userB,
          'goals_goal_weight_kg',
        ),
        'user_id': userB,
        'pref_key': 'goals_goal_weight_kg',
        'value_json': PrefValueCodec.encode('85'),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'deleted_at': null,
      });
      goOffline();
      await signInBKeepingSeparate();
      await until(() => phase() == AccountPhase.ghost);

      await prefs.setString('goals_goal_weight_kg', '70'); // edited offline
      backend.failPulls = false;
      await sync.pullAll();
      await until(() => phase() == AccountPhase.ready);
      await bridge.flush();
      await sync.pushOnce();

      expect(prefs.getString('goals_goal_weight_kg'), '85');
      expect(
        pushedPrefs(userB).map((r) => r['pref_key']),
        isNot(contains('goals_goal_weight_kg')),
      );
    });
  });

  group('a profile that is already pulled but not on the phone', () {
    test('is loaded before the router is told to look', () async {
      seedCloudProfile(userB, profileB);
      await coordinator.onSessionChanged(userB);
      await until(() => phase() == AccountPhase.ready);
      await coordinator.onSessionChanged(null);
      // The first pull is on record and the row is in the database, but the
      // preferences lost it (killed before the bridge applied it).
      await prefs.removeLocalWhere((key) => key == profileKey);
      profileRepo.reloadFromStorage();
      expect(profileRepo.currentProfile, isNull);
      profileAtReady.clear();

      await coordinator.onSessionChanged(userB);
      await until(() => phase() == AccountPhase.ready);

      expect(
        profileAtReady.single?.weightKg,
        60,
        reason: 'ready must not be announced before the profile is there',
      );
    });
  });

  group('a claim that fails', () {
    test('fails closed with a retry, never into the previous data', () async {
      await accountAOnboardsThenSignsOut();
      failWipe = true;
      states.clear();

      await signInBKeepingSeparate();

      expect(phase(), AccountPhase.failed);
      expect(states.last.uid, userB);
      expect(states.map((s) => s.phase), isNot(contains(AccountPhase.ready)));

      failWipe = false;
      await coordinator.retry();
      // Nothing was cleared, so the phone asks again.
      await coordinator.discardLocalData();
      await until(() => phase() == AccountPhase.ready);
      expect(profileRepo.currentProfile, isNull);
      expect(prefs.getString('goals_goal_weight_kg'), isNull);
    });
  });

  group('signing out', () {
    test('stops sync and detaches the bridge; data stays', () async {
      await accountAOnboardsThenSignsOut();

      expect(phase(), AccountPhase.signedOut);
      expect(prefs.getString(profileKey), isNotNull);
      expect(prefs.onLocalWrite, isNull);
    });
  });
}
