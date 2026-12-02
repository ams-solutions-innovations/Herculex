import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/auth/domain/auth_outcomes.dart';

/// Emailed links the app was opened with but could not use.
final authLinkFailureProvider = StreamProvider<AuthLinkFailure>(
  (ref) => ref.watch(authRepositoryProvider).linkFailures(),
);
