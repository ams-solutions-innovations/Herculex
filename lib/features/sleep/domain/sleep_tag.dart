/// What the user says about the evening before a night.
enum SleepTag {
  lateCaffeine('late_caffeine', 'Caffeine after 2 pm'),
  lateMeal('late_meal', 'Ate within 3 h of bed'),
  alcohol('alcohol', 'Alcohol'),
  lateWorkout('late_workout', 'Hard exercise late'),
  stress('stress', 'Stressful day'),
  travel('travel', 'Travel or time-zone change'),
  unwell('unwell', 'Felt off');

  const SleepTag(this.id, this.label);

  /// What is stored, so an id never changes once released.
  final String id;

  final String label;
}
