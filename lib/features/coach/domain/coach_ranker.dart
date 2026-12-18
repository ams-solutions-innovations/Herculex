import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/hercul/domain/hercul_engine.dart';

/// Orders [CoachItem]s: by priority and certainty, one per domain, quiet
/// while a cooldown runs, and never more than a few.
abstract final class CoachRanker {
  /// The same cap Hercul has always had: a coach that lists everything wrong
  /// at once reads as nagging and gets switched off.
  static const dailyLimit = HerculEngine.defaultLimit;

  /// Under this an item is not worth being the day's subject.
  static const subjectFloor = 30.0;

  /// [lastShown] maps a cooldown key to the last time it was shown. An item
  /// shown today stays, so the day keeps one voice; one shown on an earlier
  /// day is quiet until its cooldown has passed.
  static List<CoachItem> rank(
    Iterable<CoachItem> items, {
    required DateTime now,
    Map<String, DateTime> lastShown = const {},
    int limit = dailyLimit,
    double floor = 0,
  }) {
    final best = <String, CoachItem>{};
    for (final item in items) {
      if (item.score < floor) continue;
      if (_isQuiet(item, lastShown[item.cooldownKey], now)) continue;
      final seen = best[item.id];
      if (seen == null || _before(item, seen) < 0) best[item.id] = item;
    }
    final sorted = best.values.toList()..sort(_before);

    final domains = <CoachDomain>{};
    final out = <CoachItem>[];
    for (final item in sorted) {
      if (!domains.add(item.domain)) continue;
      out.add(item);
      if (out.length >= limit) break;
    }
    return List.unmodifiable(out);
  }

  /// Higher score first; ties break on id so the list does not reshuffle
  /// between rebuilds.
  static int _before(CoachItem a, CoachItem b) {
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : a.id.compareTo(b.id);
  }

  static bool _isQuiet(CoachItem item, DateTime? shown, DateTime now) {
    if (shown == null || item.cooldownDays <= 1) return false;
    final ago = shown.dateOnly.calendarDaysUntil(now.dateOnly);
    return ago > 0 && ago < item.cooldownDays;
  }
}
