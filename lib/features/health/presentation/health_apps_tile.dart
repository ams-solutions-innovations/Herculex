import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/design_system/components/components.dart';

/// The way into the phone's health store from Settings → Data & Library. It
/// used to sit only under Settings → Permissions, where nobody looked for it.
///
/// Workouts other apps save there feed recovery and CNS load, but are not
/// imported into the workout history, so the caption does not promise that.
/// Callers show it only where [PlatformCapabilities.hasHealthPlatform].
class HealthAppsTile extends ConsumerWidget {
  const HealthAppsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = ref.watch(platformCapabilitiesProvider);
    return HxSettingsTile(
      icon: Icons.favorite_rounded,
      label: 'Health',
      subtitle:
          '${caps.isIOS ? 'Apple Health' : 'Health Connect'}: steps, sleep '
          'and heart rate. Workouts from other apps count toward recovery.',
      chevron: true,
      onTap: () => context.push(AppRoutes.health),
    );
  }
}
