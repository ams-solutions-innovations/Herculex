part of '../programs_repository.dart';

/// How far ahead an upper day is looked for.
const _swapWindowDays = 56;

/// Bringing the next upper day to today: what would move, and doing it. The
/// shift rule itself is [planUpperDaySwap].
extension ProgramDaySwap on ProgramsRepository {
  /// What the swap would move, or null when there is nothing to swap.
  Future<DaySwapPlan?> readUpperDaySwap(DateTime today) async {
    final fromIso = _formatDateIso(today);
    final toIso = _formatDateIso(today.addDays(_swapWindowDays));
    final schedule = _db.scheduledWorkouts;
    final rows =
        await (_db.select(schedule)
              ..where(
                (t) =>
                    t.deletedAt.isNull() &
                    t.dateIso.isBiggerOrEqualValue(fromIso) &
                    t.dateIso.isSmallerOrEqualValue(toIso),
              )
              ..orderBy([
                (t) => OrderingTerm(expression: t.dateIso),
                (t) => OrderingTerm(expression: t.orderIndex),
              ]))
            .get();

    final daysOff = await _daysOff(today);

    // Reading a session's content costs several queries, so stop asking once
    // the upper day has been found: nothing past it moves.
    final sessions = <SwapSession>[];
    String? upperDay;
    for (final row in rows) {
      final day = row.programDayId == null
          ? null
          : await (_db.select(
              _db.programDays,
            )..where((t) => t.id.equals(row.programDayId!))).getSingleOrNull();
      final title = ScheduledWorkoutRow(
        schedule: row,
        day: day,
        week: null,
        program: null,
      ).title;
      final needed = upperDay == null || upperDay == row.dateIso;
      final focus = needed ? await _focusOf(row, title) : SessionFocus.unknown;
      // Only one that can still be brought forward ends the search.
      if (row.dateIso != fromIso &&
          focus == SessionFocus.upper &&
          canShift(row.status) &&
          !daysOff.contains(row.dateIso)) {
        upperDay ??= row.dateIso;
      }
      sessions.add(
        SwapSession(
          id: row.id,
          date: DateTime.parse(row.dateIso),
          status: row.status,
          title: title,
          focus: focus,
        ),
      );
    }

    return planUpperDaySwap(
      sessions: sessions,
      today: today,
      daysOffIso: daysOff,
    );
  }

  /// What the session in [row] trains.
  Future<SessionFocus> readSessionFocus(ScheduledWorkoutRow row) =>
      _focusOf(row.schedule, row.title);

  /// Moves every session in [plan] in one transaction. False, with nothing
  /// written, when the schedule no longer gives the plan the user confirmed.
  Future<bool> applyUpperDaySwap(DaySwapPlan plan, {required DateTime today}) {
    return _db.transaction(() async {
      final current = await readUpperDaySwap(today);
      if (current == null || !_sameMoves(current, plan)) return false;

      final placed = <String, int>{};
      final touched = <String>{};
      for (final move in plan.moves) {
        final toIso = _formatDateIso(move.to);
        final order = placed[toIso] ?? 0;
        placed[toIso] = order + 1;
        touched
          ..add(toIso)
          ..add(_formatDateIso(move.from));
        final row = await (_db.select(
          _db.scheduledWorkouts,
        )..where((t) => t.id.equals(move.id))).getSingle();
        await (_db.update(
          _db.scheduledWorkouts,
        )..where((t) => t.id.equals(move.id))).write(
          ScheduledWorkoutsCompanion(
            dateIso: Value(toIso),
            orderIndex: Value(order),
            status: row.status == ScheduleStatus.planned
                ? const Value(ScheduleStatus.moved)
                : const Value.absent(),
          ),
        );
      }
      for (final dateIso in touched) {
        await _reindexDate(dateIso);
      }
      return true;
    });
  }

  Future<SessionFocus> _focusOf(ScheduledWorkoutData row, String title) async {
    final hasContent =
        row.programDayId != null ||
        row.oneOffPlanJson != null ||
        row.templateIdOverride != null;
    if (!hasContent) return classifySession(name: title, exercises: const []);
    final plan = await PlannedSessionResolver(_db).resolveScheduledWorkout(row);
    final ids = {for (final e in plan.exercises) e.exerciseId};
    final catalog = await (_db.select(
      _db.exerciseCatalog,
    )..where((t) => t.id.isIn(ids))).get();
    final muscles = {for (final e in catalog) e.id: e.primaryMuscle};
    return classifySession(
      name: title,
      exercises: [
        for (final e in plan.exercises)
          if (muscles[e.exerciseId] != null)
            (
              muscle: muscles[e.exerciseId]!,
              sets: max(1, e.sets.where((s) => !s.isWarmup).length),
            ),
      ],
    );
  }

  /// Dates inside a vacation or rest range, from [today] to the window's end.
  Future<Set<String>> _daysOff(DateTime today) async {
    final events =
        await (_db.select(_db.externalEvents)..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.type.isIn(const ['vacation', 'rest']),
            ))
            .get();
    return {
      for (var i = 0; i <= _swapWindowDays; i++)
        if (events.any(
          (e) =>
              e.dateFromIso.compareTo(_formatDateIso(today.addDays(i))) <= 0 &&
              e.dateToIso.compareTo(_formatDateIso(today.addDays(i))) >= 0,
        ))
          _formatDateIso(today.addDays(i)),
    };
  }
}

bool _sameMoves(DaySwapPlan a, DaySwapPlan b) {
  if (a.moves.length != b.moves.length) return false;
  for (var i = 0; i < a.moves.length; i++) {
    final x = a.moves[i];
    final y = b.moves[i];
    if (x.id != y.id || x.from != y.from || x.to != y.to) return false;
  }
  return true;
}
