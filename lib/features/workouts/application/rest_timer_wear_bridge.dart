import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:herculex/app/providers.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/workouts/application/rest_timer_controller.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';

/// Mirrors the phone's rest timer onto the watch and decides which device
/// announces the end of the rest.
///
/// The watch shows the countdown under the set number. When the user wants a
/// "rest over" alert and a watch that is following this workout received the
/// timer, the watch buzzes "IT'S GO TIME" and the phone stays silent — the
/// controller does not even schedule its notification while a watch follows
/// the workout. Only when the timer could not be delivered does the phone
/// notify, as a fallback.
///
/// Watched once from the app root.
final restTimerWearBridgeProvider = Provider<void>((ref) {
  var disposed = false;
  ref.onDispose(() {
    disposed = true;
  });
  int? lastSentEndsAtMs;
  ref.listen<RestTimerState>(restTimerProvider, (previous, next) {
    final endsAtMs = next.endsAt?.millisecondsSinceEpoch;
    if (endsAtMs == lastSentEndsAtMs) return; // the 1 Hz repaint nudge

    final now = ref.read(clockProvider).now();
    final ranOut =
        endsAtMs == null &&
        previous?.endsAt != null &&
        !previous!.endsAt!.isAfter(now.add(const Duration(seconds: 1)));
    lastSentEndsAtMs = endsAtMs;
    // A rest that simply ran out needs no message: the watch is already at
    // zero and buzzing. Sending "cancel" here would race that buzz.
    if (ranOut) return;

    final alert = ref.read(notificationSettingsProvider).restTimerAlertsEnabled;
    final wear = ref.read(wearSyncServiceProvider);
    final watchFollowsWorkout = ref
        .read(wearWorkoutSyncServiceProvider)
        .hasActiveSyncedSession;
    final payload = jsonEncode({
      'entityId': ref.read(activeSessionProvider).asData?.value?.sessionUuid,
      'endsAtEpochMs': endsAtMs ?? 0,
      'totalSeconds': next.targetSeconds,
      'changedAtEpochMs': ref
          .read(restTimerProvider.notifier)
          .changedAt
          ?.millisecondsSinceEpoch,
      'label': next.exerciseName ?? '',
      'showOnWatch': true,
      'alert': alert,
    });

    wear.syncRestTimer(payload).then((delivered) {
      if (disposed) return;
      // A slower reply for a replaced/cancelled timer must never silence or
      // schedule the alert belonging to its successor.
      if (ref.read(restTimerProvider).endsAt?.millisecondsSinceEpoch !=
          endsAtMs) {
        return;
      }
      if (!watchFollowsWorkout || !alert || endsAtMs == null) return;
      final service = WorkoutNotificationService.instance;
      if (delivered) {
        // The watch owns the alert; make sure the phone stays silent.
        service.cancelRestTimer();
        return;
      }
      // The watch did not get the timer (out of range, asleep): the phone
      // notification that the controller held back is the only alert left.
      final remaining = DateTime.fromMillisecondsSinceEpoch(
        endsAtMs,
      ).difference(ref.read(clockProvider).now()).inSeconds;
      if (remaining > 0 && ref.read(restTimerProvider).endsAt != null) {
        service.scheduleRestTimer(
          remaining,
          next.exerciseName ?? 'Time for your next set!',
        );
      }
    });
  });
});
