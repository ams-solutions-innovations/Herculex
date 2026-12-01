import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_auth_flow.dart';

/// Route builder for [AppRoutes.accountSignIn].
Widget accountSignInRoute(BuildContext context, GoRouterState state) =>
    AccountSignInView.fromUri(state.uri);

/// The phone's sign-in page: the same welcome page and email form as first
/// run, as a full page rather than a sheet.
///
/// Opened from Settings or the profile, it has a back button and returns
/// there once signed in. Reached by signing out ([signedOut]), there is
/// nothing to go back to: signing in or "Continue without an account" both
/// lead into the app, whose data stayed on the phone.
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

  /// Leaves once, however the session arrived: the form's own success, or a
  /// confirmation link reopening the app while this page is up.
  void _leave() {
    if (_left || !mounted) return;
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
      if (next.valueOrNull != null) _leave();
    });
    return OnboardingAuthFlow(
      onSignedIn: _leave,
      onExit: widget.signedOut ? null : () => context.pop(),
      onContinueWithoutAccount: widget.signedOut
          ? () => context.go(AppRoutes.app)
          : null,
    );
  }
}
