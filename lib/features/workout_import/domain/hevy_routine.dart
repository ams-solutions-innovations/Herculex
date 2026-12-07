/// A workout title trained in Hevy, which can become a template. Hevy's export
/// holds workouts only, so its routines are rebuilt from what was done.
class HevyRoutine {
  final String title;

  /// The newest session of this title; the template is copied from it.
  final int sessionId;
  final DateTime lastDone;
  final int times;
  final int exercises;

  const HevyRoutine({
    required this.title,
    required this.sessionId,
    required this.lastDone,
    required this.times,
    required this.exercises,
  });
}

class HevyRoutines {
  /// Titles with no template of the same name, the latest trained first.
  final List<HevyRoutine> offered;
  final int alreadyTemplates;

  const HevyRoutines({required this.offered, required this.alreadyTemplates});
}
