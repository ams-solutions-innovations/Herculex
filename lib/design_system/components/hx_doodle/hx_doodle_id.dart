/// The drawing kit: one entry per bundled SVG in `assets/doodles/`.
/// D5 caps the kit at 20 drawings.
enum HxDoodleId {
  wakeUp('wake_up', 'Wake up'),
  coffee('coffee', 'Coffee'),
  squatDay('squat_day', 'Squat day'),
  sleep('sleep', 'Sleep'),
  meals('meals', 'Meals'),
  steps('steps', 'Steps'),
  water('water', 'Water'),
  breathe('breathe', 'Breathe'),
  newPr('new_pr', 'New PR'),
  whatDoesThisMean('what_does_this_mean', 'What does this mean?'),
  roughNight('rough_night', 'Rough night'),
  foundWorkout('found_workout', 'Found workout'),
  notebook('notebook', 'Notebook'),
  rest('rest', 'Rest'),
  finished('finished', 'Workout finished'),
  moon('moon', 'Moon and stars'),
  stretch('stretch', 'Stretch');

  const HxDoodleId(this._file, this.label);

  final String _file;

  /// The name shown on the design canvas; used as the screen-reader label.
  final String label;

  String get asset => 'assets/doodles/$_file.svg';
}
