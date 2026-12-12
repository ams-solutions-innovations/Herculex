import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/storage/local_photo_store.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/measurements/domain/weigh_in.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:intl/intl.dart';

/// Logs a weigh-in the user entered, on the day it was taken, and mirrors it to
/// Apple Health / Health Connect. Every weight sheet goes through here; the
/// Health import does not (it would write Health's own value back).
///
/// The log never waits on Health: a slow or refused store does not hold up,
/// or undo, the weigh-in.
Future<WeighInSaveResult> logBodyweight(
  WidgetRef ref,
  WeighInInput input,
) async {
  await ref
      .read(measurementsRepositoryProvider)
      .logMeasurement(
        dateIso: DateFormat('yyyy-MM-dd').format(input.measuredAt),
        metric: 'bodyweight',
        value: input.kg,
        measuredAt: input.measuredAt,
      );
  ref.invalidate(latestBodyweightProvider);
  if (ref.read(platformCapabilitiesProvider).hasHealthPlatform) {
    unawaited(
      ref
          .read(healthServiceProvider)
          .writeWeightToHealth(kg: input.kg, at: input.measuredAt),
    );
  }
  return WeighInSaveResult(photosFailed: await _savePhotos(ref, input));
}

/// The scale photo and the body photo of a weigh-in, each filed under the
/// weigh-in's day. A photo that cannot be saved is counted and skipped: it
/// never undoes the weigh-in or the other photo.
Future<int> _savePhotos(WidgetRef ref, WeighInInput input) async {
  final repo = ref.read(measurementsRepositoryProvider);
  final dateIso = DateFormat('yyyy-MM-dd').format(input.measuredAt);
  var failed = 0;

  Future<void> save(
    String? picked,
    Future<void> Function(String stored) record,
  ) async {
    if (picked == null) return;
    String? stored;
    try {
      stored = await LocalPhotoStore.savePickedPhoto(
        File(picked),
        folder: LocalPhotoStore.progressPhotosFolder,
      );
      await record(stored);
    } catch (_) {
      failed++;
      await LocalPhotoStore.deleteStored(stored);
    }
  }

  await save(
    input.scalePhotoPath,
    (stored) => repo.replaceScalePhoto(dateIso: dateIso, filePath: stored),
  );
  await save(
    input.bodyPhotoPath,
    (stored) => repo.addPhoto(
      dateIso: dateIso,
      pose: input.bodyPose,
      filePath: stored,
      notes: 'weigh-in',
    ),
  );
  return failed;
}
