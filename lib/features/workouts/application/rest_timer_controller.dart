import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:herculex/app/providers.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/workouts/application/workout_feedback.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';

/// Whether the rest timer should auto-start after a completed set.
/// Persisted in SharedPreferences; toggled from [WorkoutSettingsSheet].
class RestTimerEnabledNotifier extends Notifier<bool> {
  static const prefsKey = 'rest_timer_enabled';

  @override
  bool build() =>
      ref.watch(sharedPreferencesProvider).getBool(prefsKey) ?? true;

  Future<void> set(bool enabled) async {
    await ref.read(sharedPreferencesProvider).setBool(prefsKey, enabled);
    state = enabled;
  }
}

final restTimerEnabledProvider =
    NotifierProvider<RestTimerEnabledNotifier, bool>(
      RestTimerEnabledNotifier.new,
    );

class RestTimerState {
  final DateTime? endsAt;
  final int targetSeconds;
  final String? exerciseName;

  const RestTimerState({
    this.endsAt,
    this.targetSeconds = 0,
    this.exerciseName,
  });

  bool get isRunning => endsAt != null;

  int remainingSecondsFrom(DateTime now) {
    if (endsAt == null) return 0;
    final diff = endsAt!.difference(now).inSeconds;
    return diff > 0 ? diff : 0;
  }

  double progressFrom(DateTime now) {
    if (endsAt == null || targetSeconds == 0) return 0;
    final remaining = remainingSecondsFrom(now);
    return 1 - (remaining / targetSeconds);
  }

  static const idle = RestTimerState();
}

class RestTimerController extends Notifier<RestTimerState> {
  Timer? _ticker;

  @override
  RestTimerState build() {
    ref.onDispose(() {
      _ticker?.cancel();
      WorkoutNotificationService.instance.cancelRestTimer();
    });
    return RestTimerState.idle;
  }

  /// When this timer was last changed, on the phone or on the watch. Of two
  /// changes the older one loses, so a late message cannot bring a rest back.
  DateTime? _changedAt;
  DateTime? get changedAt => _changedAt;

  bool _isOld(DateTime change) => _changedAt?.isAfter(change) ?? false;

  /// Starts (or restarts) the rest countdown.
  ///
  /// [seconds] is what is left to rest. [totalSeconds] is the full period it
  /// belongs to, when the rest began earlier than now — a set completed on
  /// the watch reaches the phone a moment late, and the progress bar should
  /// reflect the whole rest rather than restart from empty. [startedAt] is
  /// when such a set was completed: a rest already skipped or changed since
  /// then is left as it is.
  void start({
    required int seconds,
    String? exerciseName,
    int? totalSeconds,
    DateTime? startedAt,
  }) {
    if (!ref.read(restTimerEnabledProvider)) return;
    if (startedAt != null && _isOld(startedAt)) return;
    final now = ref.read(clockProvider).now();
    _changedAt = startedAt ?? now;
    _run(
      endsAt: now.add(Duration(seconds: seconds)),
      totalSeconds: totalSeconds != null && totalSeconds > seconds
          ? totalSeconds
          : seconds,
      exerciseName: exerciseName,
    );
    if (seconds > 0) _scheduleAlert(seconds, exerciseName);
  }

  /// Takes over what the watch did to the rest: −15, +15 or, with no [endsAt],
  /// a skip.
  void adopt({
    required DateTime? endsAt,
    required int totalSeconds,
    required DateTime changedAt,
  }) {
    if (_isOld(changedAt)) return;
    _changedAt = changedAt;
    final left = endsAt == null
        ? 0
        : endsAt.difference(ref.read(clockProvider).now()).inSeconds;
    if (left <= 0 || !ref.read(restTimerEnabledProvider)) {
      _stop();
      return;
    }
    if (state.endsAt == endsAt) return; // the same change, delivered again
    final name = state.exerciseName;
    _run(endsAt: endsAt!, totalSeconds: totalSeconds, exerciseName: name);
    _scheduleAlert(left, name);
  }

