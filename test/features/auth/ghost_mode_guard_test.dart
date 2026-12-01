import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/auth/presentation/widgets/ghost_mode_guard.dart';

import '../../sync/fake_sync_backend_service.dart';

/// The real plugin has no implementation under flutter_test.
class _NoConnectivity implements Connectivity {
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _phase = StateProvider<AccountPhase>((ref) => AccountPhase.ready);

Widget _app(ProviderContainer container, Widget child) =>
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(body: child),
      ),
    );

/// In ghost mode the person is in the app, signed in, with nobody's profile.
/// Personal stats (BMI, body fat, TDEE, targets) have nothing true to show,
/// so they say so, kindly, like a browser's offline page: never an error,
/// never a default someone else's numbers could be mistaken for.
void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [
        accountPhaseProvider.overrideWith((ref) => ref.watch(_phase)),
      ],
    );
    addTearDown(container.dispose);
  });

  testWidgets('ghost mode replaces personal stats with a connect state', (
    tester,
  ) async {
    container.read(_phase.notifier).state = AccountPhase.ghost;

    await tester.pumpWidget(
      _app(container, const GhostModeGuard(child: Text('Your BMI is 25'))),
    );

    expect(find.text('Your BMI is 25'), findsNothing);
    expect(find.text('Connect to load your account'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.textContaining('rror'), findsNothing);
  });

  for (final phase in [
    AccountPhase.ready,
    AccountPhase.signedOut,
    AccountPhase.restoring,
  ]) {
    testWidgets('$phase shows the content as usual', (tester) async {
      container.read(_phase.notifier).state = phase;

      await tester.pumpWidget(
        _app(container, const GhostModeGuard(child: Text('Your BMI is 25'))),
      );

      expect(find.text('Your BMI is 25'), findsOneWidget);
      expect(find.text('Connect to load your account'), findsNothing);
    });
  }

  testWidgets('it gives way the moment the account arrives', (tester) async {
    container.read(_phase.notifier).state = AccountPhase.ghost;
    await tester.pumpWidget(
      _app(container, const GhostModeGuard(child: Text('Your BMI is 25'))),
    );
    expect(find.text('Your BMI is 25'), findsNothing);

    container.read(_phase.notifier).state = AccountPhase.ready;
    await tester.pumpAndSettle();

    expect(find.text('Your BMI is 25'), findsOneWidget);
  });

  testWidgets('Try again asks the sync service to pull now', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final backend = FakeSyncBackendService()..failPulls = true;
    final sync = SyncService(
      db: db,
      backend: backend,
      connectivity: _NoConnectivity(),
    );
    addTearDown(() async {
      await sync.dispose();
      backend.close();
      await db.close();
    });
    await tester.runAsync(() => sync.start('user-b'));
    expect(sync.initialPullDone, isFalse, reason: 'precondition: offline');

    final withSync = ProviderContainer(
      overrides: [
        accountPhaseProvider.overrideWith((ref) => AccountPhase.ghost),
        syncServiceProvider.overrideWithValue(sync),
      ],
    );
    addTearDown(withSync.dispose);
    await tester.pumpWidget(
      _app(withSync, const GhostModeGuard(child: Text('Your BMI is 25'))),
    );

    backend.failPulls = false; // the connection is back
    await tester.runAsync(() async {
      await tester.tap(find.text('Try again'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });

    expect(sync.initialPullDone, isTrue);
  });
}
