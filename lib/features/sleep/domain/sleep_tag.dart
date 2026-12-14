/// What the user says about the evening before a night.
enum SleepTag {
  lateCaffeine('late_caffeine', 'Caffeine after 2 pm'),
  lateMeal('late_meal', 'Ate within 3 h of bed'),
  alcohol('alcohol', 'Alcohol'),
  lateWorkout('late_workout', 'Hard exercise late'),
  screens('screens_in_bed', 'Screens in bed'),
  stress('stress', 'Stressful day'),
  travel('travel', 'Travel or time-zone change'),
  unwell('unwell', 'Felt off');

  const SleepTag(this.id, this.label);

  /// What is stored, so an id never changes once released.
  final String id;

  final String label;

  /// The label as the user's clock setting would write it: the caffeine tag
  /// names its hour.
  String labelFor({required bool use24h}) =>
      this == SleepTag.lateCaffeine && use24h ? 'Caffeine after 14:00' : label;
}
