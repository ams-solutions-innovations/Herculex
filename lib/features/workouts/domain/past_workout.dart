/// What kind of session someone logs after the fact.
enum WorkoutStyle {
  strength('Strength', 'Strength training', '🏋️'),
  hiit('HIIT', 'HIIT', '⏱️'),
  running('Running', 'Running', '🏃'),
  cycling('Cycling', 'Cycling', '🚴'),
  walking('Walking', 'Walking', '🚶'),
  swimming('Swimming', 'Swimming', '🏊'),
  yoga('Yoga', 'Yoga', '🧘'),
  other('Other', 'Workout', '🏋️');

  const WorkoutStyle(this.label, this.sessionName, this.icon);

  /// Shown on the form's chip.
  final String label;

  /// The name the saved workout starts with.
  final String sessionName;
  final String icon;
}

/// Longest single workout the form accepts.
const maxPastWorkoutMinutes = 24 * 60;

/// Most calories the form accepts for one workout.
const maxPastWorkoutKcal = 20000;

/// Why a past workout cannot be saved as entered, or null when it can.
String? pastWorkoutProblem({
  required DateTime startedAt,
  required int minutes,
  required String kcalText,
  required DateTime now,
}) {
  if (minutes < 1 || minutes > maxPastWorkoutMinutes) {
    return 'The duration has to be between 1 minute and 24 hours.';
  }
  if (startedAt.add(Duration(minutes: minutes)).isAfter(now)) {
    return 'This workout would end in the future. '
        'Check the date, time and duration.';
  }
  if (kcalText.trim().isNotEmpty && parseKcal(kcalText) == null) {
    return 'Calories have to be a whole number up to $maxPastWorkoutKcal, '
        'or left empty.';
  }
  return null;
}

/// The calories typed into the form, or null when empty or unusable.
int? parseKcal(String text) {
  final value = int.tryParse(text.trim());
  if (value == null || value < 1 || value > maxPastWorkoutKcal) return null;
  return value;
}

/// A start whose [minutes] long workout ends about now, on a five-minute mark.
DateTime defaultPastStart(DateTime now, {int minutes = 60}) {
  final start = now.subtract(Duration(minutes: minutes));
  return DateTime(
    start.year,
    start.month,
    start.day,
    start.hour,
    start.minute - start.minute % 5,
  );
}
