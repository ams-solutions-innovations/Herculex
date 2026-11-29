import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workouts/domain/workout_edit_state.dart';

/// Persisted [WorkoutEditState].
///
/// Persisted because reopening a past workout clears its `ended_at`: if the
/// app is killed mid-edit, the original end time is the only record of when
/// that workout really finished. Held only in memory, a restart turned the
/// old session into an "active" workout that started days ago, and finishing
/// it stamped `now` as the end.
final workoutEditControllerProvider =
    NotifierProvider<WorkoutEditController, WorkoutEditState>(
      WorkoutEditController.new,
    );

class WorkoutEditController extends Notifier<WorkoutEditState> {
  static const prefsKey = 'herculex.workouts.edit_state_v1';

  @override
  WorkoutEditState build() => WorkoutEditState.decode(
    ref.watch(sharedPreferencesProvider).getString(prefsKey),
  );

  /// Records that [sessionId] was reopened from history and finished at
  /// [originalEndedAt]. Call before clearing `ended_at`, so the active screen
  /// never renders the session as a live workout, even for one frame.
  void markReopened(int sessionId, DateTime originalEndedAt) => _save(
    state.copyWith(reopened: {...state.reopened, sessionId: originalEndedAt}),
  );

  /// The user picked an end time for [sessionId] ("change duration").
  void setEndOverride(int sessionId, DateTime endedAt) => _save(
    state.copyWith(endOverrides: {...state.endOverrides, sessionId: endedAt}),
  );

  /// Forgets everything about [sessionId]: it was finished, closed or deleted.
  void clear(int sessionId) {
    if (!state.reopened.containsKey(sessionId) &&
        !state.endOverrides.containsKey(sessionId)) {
      return;
    }
    _save(state.withoutSession(sessionId));
  }

  void _save(WorkoutEditState next) {
    state = next;
    // Fire-and-forget: SharedPreferences updates its in-memory cache
    // synchronously, so a read in this isolate already sees the new value.
    ref.read(sharedPreferencesProvider).setString(prefsKey, next.encode());
  }
}
