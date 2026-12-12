import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/router/phone_gate.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/profile/domain/profile.dart';

const _profile = Profile(
  goal: FitnessGoal.maintenance,
  activityLevel: ActivityLevel.active,
  weightKg: 80,
  heightCm: 180,
  ageYears: 28,
);

AsyncValue<Profile?> _has(Profile? p) => AsyncData(p);

String? _gate(
  AccountPhase phase,
  String location, {
  AsyncValue<Profile?>? profile,
  String? from,
  bool requiresSignIn = false,
}) => phoneGateRedirect(
  phase: phase,
  location: location,
  profile: profile ?? _has(_profile),
  from: from,
  requiresSignIn: requiresSignIn,
);

/// What the router does on a phone, per account phase. The point of the whole
/// matrix: a profile that is on the phone is never trusted until the phone
/// knows whose it is.
void main() {
  group('the emailed reset link', () {
    test('keeps the new-password screen up, profile or not', () {
      for (final phase in AccountPhase.values) {
        for (final profile in <AsyncValue<Profile?>>[
          _has(_profile),
          _has(null),
          const AsyncLoading(),
        ]) {
          expect(
            _gate(phase, AppRoutes.resetPassword, profile: profile),
            isNull,
            reason: '$phase, $profile',
          );
        }
      }
    });
  });

  group('claiming (deciding whose data this is)', () {
    test('the app is never reachable, even with a profile on the phone', () {
      for (final location in [
        AppRoutes.app,
        AppRoutes.profile,
        AppRoutes.settingsAccount,
        AppRoutes.insights,
      ]) {
        expect(_gate(AccountPhase.claiming, location), AppRoutes.splash);
      }
    });

    test('the pages that show nothing of the account are left alone', () {
      for (final location in [
        AppRoutes.splash,
        AppRoutes.accountSignIn,
        AppRoutes.signIn,
        AppRoutes.onboarding,
        AppRoutes.restoring,
        AppRoutes.resetPassword,
      ]) {
        expect(_gate(AccountPhase.claiming, location), isNull);
      }
    });
  });

  group('restoring (this account\'s data has not arrived)', () {
    test('everything waits on the restoring screen', () {
      expect(_gate(AccountPhase.restoring, AppRoutes.app), AppRoutes.restoring);
      expect(
        _gate(AccountPhase.restoring, AppRoutes.onboarding),
        AppRoutes.restoring,
      );
      expect(
        _gate(AccountPhase.restoring, AppRoutes.splash),
        AppRoutes.restoring,
      );
    });

    test('it stays put once there, and a password reset still works', () {
      expect(_gate(AccountPhase.restoring, AppRoutes.restoring), isNull);
      expect(_gate(AccountPhase.restoring, AppRoutes.resetPassword), isNull);
    });
  });

  group('choosing what happens to the data on the phone', () {
    test('every location leads to the question, profile or not', () {
      for (final location in [
        AppRoutes.app,
        AppRoutes.profile,
        AppRoutes.splash,
        AppRoutes.onboarding,
        AppRoutes.accountSignIn,
        AppRoutes.restoring,
      ]) {
        for (final profile in [_has(_profile), _has(null)]) {
          expect(
            _gate(AccountPhase.choosingData, location, profile: profile),
            AppRoutes.accountDataChoice,
          );
        }
      }
    });

    test('it stays up while asking and while the answer is carried out', () {
      for (final phase in [AccountPhase.choosingData, AccountPhase.claiming]) {
        expect(_gate(phase, AppRoutes.accountDataChoice), isNull);
      }
    });

    test('once answered, or cancelled, the page is left', () {
      expect(
        _gate(AccountPhase.ready, AppRoutes.accountDataChoice),
        AppRoutes.app,
      );
      expect(
        _gate(
          AccountPhase.signedOut,
          AppRoutes.accountDataChoice,
          requiresSignIn: true,
        ),
        AppPaths.accountSignIn(signedOut: true),
      );
    });
  });

  group('failed (the claim could not finish)', () {
    test('everything is held on the restoring screen, which offers retry', () {
      expect(_gate(AccountPhase.failed, AppRoutes.app), AppRoutes.restoring);
      expect(
        _gate(AccountPhase.failed, AppRoutes.onboarding),
        AppRoutes.restoring,
      );
      expect(_gate(AccountPhase.failed, AppRoutes.restoring), isNull);
    });
  });

  group('ready: the profile decides', () {
    test('a NEW account has no profile: onboarding', () {
      expect(
        _gate(AccountPhase.ready, AppRoutes.restoring, profile: _has(null)),
        AppRoutes.onboarding,
      );
      expect(
        _gate(AccountPhase.ready, AppRoutes.app, profile: _has(null)),
        AppRoutes.onboarding,
      );
    });

    test('an EXISTING account has its profile: the app', () {
      expect(_gate(AccountPhase.ready, AppRoutes.restoring), AppRoutes.app);
      expect(_gate(AccountPhase.ready, AppRoutes.splash), AppRoutes.app);
      expect(_gate(AccountPhase.ready, AppRoutes.app), isNull);
    });

    test('a deep link survives the trip', () {
      expect(
        _gate(AccountPhase.ready, AppRoutes.splash, from: AppRoutes.insights),
        AppRoutes.insights,
      );
    });

    test('a profile still loading from disk waits on the splash', () {
      expect(
        _gate(
          AccountPhase.ready,
          AppRoutes.app,
          profile: const AsyncLoading<Profile?>(),
        ),
        AppRoutes.splash,
      );
    });
  });

  group('signed out of a build with a backend', () {
    String? gate(String location, {AsyncValue<Profile?>? profile}) => _gate(
      AccountPhase.signedOut,
      location,
      profile: profile,
      requiresSignIn: true,
    );

    test('a phone with data opens on the sign-in page, not the app', () {
      for (final location in [
        AppRoutes.splash,
        AppRoutes.app,
        AppRoutes.profile,
        AppRoutes.settingsAccount,
        AppRoutes.insights,
        AppRoutes.restoring,
      ]) {
        expect(
          gate(location),
          AppPaths.accountSignIn(signedOut: true),
          reason: location,
        );
      }
    });

    test('a phone nobody has set up opens on the welcome page', () {
      for (final location in [AppRoutes.splash, AppRoutes.app]) {
        expect(
          gate(location, profile: _has(null)),
          AppRoutes.onboarding,
          reason: location,
        );
      }
    });

    test('the pages that lead to an account stay open', () {
      for (final location in [
        AppRoutes.onboarding,
        AppRoutes.accountSignIn,
        AppRoutes.signIn,
        AppRoutes.resetPassword,
      ]) {
        for (final profile in <AsyncValue<Profile?>>[
          _has(_profile),
          _has(null),
        ]) {
          expect(gate(location, profile: profile), isNull, reason: location);
        }
      }
    });

    test('a profile still loading from disk waits on the splash', () {
      expect(
        gate(AppRoutes.app, profile: const AsyncLoading<Profile?>()),
        AppRoutes.splash,
      );
      expect(
        gate(AppRoutes.splash, profile: const AsyncLoading<Profile?>()),
        isNull,
      );
    });

    test('a signed-in account is gated as before', () {
      expect(
        _gate(AccountPhase.ready, AppRoutes.app, requiresSignIn: true),
        isNull,
      );
      expect(
        _gate(
          AccountPhase.ghost,
          AppRoutes.app,
          profile: _has(null),
          requiresSignIn: true,
        ),
        isNull,
      );
    });
  });

  group('signed out of a build with no backend behaves as it always did', () {
    test('no profile: onboarding; profile: the app', () {
      expect(
        _gate(AccountPhase.signedOut, AppRoutes.app, profile: _has(null)),
        AppRoutes.onboarding,
      );
      expect(_gate(AccountPhase.signedOut, AppRoutes.splash), AppRoutes.app);
    });
  });

  group('ghost mode (signed in, nobody\'s profile)', () {
    test('the app opens without a profile instead of onboarding', () {
      for (final location in [
        AppRoutes.splash,
        AppRoutes.onboarding,
        AppRoutes.restoring,
        AppRoutes.signIn,
      ]) {
        expect(
          _gate(AccountPhase.ghost, location, profile: _has(null)),
          AppRoutes.app,
          reason: location,
        );
      }
    });

    test('the screens inside the app are not bounced to onboarding', () {
      expect(
        _gate(AccountPhase.ghost, AppRoutes.app, profile: _has(null)),
        isNull,
      );
      expect(
        _gate(
          AccountPhase.ghost,
          AppRoutes.workoutHistory,
          profile: _has(null),
        ),
        isNull,
      );
    });

    test('a profile arriving mid-ghost changes nothing', () {
      expect(_gate(AccountPhase.ghost, AppRoutes.app), isNull);
    });
  });
}
