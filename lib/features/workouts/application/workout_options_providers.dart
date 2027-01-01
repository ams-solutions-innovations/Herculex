import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workouts/domain/workout_sound.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// A boolean stored in SharedPreferences under [prefsKey].
///
/// Settings → Workouts and the in-workout settings sheet both read and write
/// these same providers, so the two can never disagree.
class BoolPreferenceNotifier extends Notifier<bool> {
  BoolPreferenceNotifier(this.prefsKey, {required this.fallback});

  final String prefsKey;
  final bool fallback;

  @override
  bool build() =>
      ref.watch(sharedPreferencesProvider).getBool(prefsKey) ?? fallback;

  Future<void> set(bool value) async {
    await ref.read(sharedPreferencesProvider).setBool(prefsKey, value);
    state = value;
  }
}

typedef BoolPreferenceProvider = NotifierProvider<BoolPreferenceNotifier, bool>;

BoolPreferenceProvider _boolPreference(String key, {required bool fallback}) =>
    NotifierProvider<BoolPreferenceNotifier, bool>(
      () => BoolPreferenceNotifier(key, fallback: fallback),
    );

/// Whether the RPE column (classic workout) and the effort prompt after a set
/// (full-screen workout) are shown. Off: sets are logged without an effort.
/// Read by `ActiveExerciseCard` and `DynamicWorkoutView`.
const rpeEnabledPrefsKey = 'workout_rpe_enabled_v1';
final rpeEnabledProvider = _boolPreference(rpeEnabledPrefsKey, fallback: true);

/// Whether the rest timer starts between the sets of an exercise, and between
/// one exercise and the next. Both only count while the rest timer is on. Read
/// by `restTimerAutoStartProvider` and sent to the Apple Watch.
const restBetweenSetsPrefsKey = 'workout_rest_between_sets_v1';
final restBetweenSetsProvider = _boolPreference(
  restBetweenSetsPrefsKey,
  fallback: true,
);
const restBetweenExercisesPrefsKey = 'workout_rest_between_exercises_v1';
final restBetweenExercisesProvider = _boolPreference(
  restBetweenExercisesPrefsKey,
  fallback: true,
);

/// Whether finishing a set of a superset takes the workout to the next
/// exercise of the superset. Off: it stays on the exercise until the lifter
/// moves. Read by `DynamicWorkoutView` and `ActiveWorkoutView`, and sent to the
/// Apple Watch.
const supersetAutoScrollPrefsKey = 'workout_superset_auto_scroll_v1';
final supersetAutoScrollProvider = _boolPreference(
  supersetAutoScrollPrefsKey,
  fallback: true,
);

/// A short tick when a set is checked off. Per device: not synced.
const checkSetSoundPrefsKey = 'workout_check_set_sound_v1';
final checkSetSoundProvider = _boolPreference(
  checkSetSoundPrefsKey,
  fallback: false,
);

/// Whether a checked set that beats the lifter's best shows the PR banner (and
/// reaches the watch). On by default: that is how the app has always behaved.
/// Read by `GamificationService`.
const livePrAlertPrefsKey = 'workout_live_pr_alert_v1';
final livePrAlertProvider = _boolPreference(
  livePrAlertPrefsKey,
  fallback: true,
);

/// Which sound plays when a rest ends. Per device: not synced.
class RestTimerSoundNotifier extends Notifier<RestTimerSound> {
  static const prefsKey = 'workout_rest_timer_sound_v1';

  @override
  RestTimerSound build() => RestTimerSound.fromId(
    ref.watch(sharedPreferencesProvider).getString(prefsKey),
  );

  Future<void> set(RestTimerSound sound) async {
    await ref.read(sharedPreferencesProvider).setString(prefsKey, sound.id);
    state = sound;
  }
}

final restTimerSoundProvider =
    NotifierProvider<RestTimerSoundNotifier, RestTimerSound>(
      RestTimerSoundNotifier.new,
    );

/// How loud the workout sounds are, 0.0 to 1.0. Per device: not synced.
class WorkoutSoundVolumeNotifier extends Notifier<double> {
  static const prefsKey = 'workout_sound_volume_v1';
  static const fallback = 0.7;

  @override
  double build() =>
      (ref.watch(sharedPreferencesProvider).getDouble(prefsKey) ?? fallback)
          .clamp(0.0, 1.0);

  Future<void> set(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    await ref.read(sharedPreferencesProvider).setDouble(prefsKey, clamped);
    state = clamped;
  }
}

final workoutSoundVolumeProvider =
    NotifierProvider<WorkoutSoundVolumeNotifier, double>(
      WorkoutSoundVolumeNotifier.new,
    );

// ── Default Rest Timer preference ──────────────────────────────────────────

/// Global default rest timer duration (seconds) stored in SharedPreferences.
/// Used as the app-wide fallback when no per-exercise override is set.
class DefaultRestTimerNotifier extends Notifier<int> {
  static const prefsKey = 'default_rest_seconds';
  static const _default = 120;

  @override
  int build() =>
      ref.watch(sharedPreferencesProvider).getInt(prefsKey) ?? _default;

  Future<void> set(int seconds) async {
    await ref.read(sharedPreferencesProvider).setInt(prefsKey, seconds);
    state = seconds;
  }
}

final defaultRestTimerProvider =
    NotifierProvider<DefaultRestTimerNotifier, int>(
      DefaultRestTimerNotifier.new,
    );

// ── Keep Awake preference ───────────────────────────────────────────────────

/// Whether the screen should stay on during an active workout.
/// Persisted in SharedPreferences; applied/released by [ActiveWorkoutView].
class KeepAwakeNotifier extends Notifier<bool> {
  static const prefsKey = 'keep_awake_workout';

  @override
  bool build() =>
      ref.watch(sharedPreferencesProvider).getBool(prefsKey) ?? true;

  Future<void> set(bool enabled) async {
    await ref.read(sharedPreferencesProvider).setBool(prefsKey, enabled);
    state = enabled;
    await WakelockPlus.toggle(enable: enabled);
  }
}

final keepAwakeProvider = NotifierProvider<KeepAwakeNotifier, bool>(
  KeepAwakeNotifier.new,
);
