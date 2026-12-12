import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/app.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/ownership/local_data_ownership.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/auth/domain/auth_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/fake_auth_provider_service.dart';
import '../sync/fake_sync_backend_service.dart';

/// The whole app, booted signed out on an empty phone: nothing it does on its
/// own may count as the person's data, or every new account would be asked
/// what to do with a phone that has nothing on it.
void main() {
  testWidgets(
    'a fresh install is claimed without a question',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final auth = FakeAuthProviderService();
      // No home-screen widgets or connectivity plugin here; without an answer
      // the calls fail the test.
      for (final (channel, answer) in const [
        ('com.ams.herculex/widget', null),
        ('dev.fluttercommunity.plus/connectivity_status', null),
        ('dev.fluttercommunity.plus/connectivity', ['wifi']),
      ]) {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel(channel),
          (_) async => answer,
        );
      }

      final toWatch = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.example.herculex/wear'),
        (call) async {
          toWatch.add(call);
          return null;
        },
      );

      // Startup reads assets (real I/O) and works the database (the test's fake
      // clock), so both have to be given turns.
      Future<void> frames(int count, {bool Function()? until}) async {
        for (var i = 0; i < count && !(until?.call() ?? false); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            authServiceProvider.overrideWithValue(auth),
            syncBackendServiceProvider.overrideWithValue(
              FakeSyncBackendService(),
            ),
          ],
          child: const HerculexApp(),
        ),
      );
      await frames(60);
      // Booted signed out: the watch is overwritten with nothing, which shows
      // as a readiness with no status (the app itself always names one).
      expect(
        toWatch
            .where((call) => call.method == 'syncCnsToWear')
            .map((call) => (call.arguments as Map)['status']),
        contains(''),
      );

      bool? hasData;
      unawaited(hasLocalUserData(db).then((value) => hasData = value));
      await frames(2000, until: () => hasData != null);
      expect(hasData, isFalse);

      auth.emit(
        const AuthSession(
          uid: 'a',
          provider: AuthProvider.emailPassword,
          email: 'a@example.com',
          isEmailVerified: true,
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HerculexApp)),
      );
      const undecided = {AccountPhase.signedOut, AccountPhase.claiming};
      await frames(
        2000,
        until: () => !undecided.contains(container.read(accountPhaseProvider)),
      );
      expect(
        container.read(accountPhaseProvider),
        anyOf(AccountPhase.restoring, AccountPhase.ghost, AccountPhase.ready),
      );
      await tester.pumpWidget(const SizedBox());
      await frames(100);
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
