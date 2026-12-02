import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/workouts/application/calendar_providers.dart';
import 'package:herculex/services/platform/app_permissions.dart';
import 'package:herculex/services/platform/workout_bubble_service.dart';

/// The first read after access is granted. Auto-sync only runs on launch,
/// resume and every twenty minutes, so without this the dashboard would stay
/// empty right after the person connected.
Future<void> _readToday(Ref ref) async {
  try {
    final result = await ref.read(healthServiceProvider).runDailySync();
    ref.read(lastDailyHealthReadProvider.notifier).state = result;
    ref.read(lastHealthSyncTimestampProvider.notifier).state = ref
        .read(clockProvider)
        .now();
  } catch (_) {
    // Best effort: auto-sync and "Sync now" try again.
  }
}

final appPermissionsProvider = Provider<AppPermissions>((ref) {
  final capabilities = ref.watch(platformCapabilitiesProvider);
  final healthKey = capabilities.isIOS ? 'apple' : 'google';
  return DeviceAppPermissions(
    capabilities: capabilities,
    requestHealth: () async {
      final granted = await ref
          .read(healthServiceProvider)
          .requestPermissions(healthKey);
      if (granted) {
        final statuses = ref.read(healthPermissionStatusProvider);
        ref.read(healthPermissionStatusProvider.notifier).state = {
          ...statuses,
          healthKey: true,
        };
        // Not awaited: onboarding moves on while today's data comes in.
        unawaited(_readToday(ref));
      }
      return granted;
    },
    healthGranted: () => ref.read(healthServiceProvider).checkHasPermissions(),
    requestCalendar: () => ref.read(deviceCalendarBackendProvider).authorize(),
    calendarGranted: () =>
        ref.read(deviceCalendarBackendProvider).isAuthorized(),
    overlayGranted: () => WorkoutBubbleService.instance.hasPermission(),
  );
});
