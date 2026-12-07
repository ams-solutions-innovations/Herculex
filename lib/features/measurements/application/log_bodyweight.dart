import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:intl/intl.dart';

/// Logs a weigh-in the user entered as today's bodyweight, and mirrors it to
/// Apple Health / Health Connect. Every weight sheet goes through here; the
/// Health import does not (it would write Health's own value back).
///
/// The log never waits on Health: a slow or refused store does not hold up,
/// or undo, the weigh-in.
Future<void> logBodyweight(WidgetRef ref, double kg) async {
  final now = ref.read(clockProvider).now();
  await ref
      .read(measurementsRepositoryProvider)
      .logMeasurement(
        dateIso: DateFormat('yyyy-MM-dd').format(now),
        metric: 'bodyweight',
        value: kg,
      );
  ref.invalidate(latestBodyweightProvider);
  if (ref.read(platformCapabilitiesProvider).hasHealthPlatform) {
    unawaited(
      ref.read(healthServiceProvider).writeWeightToHealth(kg: kg, at: now),
    );
  }
}
