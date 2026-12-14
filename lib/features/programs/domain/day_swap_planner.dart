/// Bringing the next upper day to today, worked out before anything is written.
///
/// Today's sessions move to tomorrow and whatever was there shifts along, up to
/// the first free day. A rest day is free, and so is the slot the upper day
/// leaves behind, so nothing past it moves. No day ever ends up with two days'
/// sessions on it and none is dropped.
library;

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/session_focus.dart';

/// One planned, finished or skipped session on a date.
class SwapSession {
  const SwapSession({
    required this.id,
    required this.date,
    required this.status,
    required this.title,
    required this.focus,
  });

  final int id;
  final DateTime date;
  final String status;
  final String title;
  final SessionFocus focus;
}

class SessionMove {
  const SessionMove({
    required this.id,
    required this.title,
    required this.from,
    required this.to,
  });

  final int id;
  final String title;
  final DateTime from;
  final DateTime to;
}

class DaySwapPlan {
  const DaySwapPlan({required this.moves, this.restDayUsed});

  /// The upper day first, then today's and the days after it in date order.
  final List<SessionMove> moves;

  /// The rest day that takes the last shifted session, when one does.
  final DateTime? restDayUsed;
}

/// Still to be trained and not under way, so it may move.
bool canShift(String status) =>
    status == ScheduleStatus.planned || status == ScheduleStatus.moved;

bool _movable(SwapSession s) => canShift(s.status);

/// Null when there is nothing to swap: no session planned today, today already
/// started or finished, today already an upper day, or no upper day ahead.
///
/// [daysOffIso] holds the `yyyy-mm-dd` dates inside a vacation or rest range.
DaySwapPlan? planUpperDaySwap({
  required List<SwapSession> sessions,
  required DateTime today,
  Set<String> daysOffIso = const {},
}) {
  final start = today.dateOnly;
  final byDay = <int, List<SwapSession>>{};
  for (final s in sessions) {
    byDay.putIfAbsent(start.calendarDaysUntil(s.date), () => []).add(s);
  }
  bool isOff(int day) => daysOffIso.contains(_iso(start.addDays(day)));

  final todays = byDay[0] ?? const <SwapSession>[];
  if (todays.any(
    (s) =>
        s.status == ScheduleStatus.inProgress ||
        s.status == ScheduleStatus.done,
  )) {
    return null;
  }
  var carried = todays.where(_movable).toList();
  if (carried.isEmpty || carried.any((s) => s.focus == SessionFocus.upper)) {
    return null;
  }

  final upperDays = [
    for (final e in byDay.entries)
      if (e.key > 0 &&
          !isOff(e.key) &&
          e.value.any((s) => _movable(s) && s.focus == SessionFocus.upper))
        e.key,
  ]..sort();
  if (upperDays.isEmpty) return null;
  final target = upperDays.first;

  SessionMove move(SwapSession s, int from, int to) => SessionMove(
    id: s.id,
    title: s.title,
    from: start.addDays(from),
    to: start.addDays(to),
  );

  final moves = [
    for (final s in byDay[target]!.where(_movable)) move(s, target, 0),
  ];
  DateTime? restDayUsed;
  var from = 0;
  for (var day = 1; carried.isNotEmpty; day++) {
    if (day == target) {
      moves.addAll([for (final s in carried) move(s, from, day)]);
      break;
    }
    final held = byDay[day] ?? const <SwapSession>[];
    if (isOff(day) || held.any((s) => !_movable(s))) continue;
    moves.addAll([for (final s in carried) move(s, from, day)]);
    if (held.isEmpty) restDayUsed = start.addDays(day);
    carried = held;
    from = day;
  }
  return DaySwapPlan(moves: moves, restDayUsed: restDayUsed);
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
