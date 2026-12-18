import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';

/// What Labs worked out, as coach items: a finished experiment, and the
/// changes and early signs found in the user's own logs. [open] is the button
/// every item carries. A snapshot with Labs switched off has nothing to adapt.
List<CoachItem> coachItemsFromLabs(
  LabsSnapshot snapshot, {
  required CoachAction open,
}) => [
  for (final experiment in snapshot.experiments)
    ?_experimentItem(experiment, open),
  for (final finding in snapshot.findings) ?_findingItem(finding, open),
];

const _experimentPriority = 65;
const _findingPriority = 40;
const _labsCooldownDays = 14;

CoachItem? _experimentItem(Map<String, dynamic> experiment, CoachAction open) {
  final evaluation = experiment['evaluation'];
  if (evaluation is! Map) return null;
  final met = evaluation['targetMet'];
  if (met is! bool) return null;
  final id = experiment['id'];
  final title = experiment['title'];
  if (id is! String || title is! String) return null;
  return CoachItem(
    id: 'labs:experiment:$id',
    domain: CoachDomain.labs,
    kind: met ? CoachKind.win : CoachKind.tip,
    priority: _experimentPriority,
    certainty: CoachCertainty.pattern,
    headline: 'Experiment done: $title',
    body: met
        ? 'It moved the way you wanted.'
        : "It didn't move the way you wanted.",
    action: open,
    cooldownKey: 'labs:experiment:$id',
    cooldownDays: _labsCooldownDays,
  );
}

CoachItem? _findingItem(LabsFinding finding, CoachAction open) {
  final certainty = switch (finding.support) {
    'Descriptive change' => CoachCertainty.pattern,
    'Exploratory association' => CoachCertainty.early,
    _ => null,
  };
  if (certainty == null) return null;
  return CoachItem(
    id: 'labs:${finding.id}',
    domain: CoachDomain.labs,
    kind: CoachKind.tip,
    priority: _findingPriority,
    certainty: certainty,
    headline: finding.title,
    body: finding.detail,
    action: open,
    cooldownKey: 'labs:${finding.id}',
    cooldownDays: _labsCooldownDays,
  );
}
