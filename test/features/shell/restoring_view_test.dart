import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/shell/restoring_view.dart';

Future<void> _pump(WidgetTester tester, PlatformCapabilities caps) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        platformCapabilitiesProvider.overrideWithValue(caps),
        syncStateProvider.overrideWith(
          (ref) => Stream.value(const SyncState(phase: SyncPhase.syncing)),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: const RestoringView(),
      ),
    ),
  );
  await tester.pump();
}

class _FakeSession extends AccountSessionNotifier {
  _FakeSession(
    this.onRetry, {
    this.phase = AccountPhase.failed,
    this.onSetUpAsNew,
  });
  final void Function() onRetry;
  final AccountPhase phase;
  final void Function()? onSetUpAsNew;

  @override
  AccountSessionState build() => AccountSessionState(phase, uid: 'user-b');

  @override
  Future<void> retry() async => onRetry();

  @override
  void setUpAsNew() => onSetUpAsNew?.call();
}

void main() {
  testWidgets('on a phone it talks about the phone, not a browser', (
    tester,
  ) async {
    await _pump(
      tester,
      const PlatformCapabilities(isWeb: false, platform: TargetPlatform.iOS),
    );

    expect(find.text('Loading your account'), findsOneWidget);
    expect(find.textContaining('browser'), findsNothing);
    expect(find.textContaining('this phone'), findsOneWidget);
  });

  testWidgets('on the web it still says browser', (tester) async {
    await _pump(tester, const PlatformCapabilities.web());

    expect(find.text('Restoring your data'), findsOneWidget);
    expect(find.textContaining('browser'), findsOneWidget);
  });

  testWidgets('a failed claim offers retry and sign out, never the app', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          platformCapabilitiesProvider.overrideWithValue(
            const PlatformCapabilities(
              isWeb: false,
              platform: TargetPlatform.iOS,
            ),
          ),
          syncStateProvider.overrideWith(
            (ref) => Stream.value(const SyncState(phase: SyncPhase.syncing)),
          ),
          accountPhaseProvider.overrideWith((ref) => AccountPhase.failed),
          accountSessionProvider.overrideWith(
            () => _FakeSession(() => retries++),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const RestoringView(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Couldn’t load your account'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(retries, 1);
  });

  testWidgets('a wait that ran out offers retry, a new setup and sign out', (
    tester,
  ) async {
    var retries = 0;
    var setUps = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          platformCapabilitiesProvider.overrideWithValue(
            const PlatformCapabilities(
              isWeb: false,
              platform: TargetPlatform.iOS,
            ),
          ),
          syncStateProvider.overrideWith(
            (ref) => Stream.value(const SyncState(phase: SyncPhase.error)),
          ),
          accountPhaseProvider.overrideWith((ref) => AccountPhase.ghost),
          accountSessionProvider.overrideWith(
            () => _FakeSession(
              () => retries++,
              phase: AccountPhase.ghost,
              onSetUpAsNew: () => setUps++,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const RestoringView(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Couldn’t reach your account'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.tap(find.text('Set up as new'));
    expect(retries, 1);
    expect(setUps, 1);
  });
}
