import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/preferences/syncing_shared_preferences.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/auth/domain/auth_session.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/fake_auth_provider_service.dart';
import '../../sync/fake_sync_backend_service.dart';

const _profileA = Profile(
  goal: FitnessGoal.maintenance,
  activityLevel: ActivityLevel.active,
  weightKg: 95,
  heightCm: 168,
  ageYears: 41,
);

AuthSession _session(String uid) => AuthSession(
  uid: uid,
  provider: AuthProvider.emailPassword,
  email: '$uid@example.com',
  isEmailVerified: true,
);

/// The providers the router and the sign-in page read, with the real
/// coordinator, sync service, bridge and wipe behind them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late FakeAuthProviderService auth;
  late FakeSyncBackendService backend;
  late AppDatabase db;
  late SyncingSharedPreferences prefs;
  late int restarts;

  Future<void> build({bool configured = true}) async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    prefs = SyncingSharedPreferences(await SharedPreferences.getInstance());
    db = AppDatabase.forTesting(NativeDatabase.memory());
    backend = FakeSyncBackendService();
    auth = FakeAuthProviderService();
    restarts = 0;
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        authServiceProvider.overrideWithValue(auth),
        if (configured) syncBackendServiceProvider.overrideWithValue(backend),
        accountScopeRestartProvider.overrideWithValue(() => restarts++),
      ],
    );
    addTearDown(() async {
      container.dispose();
      backend.close();
      await db.close();
    });
    await container.read(authRepositoryProvider).hydrate();
    container.read(accountSessionProvider);
    await pumpEventQueue();
  }

  Future<void> until(bool Function() condition) async {
    for (var i = 0; i < 300 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(condition(), isTrue, reason: 'timed out waiting');
  }

  AccountPhase phase() => container.read(accountPhaseProvider);

  test('signed out, the phone is just a phone', () async {
    await build();
    expect(phase(), AccountPhase.signedOut);
  });

  test('a first account is adopted and goes straight to ready', () async {
    await build();
    await container
        .read(localProfileRepositoryProvider)
        .save(_profileA, syncToLog: false);

    auth.emit(_session('a'));
    await until(() => phase() == AccountPhase.ready);

    expect(
      container.read(localProfileRepositoryProvider).currentProfile,
      isNotNull,
    );
    expect(restarts, 0);
  });

  test('the router sees "claiming" the moment a different session exists, '
      'not a signed-out phone showing the previous profile', () async {
    await build();
    auth.emit(_session('a'));
    await until(() => phase() == AccountPhase.ready);
    await container
        .read(localProfileRepositoryProvider)
        .save(_profileA, syncToLog: false);
    auth.emit(null);
    await until(() => phase() == AccountPhase.signedOut);

    auth.emit(_session('b'));
    // One turn of the event loop: the session has reached the providers, the
    // coordinator's claim (which reads the database) cannot have finished.
    await Future<void>.delayed(Duration.zero);

    expect(phase(), AccountPhase.claiming);
    // Let the switch finish before the container is torn down under it.
    await until(() => restarts == 1);
  });

  test(
    'a switch asks for a fresh provider scope, with A already wiped',
    () async {
      await build();
      auth.emit(_session('a'));
      await until(() => phase() == AccountPhase.ready);
      await container
          .read(localProfileRepositoryProvider)
          .save(_profileA, syncToLog: false);
      auth.emit(null);
      await until(() => phase() == AccountPhase.signedOut);

      auth.emit(_session('b'));
      await until(() => restarts == 1);

      expect(
        container.read(localProfileRepositoryProvider).currentProfile,
        isNull,
      );
      // The session cache is what keeps B signed in across the restart.
      expect(prefs.getString('herculex.auth_session'), isNotNull);
      expect(prefs.getString('theme_mode'), 'dark');
      expect(prefs.getKeys(), {'herculex.auth_session', 'theme_mode'});
    },
  );

  test('with no backend there is no account machinery at all', () async {
    await build(configured: false);

    auth.emit(_session('a'));
    await pumpEventQueue();

    expect(phase(), AccountPhase.signedOut);
    expect(restarts, 0);
  });
}
