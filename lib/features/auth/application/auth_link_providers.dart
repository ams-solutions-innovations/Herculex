import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/auth/domain/auth_outcomes.dart';

/// Emailed links the app was opened with but could not use.
final authLinkFailureProvider = StreamProvider<AuthLinkFailure>(
  (ref) => ref.watch(authRepositoryProvider).linkFailures(),
);

/// Counts the password-reset links that signed the user in. A count, so that a
/// second recovery is a new value and listeners hear it.
final authPasswordRecoveryProvider = StreamProvider<int>((ref) {
  var seen = 0;
  return ref
      .watch(authRepositoryProvider)
      .passwordRecoveries()
      .map((_) => ++seen);
});
