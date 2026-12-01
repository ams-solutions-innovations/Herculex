import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';

/// Shows [child] unless the phone is in ghost mode (signed in, but the
/// account's own data has not arrived), in which case it shows a friendly
/// "connect to load your account" state instead.
///
/// For anything built from the profile: BMI, body fat, TDEE, targets. With no
/// profile those would be defaults that look like facts. The guard lifts the
/// moment the first pull completes.
class GhostModeGuard extends ConsumerWidget {
  const GhostModeGuard({super.key, required this.child, this.compact = false});

  final Widget child;

  /// A card-sized state, for a dashboard tile.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isGhostModeProvider)) return child;
    return HxConnectToLoad(
      compact: compact,
      onRetry: () => ref.read(syncServiceProvider).retryAll(),
    );
  }
}

/// A whole screen of personal stats in ghost mode: the title stays, the
/// content is the connect state.
class GhostModeScreen extends ConsumerWidget {
  const GhostModeScreen({super.key, required this.title, this.titleIcon});

  final String title;
  final IconData? titleIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return HxScreenShell(
      title: title,
      titleIcon: titleIcon,
      children: [
        HxConnectToLoad(
          onRetry: () => ref.read(syncServiceProvider).retryAll(),
        ),
      ],
    );
  }
}
