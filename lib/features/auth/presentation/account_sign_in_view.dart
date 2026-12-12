import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_auth_flow.dart';

/// Route builder for [AppRoutes.accountSignIn].
Widget accountSignInRoute(BuildContext context, GoRouterState state) =>
    AccountSignInView.fromUri(state.uri);

/// The phone's sign-in page: the same welcome page and email form as first
/// run, as a full page rather than a sheet.
///
/// Opened from Settings or the profile, it has a back button and returns
/// there once signed in. Reached by signing out ([signedOut]), there is
/// nothing to go back to: signing in leads into the app, whose data stayed on
/// the phone. A build with no backend also offers "Continue without an
/// account".
class AccountSignInView extends ConsumerStatefulWidget {
  const AccountSignInView({super.key, this.signedOut = false});

  factory AccountSignInView.fromUri(Uri uri) =>
      AccountSignInView(signedOut: AppPaths.isSignedOutArrival(uri));

  final bool signedOut;

  @override
  ConsumerState<AccountSignInView> createState() => _AccountSignInViewState();
}

class _AccountSignInViewState extends ConsumerState<AccountSignInView> {
  bool _left = false;
  bool _wantsToLeave = false;

  /// Signed in, by the form or by a confirmation link reopening the app while
  /// this page is up. The page goes once the phone has decided whose data it
  /// holds: a session of a *different* account is, at this instant, still
  /// sitting on the previous account's data, and navigating into the app now
  /// would show it.
  void _requestLeave() {
    _wantsToLeave = true;
    _leaveWhenClaimed();
  }

  void _leaveWhenClaimed() {
    if (_left || !_wantsToLeave || !mounted) return;
    if (ref.read(authSessionProvider).valueOrNull == null) return;
    if (ref.read(accountPhaseProvider) == AccountPhase.claiming) return;
    // A password-reset link has already put the new-password screen over this
    // page; moving on now would carry the person past it.
    final location = GoRouter.maybeOf(
      context,
    )?.routerDelegate.currentConfiguration.uri.path;
    if (location == AppRoutes.resetPassword) return;
    _left = true;
    if (!widget.signedOut && context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.app);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authSessionProvider, (_, next) {
      if (next.valueOrNull != null) _requestLeave();
    });
    ref.listen(accountPhaseProvider, (_, _) => _leaveWhenClaimed());
    return OnboardingAuthFlow(
      onSignedIn: _requestLeave,
      onExit: widget.signedOut ? null : () => context.pop(),
      // Only a build with no backend to sign in to offers a way round it.
      onContinueWithoutAccount:
          widget.signedOut && !ref.watch(signInRequiredProvider)
          ? () => context.go(AppRoutes.app)
          : null,
    );
  }
}
