import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/hercul/domain/hercul_rule.dart';

/// Hercul's rule messages as coach items. A message with a route button keeps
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
      headline: message.text,
      body: '',
      action: switch (message.cta) {
        HerculCta(type: 'route', :final value) => CoachOpenRoute('Open', value),
        _ => null,
      },
      // Not the bare rule id: the Hercul report logs that when a message is
      // opened there, and would then hide it from itself.
      cooldownKey: 'hercul:${message.ruleId}',
      cooldownDays: message.cooldownDays,
    ),
];

const _warningFrom = 80;

CoachDomain _domain(HerculDomain domain) => switch (domain) {
  HerculDomain.nutrition => CoachDomain.food,
  HerculDomain.bodyweight => CoachDomain.body,
  HerculDomain.recovery ||
  HerculDomain.volume ||
  HerculDomain.consistency ||
  HerculDomain.ergonomics => CoachDomain.training,
};
