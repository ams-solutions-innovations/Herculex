/// The sounds a workout can make. Each is a short file under `assets/sounds/`.
enum WorkoutSound {
  timerBeep('timer_beep'),
  timerChime('timer_chime'),
  setCheck('set_check');

  const WorkoutSound(this.file);

  /// File name without extension, under `assets/sounds/`.
  final String file;

  /// Path relative to `assets/`, the form audioplayers' `AssetSource` takes.
  String get assetPath => 'sounds/$file.wav';
}

/// What plays when a rest ends. The user picks it in Settings → Workouts.
enum RestTimerSound {
  off('off', 'Off', null),
  beep('beep', 'Beeps', WorkoutSound.timerBeep),
  chime('chime', 'Chime', WorkoutSound.timerChime);

  const RestTimerSound(this.id, this.label, this.sound);

  final String id;
  final String label;

  /// Null for [off].
  final WorkoutSound? sound;

  static RestTimerSound fromId(String? id) => RestTimerSound.values.firstWhere(
    (s) => s.id == id,
    orElse: () => RestTimerSound.off,
  );
}
