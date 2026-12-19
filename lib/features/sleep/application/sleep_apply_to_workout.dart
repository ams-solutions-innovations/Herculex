import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/programs/application/lighter_session.dart';
import 'package:herculex/features/programs/domain/recovery_adjustment.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';

/// The sessions of the sleep day, live. At 00:30 that is still the evening's
/// date, the same day the Sleep page is on; the Home launcher keeps the
/// calendar's.
final sleepDayWorkoutsProvider =
    StreamProvider.autoDispose<List<TodaysScheduledWorkout>>((ref) {
      final day = ref.watch(sleepDayProvider.select((d) => d.date));
      return ref
          .watch(scheduledWorkoutServiceProvider)
          .watchWorkoutsForDay(day);
    });

/// The session the Sleep page means by "today's": the sleep day's main one.
final sleepDayWorkoutProvider =
    FutureProvider.autoDispose<TodaysScheduledWorkout?>(
      (ref) => ref
          .watch(sleepDayWorkoutsProvider.future)
          .then(ScheduledWorkoutService.primaryWorkout),
    );

/// The sleep day's session as the Sleep page's Apply button sees it. Null when
/// nothing is scheduled that day, or the session belongs to no program.
final sleepWorkoutAdjustmentProvider =
    FutureProvider.autoDispose<RecoveryAdjustmentState?>((ref) async {
      final today = await ref.watch(sleepDayWorkoutProvider.future);
      if (today == null) return null;
      return ref.watch(lighterSessionStateProvider(today.schedule.id).future);
    });
