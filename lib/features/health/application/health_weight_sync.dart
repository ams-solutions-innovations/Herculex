import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/health/domain/health_weight_import.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';

/// [syncHealthWeights] for widgets, which have no [Ref]. Pass `asked: true`
/// only when the person tapped to connect or sync.
final healthWeightSyncProvider = Provider<Future<int> Function({bool asked})>(
  (ref) =>
      ({bool asked = false}) => syncHealthWeights(ref, asked: asked),
);

/// Copies weigh-ins from Apple Health / Health Connect into Herculex's
/// bodyweight, which the weight card, the profile and TDEE read. Returns how
/// many days it wrote. Never throws.
///
/// Weigh-ins go into the account's synced data, so an import needs that
/// account's own yes, not just the phone's permission: otherwise a second
/// account on the same Android phone would receive the first one's weight.
Future<int> syncHealthWeights(Ref ref, {bool asked = false}) async {
  try {
    // An import is not a weigh-in the user made: it must not create a profile
    // (that would end onboarding) or write into an account whose data has not
    // arrived on this phone.
    final profile = ref.read(localProfileRepositoryProvider).currentProfile;
    final phase = ref.read(accountPhaseProvider);
    if (profile == null ||
        (phase != AccountPhase.ready && phase != AccountPhase.signedOut)) {
      return 0;
    }

    final health = ref.read(healthServiceProvider);
    if (asked && await health.checkHasPermissions()) {
      await health.rememberGrant();
    }
    if (!health.hasOwnGrant) return 0;

    final read = await health.readWeightSamples();
    final samples = read.value;
    if (samples == null) return 0;

    final repo = ref.read(measurementsRepositoryProvider);
    final toImport = healthWeightsToImport(
      samples: samples,
      daysWithBodyweight: await repo.daysWithBodyweight({
        for (final sample in samples) healthWeightDay(sample.at),
      }),
    );
    for (final MapEntry(key: dateIso, value: weight) in toImport.entries) {
      await repo.logMeasurement(
        dateIso: dateIso,
        metric: 'bodyweight',
        value: weight.kg,
        measuredAt: weight.at,
      );
    }
    if (toImport.isNotEmpty) ref.invalidate(latestBodyweightProvider);
    return toImport.length;
  } catch (error, stackTrace) {
    developer.log(
      'health weight import failed',
      error: error,
      stackTrace: stackTrace,
      name: 'syncHealthWeights',
    );
    return 0;
  }
}
