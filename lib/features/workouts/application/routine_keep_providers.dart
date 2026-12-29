import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/routine_keep.dart';

/// Read once when the finish dialog or screen opens; keeping the changes
/// empties it.
final pendingRoutineKeepProvider = FutureProvider.autoDispose
    .family<PendingRoutineKeep?, int>(
      (ref, sessionId) =>
          ref.watch(templatesRepositoryProvider).pendingRoutineKeep(sessionId),
    );
