import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/domain/workout_sound.dart';
import 'package:herculex/services/platform/workout_sound_player.dart';

/// The sounds a workout makes, each gated by its own setting in
/// Settings → Workouts. Both workout screens and the rest timer go through
/// here, so a setting can't be honoured in one place and ignored in another.
class WorkoutFeedback {
  WorkoutFeedback(this._ref);

  final Ref _ref;

  /// A rest ran out on its own (not skipped).
  Future<void> onRestFinished() async {
    final sound = _ref.read(restTimerSoundProvider).sound;
    if (sound == null) return;
    await _play(sound);
  }

  /// A set was just checked off.
  Future<void> onSetChecked() async {
    if (!_ref.read(checkSetSoundProvider)) return;
    await _play(WorkoutSound.setCheck);
  }

  Future<void> _play(WorkoutSound sound) => _ref
      .read(workoutSoundPlayerProvider)
      .play(sound, volume: _ref.read(workoutSoundVolumeProvider));
}

final workoutFeedbackProvider = Provider<WorkoutFeedback>(WorkoutFeedback.new);
