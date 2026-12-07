import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/router/router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/features/auth/application/auth_link_providers.dart';

/// Opens the new-password screen when the app was reached through a
/// password-reset link. Without it the link just signs the user in and nothing
/// asks for a new password.
///
/// Sits above the navigator because the link can arrive on any screen.
class AuthPasswordRecoveryListener extends ConsumerWidget {
  const AuthPasswordRecoveryListener({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authPasswordRecoveryProvider, (_, next) {
      if (!next.hasValue) return;
      ref.read(routerProvider).go(AppRoutes.resetPassword);
    });
    return child;
  }
}
