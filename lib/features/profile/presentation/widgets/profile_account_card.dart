import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/auth/presentation/sign_out_flow.dart';

/// The end of the profile: who is signed in, with Switch account and Sign
/// out right there instead of three screens down in Settings. Signed out,
/// it offers to sign in.
class ProfileAccountCard extends ConsumerWidget {
  const ProfileAccountCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider).valueOrNull;
    if (session == null) {
      return HxSettingsCard(
        children: [
          HxSettingsTile(
            icon: Icons.cloud_sync_rounded,
            label: 'Sign in or create an account',
            subtitle: 'Sync your data across devices',
            chevron: true,
            onTap: () => context.push(AppPaths.accountSignIn()),
          ),
        ],
      );
    }

    final hx = context.hx;
    return HxSettingsCard(
      children: [
        HxSettingsTile(
          icon: Icons.person_outline_rounded,
          label: session.email == null
              ? 'Signed in · syncing across devices'
              : 'Signed in as',
          subtitle: session.email,
          fitSubtitle: true,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            HxSpace.x4,
            HxSpace.x1,
            HxSpace.x4,
            HxSpace.x4,
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      confirmSignOut(context, ref, switchAccount: true),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Switch account'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: hx.primaryText,
                    side: BorderSide(color: hx.outlineVariant),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(width: HxSpace.x3),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => confirmSignOut(context, ref),
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Sign out'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: hx.danger,
                    side: BorderSide(color: hx.danger.withValues(alpha: 0.5)),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
