import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_service.dart';

/// Whether the overnight vitals (HRV, breathing, blood oxygen, temperature)
/// may be read. Any failure to ask the health app reads as "not yet", so the
/// page offers the prompt instead of breaking.
final nightVitalsAccessProvider = FutureProvider<bool>((ref) async {
  try {
    return await ref.watch(healthServiceProvider).hasNightVitalsAccess();
  } catch (error) {
    debugPrint('Night vitals access check failed: $error');
    return false;
  }
});

/// Asks for the vitals from a user's tap, then starts the first import. A
/// refusal, or an error, changes nothing and never blocks the page; the
/// prompt stays available to ask again.
Future<void> requestNightVitals(WidgetRef ref) async {
  final health = ref.read(healthServiceProvider);
  try {
    final granted = await health.requestNightVitalsAccess();
    ref.invalidate(nightVitalsAccessProvider);
    if (granted) unawaited(health.runDailySync());
  } catch (error) {
    debugPrint('Night vitals request failed: $error');
  }
}
