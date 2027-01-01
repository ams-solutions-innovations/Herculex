import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/domain/coach_ranker.dart';

/// What the app says today, from one ranked list: the top item is the day's
/// subject (Home line, Insights hero, the story), and the top three of the
/// rest are Today's call.
class CoachDay {
  const CoachDay({this.subject, this.calls = const []});

  final CoachItem? subject;
  final List<CoachItem> calls;

  /// Home can act on its subject when a call for the same domain is open.
  CoachItem? get homeFocus {
    final lead = subject;
    if (lead != null && lead.action != null && !lead.done) return lead;
    return calls.where((item) {
          return item.action != null &&
              !item.done &&
              (lead == null || item.domain == lead.domain);
        }).firstOrNull ??
        lead;
  }

  /// Every item the user is shown, for the cooldown log.
  List<CoachItem> get shown => [?subject, ...calls];

  /// Sleep, food and training: the three calls Insights has always made.
  /// Body and Labs say their piece as the subject or not at all.
  static const callDomains = {
    CoachDomain.sleep,
    CoachDomain.food,
    CoachDomain.training,
  };

  factory CoachDay.rank(
    Iterable<CoachItem> items, {
    required DateTime now,
    Map<String, DateTime> lastShown = const {},
  }) {
    final all = items.toList();
    final subject = CoachRanker.rank(
      all,
      now: now,
      lastShown: lastShown,
      limit: 1,
      floor: CoachRanker.subjectFloor,
    ).firstOrNull;
    final calls = CoachRanker.rank(
      all.where(
        (i) =>
            i.id != subject?.id &&
            i.kind != CoachKind.win &&
            i.kind != CoachKind.subject &&
            callDomains.contains(i.domain),
      ),
      now: now,
      lastShown: lastShown,
    );
    return CoachDay(subject: subject, calls: calls);
  }
}
