import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';

/// Shown between sign-in and the first completed cloud pull: on the web, and
/// on a phone that holds none of the signed-in account's data yet (a different
/// account just signed in, so the previous one's was wiped).
///
/// A fresh browser database is empty; letting the app run before the pull
/// finishes would show an empty account and let startup writers (bodyweight
/// from the profile, schedule repair, TDEE recalibration) create rows that
/// duplicate what is about to arrive. The router moves on by itself once
/// `initialSyncReadyProvider` flips.
class RestoringView extends ConsumerWidget {
  const RestoringView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final sync = ref.watch(syncStateProvider).valueOrNull;
    final failed = sync?.phase == SyncPhase.error;
    final isWeb = ref.watch(platformCapabilitiesProvider).isWeb;
    final phase = ref.watch(accountPhaseProvider);
    final claimFailed = phase == AccountPhase.failed;
    // The wait ran out: no profile from anyone, and the person decides.
    final gaveUp = phase == AccountPhase.ghost;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(HxSpace.x6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/app_icon_foreground.png',
                  height: 96,
                  color: hx.primary,
                ),
                const SizedBox(height: HxSpace.x8),
                Text(
                  claimFailed
                      ? 'Couldn’t load your account'
                      : gaveUp
                      ? 'Couldn’t reach your account'
                      : failed
                      ? 'Couldn’t restore your data'
                      : (isWeb
                            ? 'Restoring your data'
                            : 'Loading your account'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: HxSpace.x2),
                Text(
                  claimFailed
                      ? 'Something went wrong while switching to this account. '
                            'Nothing from the previous account is shown.'
                      : gaveUp
                      ? 'Check your connection and retry. If you set up as '
                            'new and this account already has a profile, the '
                            'saved one replaces yours when it arrives.'
                      : failed
                      ? (sync?.lastError ?? 'Check your connection and retry.')
                      : (isWeb
                            ? 'Bringing your workouts, meals and programs into '
                                  'this browser. This happens once per browser.'
                            : 'Bringing your profile, workouts and meals to '
                                  'this phone.'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: HxSpace.x6),
                if (claimFailed) ...[
                  PremiumButton(
                    text: 'Try again',
                    icon: Icons.refresh_rounded,
                    onTap: () =>
                        ref.read(accountSessionProvider.notifier).retry(),
                  ),
                  const SizedBox(height: HxSpace.x3),
                  TextButton(
                    onPressed: () => ref.read(authRepositoryProvider).signOut(),
                    child: const Text('Sign out'),
                  ),
                ] else if (gaveUp) ...[
                  PremiumButton(
                    text: 'Retry',
                    icon: Icons.refresh_rounded,
                    onTap: () =>
                        ref.read(accountSessionProvider.notifier).retry(),
                  ),
                  const SizedBox(height: HxSpace.x3),
                  TextButton(
                    onPressed: () =>
                        ref.read(accountSessionProvider.notifier).setUpAsNew(),
                    child: const Text('Set up as new'),
                  ),
                  TextButton(
                    onPressed: () => ref.read(authRepositoryProvider).signOut(),
                    child: const Text('Sign out'),
                  ),
                ] else if (failed)
                  PremiumButton(
                    text: 'Retry',
                    icon: Icons.refresh_rounded,
                    onTap: () => ref.read(syncServiceProvider).retryAll(),
                  )
                else
                  const CircularProgressIndicator(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
