import 'package:herculex/features/labs/domain/labs_models.dart';

/// One thing a personal experiment can change, and what it is judged on.
class LabsExperimentTemplate {
  const LabsExperimentTemplate({
    required this.title,
    required this.change,
    required this.metric,
    required this.unit,
    required this.target,
    required this.categories,
    required this.record,
    required this.baselineHint,
    required this.changeHint,
    this.decrease = false,
  });

  final String title, change, metric, unit;

  /// What to record while it runs, and an example of each setup.
  final String record, baselineHint, changeHint;

  /// The suggested smallest change worth noticing, in [unit].
  final double target;

  /// What the user must have shared with Labs.
  final Set<LabsCategory> categories;

  /// Whether success is the metric going down.
  final bool decrease;
}

const labsExperimentTemplates = {
  'rest': LabsExperimentTemplate(
    title: 'Rest between sets',
    change: 'Longer vs usual rest',
    metric: 'e1rm',
    unit: 'kg',
    target: 2,
    categories: {LabsCategory.training, LabsCategory.strength},
    record: 'Record rest duration and adherence on your timeline.',
    baselineHint: 'For example: 120 seconds rest',
    changeHint: 'For example: 180 seconds rest',
  ),
  'supersets': LabsExperimentTemplate(
    title: 'Standard sets vs supersets',
    change: 'Superset configuration',
    metric: 'training_minutes',
    unit: 'min',
    target: 5,
    categories: {LabsCategory.training, LabsCategory.techniques},
    record: 'Record which sessions used supersets on your timeline.',
    baselineHint: 'For example: straight sets',
    changeHint: 'For example: accessories paired as supersets',
    decrease: true,
  ),
  'time': LabsExperimentTemplate(
    title: 'Training time',
    change: 'Earlier vs usual training',
    metric: 'energy',
    unit: '/5',
    target: 1,
    categories: {LabsCategory.training, LabsCategory.context},
    record: 'Record sessions that missed the planned time on your timeline.',
    baselineHint: 'For example: training at 19:00',
    changeHint: 'For example: training at 16:00',
  ),
  'protein': LabsExperimentTemplate(
    title: 'Protein distribution',
    change: 'More even distribution',
    metric: 'hunger',
    unit: '/5',
    target: 1,
    categories: {LabsCategory.nutrition, LabsCategory.context},
    record: 'Record days that broke the plan on your timeline.',
    baselineHint: 'For example: most protein at dinner',
    changeHint: 'For example: 30 g at every meal',
    decrease: true,
  ),
  'sleep': LabsExperimentTemplate(
    title: 'Sleep routine',
    change: 'One change before bed',
    metric: 'sleep_hours',
    unit: 'h',
    target: 0.5,
    categories: {LabsCategory.sleep},
    record:
        'Nights come from your sleep log; record nights that broke the plan '
        'on your timeline.',
    baselineHint: 'For example: in bed around 00:30',
    changeHint: 'For example: lights out at 23:00',
  ),
};

/// The template that tests what [finding] is about, or null when none does.
String? labsTemplateFor(LabsFinding finding) => switch (finding.category) {
  LabsCategory.sleep => 'sleep',
  LabsCategory.nutrition => 'protein',
  LabsCategory.strength => 'rest',
  LabsCategory.training || LabsCategory.techniques => 'supersets',
  _ => null,
};