  void _run({
    required DateTime endsAt,
    required int totalSeconds,
    String? exerciseName,
  }) {
    _ticker?.cancel();
    state = RestTimerState(
      endsAt: endsAt,
      targetSeconds: totalSeconds,
      exerciseName: exerciseName,
    );
    final clock = ref.read(clockProvider);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final remaining = state.remainingSecondsFrom(clock.now());
      if (remaining <= 0) {
        _expire();
      } else {
        // Trigger rebuild by nudging state (cheaply).
        state = RestTimerState(
          endsAt: state.endsAt,
          targetSeconds: state.targetSeconds,
          exerciseName: state.exerciseName,
        );
      }
    });
  }

  void addSeconds(int delta) {
    if (!state.isRunning) return;
    _changedAt = ref.read(clockProvider).now();
    state = RestTimerState(
      endsAt: state.endsAt!.add(Duration(seconds: delta)),
      targetSeconds: state.targetSeconds + delta,
      exerciseName: state.exerciseName,
    );

    // Reschedule the notification with the new remaining time.
    final clock = ref.read(clockProvider);
    final remaining = state.remainingSecondsFrom(clock.now());
    if (remaining > 0) _scheduleAlert(remaining, state.exerciseName);
  }

  /// Schedules the phone's "rest over" notification — unless a watch is
  /// following this workout. That watch announces the end itself (see
  /// restTimerWearBridgeProvider); a phone notification on top of it was
  /// mirrored back onto the wrist late, or twice. If the watch turns out to
  /// be unreachable the bridge schedules this alert as a fallback.
  void _scheduleAlert(int seconds, String? exerciseName) {
    final service = WorkoutNotificationService.instance;
    if (ref.read(wearWorkoutSyncServiceProvider).hasActiveSyncedSession) {
      service.cancelRestTimer();
      return;
    }
    service.scheduleRestTimer(
      seconds,
      exerciseName ?? 'Time for your next set!',
      enabled: ref.read(notificationSettingsProvider).restTimerAlertsEnabled,
    );
  }

  /// The user skipped the rest: stop counting and withdraw the scheduled
  /// "rest finished" alert, which would otherwise still fire.
  void cancel() {
    _changedAt = ref.read(clockProvider).now();
    _stop();
  }

  void _stop() {
    _ticker?.cancel();
    _ticker = null;
    state = RestTimerState.idle;
    WorkoutNotificationService.instance.cancelRestTimer();
  }

  /// The rest ran out on its own. Unlike [cancel] this leaves the scheduled
  /// alert alone — the ticker and the alarm fire within the same second, and
  /// cancelling here used to swallow the very notification that was due.
  void _expire() {
    _ticker?.cancel();
    _ticker = null;
    state = RestTimerState.idle;
    // Settings → Workouts → Rest timer sound. Not on cancel(): a skipped rest
    // is the lifter's own doing.
    unawaited(ref.read(workoutFeedbackProvider).onRestFinished());
  }
}

final restTimerProvider = NotifierProvider<RestTimerController, RestTimerState>(
  RestTimerController.new,
);

/// In dynamic workout mode, whether the full-screen rest countdown view
/// is currently minimized into a compact top pill.
final dynamicRestTimerMinimizedProvider = StateProvider<bool>((_) => false);

/// In dynamic workout mode, whether a full-screen step that outlives the rest
/// countdown is covering the workout: a finished rest waiting for "Start next
/// set", or the exercise / workout done screen. Owned by `DynamicWorkoutView`.
final dynamicWorkoutInterstitialProvider = StateProvider<bool>((_) => false);

/// Whether the dynamic workout full-screen rest countdown is actively covering the screen.
final isDynamicRestTimerOverlayVisibleProvider = Provider<bool>((ref) {
  final isDynamic = ref.watch(dynamicWorkoutModeProvider);
  if (!isDynamic) return false;
  if (ref.watch(dynamicWorkoutInterstitialProvider)) return true;
  final restTimer = ref.watch(restTimerProvider);
  if (!restTimer.isRunning) return false;
  final isMinimized = ref.watch(dynamicRestTimerMinimizedProvider);
  return !isMinimized;
});
