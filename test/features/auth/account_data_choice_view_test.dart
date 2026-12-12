import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/auth/data/local_data_summary.dart';
import 'package:herculex/features/auth/presentation/account_data_choice_view.dart';
import 'package:herculex/features/profile/domain/profile.dart';

const _profile = Profile(
  name: 'Ana',
  goal: FitnessGoal.maintenance,
  activityLevel: ActivityLevel.active,
  weightKg: 80,
  heightCm: 180,
  ageYears: 28,
);

class _Session extends AccountSessionNotifier {
  _Session(this.localData);

  final LocalOwnershipState localData;
  final answers = <String>[];

  @override
  AccountSessionState build() => AccountSessionState(
    AccountPhase.choosingData,
    uid: 'b',
    localData: localData,
  );

  @override
  Future<void> moveLocalData() async => answers.add('move');

  @override
  Future<void> discardLocalData() async => answers.add('discard');
}

void main() {
  Future<_Session> pump(
    WidgetTester tester,
    LocalOwnershipState localData, {
    int unsynced = 0,
  }) async {
    final session = _Session(localData);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountSessionProvider.overrideWith(() => session),
          profileProvider.overrideWith((ref) => Stream.value(_profile)),
          localDataSummaryProvider.overrideWith(
            (ref) async => LocalDataSummary(
              workouts: 42,
              meals: 310,
              weighIns: 1,
              unsynced: unsynced,
            ),
          ),
        ],
        child: const MaterialApp(home: AccountDataChoiceView()),
      ),
    );
    await tester.pumpAndSettle();
    return session;
  }

  testWidgets("another account's data: says whose, offers to move or keep "
      'apart', (tester) async {
    final session = await pump(tester, LocalOwnershipState.otherAccountData);

    expect(
      find.text('Ana · 42 workouts · 310 meals · 1 weigh-in'),
      findsOneWidget,
    );
    expect(find.text('Keep them separate'), findsOneWidget);
    expect(find.text('Cancel and sign out'), findsOneWidget);

    await tester.tap(find.text('Move my data to this account'));
    await tester.pumpAndSettle();

    expect(session.answers, ['move']);
  });

  testWidgets('clearing asks again and says how much never uploaded', (
    tester,
  ) async {
    final session = await pump(
      tester,
      LocalOwnershipState.otherAccountData,
      unsynced: 7,
    );

    await tester.tap(find.text('Keep them separate'));
    await tester.pumpAndSettle();
    expect(find.textContaining('7 changes never uploaded'), findsOneWidget);
    expect(session.answers, isEmpty);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(session.answers, isEmpty);

    await tester.tap(find.text('Keep them separate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear phone'));
    await tester.pumpAndSettle();

    expect(session.answers, ['discard']);
  });

  testWidgets('data that belongs to no account: move it or delete it', (
    tester,
  ) async {
    final session = await pump(tester, LocalOwnershipState.unclaimedData);

    expect(find.text('Move it to this account'), findsOneWidget);
    await tester.tap(find.text('Delete it and start fresh'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(session.answers, ['discard']);
  });

  // Moving pushes before it pulls, so it overwrites what the account has.
  for (final localData in const [
    LocalOwnershipState.otherAccountData,
    LocalOwnershipState.unclaimedData,
  ]) {
    testWidgets('moving $localData says it replaces the account\'s profile', (
      tester,
    ) async {
      await pump(tester, localData);

      expect(
        find.textContaining(
          'profile and settings replace the ones in this account',
        ),
        findsOneWidget,
      );
    });
  }
}
