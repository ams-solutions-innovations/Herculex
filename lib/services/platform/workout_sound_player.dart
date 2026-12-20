import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/workouts/domain/workout_sound.dart';

/// Plays a [WorkoutSound]. A seam so tests can record what would have played
/// instead of opening an audio device.
abstract interface class WorkoutSoundPlayer {
  /// [volume] runs from 0.0 (silent) to 1.0.
  Future<void> play(WorkoutSound sound, {required double volume});
}

/// The real player. A failure to play is never worth interrupting a workout
/// for, so it is logged and dropped.
class AudioplayersWorkoutSoundPlayer implements WorkoutSoundPlayer {
  AudioplayersWorkoutSoundPlayer() : _player = AudioPlayer();

  final AudioPlayer _player;
  bool _configured = false;

  @override
  Future<void> play(WorkoutSound sound, {required double volume}) async {
    try {
      if (!_configured) {
        _configured = true;
        // Mix with the music the lifter is already playing instead of pausing
        // it for a half-second beep.
        await AudioPlayer.global.setAudioContext(
          AudioContextConfig(
            focus: AudioContextConfigFocus.mixWithOthers,
          ).build(),
        );
        await _player.setPlayerMode(PlayerMode.lowLatency);
      }
      await _player.stop();
      await _player.setVolume(volume.clamp(0.0, 1.0));
      await _player.play(AssetSource(sound.assetPath));
    } on Exception catch (e) {
      debugPrint('Workout sound failed: $e');
    }
  }

  Future<void> dispose() => _player.dispose();
}

final workoutSoundPlayerProvider = Provider<WorkoutSoundPlayer>((ref) {
  final player = AudioplayersWorkoutSoundPlayer();
  ref.onDispose(player.dispose);
  return player;
});
