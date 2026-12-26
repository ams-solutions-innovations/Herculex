import 'package:herculex/app/router/routes.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/domain/coach_plain_words.dart';
import 'package:herculex/features/hercul/domain/hercul_rule.dart';

/// Hercul's rule messages as coach items, in plain words; the message itself
/// is the detail behind "Why?". A message with a route button keeps
/// it; one whose button opens a sheet only the card knows how to show keeps
/// none rather than a button that does something else.
List<CoachItem> coachItemsFromHercul(Iterable<HerculMessage> messages) => [
  for (final message in messages)
    CoachItem(
      id: 'hercul:${message.ruleId}',
      domain: _domain(message.domain),
      kind: message.priority >= _warningFrom
          ? CoachKind.warning
          : CoachKind.tip,
      priority: message.priority,
      // Every rule is a plain test on the user's own numbers.
      certainty: CoachCertainty.measured,
      headline: coachPlainWords[message.ruleId]?.headline ?? message.text,
      body: coachPlainWords[message.ruleId]?.body ?? '',
      detail: coachPlainWords.containsKey(message.ruleId) ? message.text : null,
      action: switch (message.cta) {
        HerculCta(type: 'route', :final value) => _open(value, message.domain),
        _ => null,
      },
      // Not the bare rule id: the Hercul report logs that when a message is
      // opened there, and would then hide it from itself.
      cooldownKey: 'hercul:${message.ruleId}',
      cooldownDays: message.cooldownDays,
    ),
];

const _warningFrom = 80;

/// Food is a tab, not a page to open on top, and the rules written before the
/// pages for muscles and trends existed still point at Insights, which is
/// where the card already is.
CoachAction _open(String path, HerculDomain domain) {
  if (path == AppRoutes.app) {
    return CoachBriefAction(const OpenFood('See food'));
  }
  final target = path != AppRoutes.insights
      ? path
      : domain == HerculDomain.volume
      ? AppRoutes.muscleVolume
      : AppRoutes.insightsTrends;
  return CoachOpenRoute(coachRouteLabel(target), target);
}

CoachDomain _domain(HerculDomain domain) => switch (domain) {
  HerculDomain.nutrition => CoachDomain.food,
  HerculDomain.bodyweight => CoachDomain.body,
  HerculDomain.recovery ||
  HerculDomain.volume ||
  HerculDomain.consistency ||
  HerculDomain.ergonomics => CoachDomain.training,
};
