import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/profile/domain/profile.dart';

/// Locations that show nothing of the account's data, so a session still
/// being claimed can sit on them: the splash, the sign-in pages and
/// onboarding (a sign-in at its welcome page lands here).
const _claimingExempt = <String>{
  AppRoutes.splash,
  AppRoutes.accountSignIn,
  AppRoutes.signIn,
  AppRoutes.onboarding,
  AppRoutes.restoring,
  // Stays up, as a spinner, while the answer it just got is carried out.
  AppRoutes.accountDataChoice,
};

/// The only pages a signed-out phone can sit on when the build has a backend:
/// the ways into an account. (The reset-password page is let through before
/// any phase is looked at.)
const _signedOutOpen = <String>{
  AppRoutes.accountSignIn,
  AppRoutes.signIn,
  AppRoutes.onboarding,
};

/// Pages the redirect moves a person on from once they are in.
const _leaveWhenIn = <String>{
  AppRoutes.splash,
  AppRoutes.onboarding,
  AppRoutes.signIn,
  AppRoutes.restoring,
  AppRoutes.accountDataChoice,
};

/// The phone's gate: which account phase the phone is in, then whether a
/// local profile exists. A profile on the phone is not trusted until the
/// phone knows whose it is (`claiming`) and, for an account that has none yet,
/// has had a chance to fetch it (`restoring`). Null means "stay".
///
/// [requiresSignIn] is true when the build has a backend to sign in to: a
/// signed-out phone then shows nothing of the data it holds.
String? phoneGateRedirect({
  required AccountPhase phase,
  required String location,
  required AsyncValue<Profile?> profile,
  String? from,
  bool requiresSignIn = false,
}) {
  // The password-reset link signs the user in, and the new password comes
  // before anything else, whatever the account is still loading. The page
  // shows none of the account's data.
  if (location == AppRoutes.resetPassword) return null;

  switch (phase) {
    case AccountPhase.claiming:
      return _claimingExempt.contains(location) ? null : AppRoutes.splash;
    case AccountPhase.restoring:
    case AccountPhase.failed:
      return location == AppRoutes.restoring ? null : AppRoutes.restoring;
    case AccountPhase.choosingData:
      // The data on the phone is not this account's yet: only the question.
      return location == AppRoutes.accountDataChoice
          ? null
          : AppRoutes.accountDataChoice;
    case AccountPhase.signedOut:
      if (requiresSignIn) return _signedOutRedirect(location, profile);
    case AccountPhase.ghost:
    case AccountPhase.ready:
      break;
  }

  // While the profile is still loading from disk, sit on /splash.
  if (profile.isLoading) {
    return location == AppRoutes.splash ? null : AppRoutes.splash;
  }

  if (profile.asData?.value == null) {
    // Ghost mode: signed in, nobody's profile. The app opens (bundled
    // programs and catalogue work) rather than onboarding, which would later
    // fight the profile the account may already have in the cloud.
    if (phase == AccountPhase.ghost) {
      return _leaveWhenIn.contains(location) ? (from ?? AppRoutes.app) : null;
    }
    // No profile yet: onboarding is the only valid destination.
    return location == AppRoutes.onboarding ? null : AppRoutes.onboarding;
  }

  // Onboarded: bounce out of splash/onboarding (and the sign-in and restoring
  // screens) into the app, or back to the deep link that sent the user here.
  if (_leaveWhenIn.contains(location)) return from ?? AppRoutes.app;
  return null;
}

/// Where a signed-out phone goes when an account is required: the welcome page
/// if nobody has set the phone up, the sign-in page if somebody has.
String? _signedOutRedirect(String location, AsyncValue<Profile?> profile) {
  if (_signedOutOpen.contains(location)) return null;
  if (profile.isLoading) {
    return location == AppRoutes.splash ? null : AppRoutes.splash;
  }
  return profile.asData?.value == null
      ? AppRoutes.onboarding
      : AppPaths.accountSignIn(signedOut: true);
}
