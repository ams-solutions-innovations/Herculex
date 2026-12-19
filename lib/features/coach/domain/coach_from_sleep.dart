import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';

/// Sleep findings as coach items.
///
/// Left out: the debt and last-night findings, which the daily brief's sleep
/// call and subject already say, and the "still learning" note, which is not
/// advice. [open] is the button every item carries.
List<CoachItem> coachItemsFromSleep(
  Iterable<SleepInsight> insights, {
  required CoachAction open,
}) => [
  for (final insight in insights)
    if (_isAdvice(insight))
      CoachItem(
        id: 'sleep:${insight.id}',
        domain: CoachDomain.sleep,
        kind: insight.priority >= _warningFrom
            ? CoachKind.warning
            : CoachKind.tip,
        priority: insight.priority,
        certainty: switch (insight.certainty) {
          InsightCertainty.measured => CoachCertainty.measured,
          InsightCertainty.pattern => CoachCertainty.pattern,
          InsightCertainty.possibility => CoachCertainty.early,
        },
        headline: insight.title,
        body: insight.suggestion ?? insight.body,
        action: open,
        cooldownKey: 'sleep:${insight.id}',
      ),
];

const _warningFrom = 80;

bool _isAdvice(SleepInsight insight) => switch (insight.kind) {
  InsightKind.debt || InsightKind.lastNight || InsightKind.calibrating => false,
  _ => true,
};
