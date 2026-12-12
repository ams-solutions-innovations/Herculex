import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/app_access.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/profile/domain/profile.dart';

const _profile = Profile(
  goal: FitnessGoal.maintenance,
  activityLevel: ActivityLevel.active,
  weightKg: 80,
  heightCm: 180,
  ageYears: 28,
);

final _phase = StateProvider<AccountPhase>((_) => AccountPhase.ready);

ProviderContainer _container({
  required AccountPhase phase,
  Profile? profile = _profile,
  bool requiresSignIn = true,
}) {
  final container = ProviderContainer(
    overrides: [
      _phase.overrideWith((_) => phase),
      accountPhaseProvider.overrideWith((ref) => ref.watch(_phase)),
      signInRequiredProvider.overrideWithValue(requiresSignIn),
      profileProvider.overrideWith((ref) => Stream.value(profile)),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// Widgets and notification buttons reach the app without going through the
/// router, so they ask this instead.
void main() {
  Future<bool> unlocked(ProviderContainer container) =>
      waitForAppAccess(container);

  test('signed out of a build with a backend: locked, data or not', () async {
    expect(await unlocked(_container(phase: AccountPhase.signedOut)), isFalse);
    expect(
      await unlocked(_container(phase: AccountPhase.signedOut, profile: null)),
      isFalse,
    );
  });

  test('not yet told whose the data is: locked', () async {
    expect(
      await unlocked(_container(phase: AccountPhase.choosingData)),
      isFalse,
    );
  });

  test('signed in with a profile: open', () async {
    expect(await unlocked(_container(phase: AccountPhase.ready)), isTrue);
  });

  test('no backend: a set-up phone is open without an account', () async {
    expect(
      await unlocked(
        _container(phase: AccountPhase.signedOut, requiresSignIn: false),
      ),
      isTrue,
    );
    expect(
      await unlocked(
        _container(
          phase: AccountPhase.signedOut,
          profile: null,
          requiresSignIn: false,
        ),
      ),
      isFalse,
    );
  });

  test('a cold start waits for the claim before answering', () async {
    final container = _container(phase: AccountPhase.claiming);
    bool? answer;
    final waiting = unlocked(container).then((value) => answer = value);

    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(answer, isNull);

    container.read(_phase.notifier).state = AccountPhase.ready;
    await waiting;
    expect(answer, isTrue);
  });

  test('the claim ending in a signed-out phone keeps it locked', () async {
    final container = _container(phase: AccountPhase.claiming);
    final waiting = unlocked(container);

    container.read(_phase.notifier).state = AccountPhase.signedOut;
    expect(await waiting, isFalse);
  });
}
