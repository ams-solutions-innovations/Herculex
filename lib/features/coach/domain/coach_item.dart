/// One thing the app could say to the user today, whichever part of the app
/// noticed it. Sleep, Hercul, Labs and the daily brief all become these, so
/// one ranked list decides what the app says and in what order.
library;

import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';

/// What an item is about. One item per domain survives the ranking, so three
/// sleep findings never crowd out the food and training ones.
enum CoachDomain { sleep, food, training, body, labs }

enum CoachKind { warning, tip, win, subject }

/// How sure the wording may sound. The weight scales an item's priority, so
/// an early sign ranks under a measured fact of the same priority.
enum CoachCertainty {
  measured(1),
  pattern(0.8),
  early(0.5);

  const CoachCertainty(this.weight);

  final double weight;
}

/// What an item's button does.
sealed class CoachAction {
  const CoachAction(this.label);

  final String label;
}

/// Opens a screen.
final class CoachOpenRoute extends CoachAction {
  const CoachOpenRoute(super.label, this.path);

  final String path;
}

/// Something the daily brief already knows how to do: set a reminder, swap a
/// day, open Food.
final class CoachBriefAction extends CoachAction {
  CoachBriefAction(this.brief) : super(brief.label);

  final BriefAction brief;
}

class CoachItem {
  const CoachItem({
    required this.id,
    required this.domain,
    required this.kind,
    required this.priority,
    required this.certainty,
    required this.headline,
    required this.body,
    required this.cooldownKey,
    this.cooldownDays = defaultCooldownDays,
    this.action,
    this.detail,
    this.hasStory = false,
    this.done = false,
  });

  static const defaultCooldownDays = 3;

  final String id;
  final CoachDomain domain;
  final CoachKind kind;

  /// 0 to 100.
  final int priority;
  final CoachCertainty certainty;
  final String headline;
  final String body;
  final CoachAction? action;

  /// The numbers and terms behind it, shown only when the user asks why.
  final String? detail;

  /// What the cooldown log remembers it by. Several items may share one.
  final String cooldownKey;

  /// Days after it was shown that it stays quiet. 1 or less never hides it.
  final int cooldownDays;

  /// The daily brief has a four-card story for it.
  final bool hasStory;

  /// Already taken care of today.
  final bool done;

  /// What the ranking sorts on.
  double get score => priority * certainty.weight;
}
