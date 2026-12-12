import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/health/application/health_reconnect_provider.dart';
import 'package:herculex/features/onboarding/application/permission_providers.dart';
import 'package:herculex/services/platform/app_permissions.dart';

/// "Reconnect Apple Health", on the screens that would otherwise be empty
/// after the phone was cleared for another account. Nothing when there is
/// nothing to ask.
class HealthReconnectCard extends ConsumerWidget {
  const HealthReconnectCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(healthReconnectPromptProvider)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final store = ref.watch(platformCapabilitiesProvider).isIOS
        ? 'Apple Health'
        : 'Health Connect';

    return Padding(
      padding: const EdgeInsets.only(bottom: HxSpace.x4),
      child: HxCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Reconnect $store',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Dismiss',
                  onPressed: () => unawaited(
                    ref.read(healthReconnectPromptProvider.notifier).dismiss(),
                  ),
                ),
              ],
            ),
            Text(
              'This phone was cleared for this account. Sleep, steps and heart '
              'rate come in again once $store is connected.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: HxSpace.x3),
            FilledButton(
              // Connecting also reads today's data and marks it connected,
              // which takes the card down.
              onPressed: () => unawaited(
                ref.read(appPermissionsProvider).request(AppPermission.health),
              ),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}
